# Отчёт о ревизии окружения (S-01, S-04)

- Дата проверки: 2026-12-24
- Машина: Windows (win32), оболочка PowerShell 5.1
- Рабочая копия: `teamspeak-python-clone`

## Сводная таблица

| Компонент | Фактическая версия / расположение | Статус | Примечание / план |
|---|---|---|---|
| Python 3.12 (основной) | 3.12.10, `C:\Users\tsybi\AppData\Local\Programs\Python\Python312\python.exe` | есть | Основной интерпретатор проекта; `py -3.12` указывает на него же |
| Python 3.14 | 3.14 (установлен, `py -0p` помечает его звёздочкой по умолчанию) | есть, не используется | Для проекта не применять: колёса `aiortc`/`av` под 3.14 могут отсутствовать |
| Виртуальное окружение | `server\.venv`, Python 3.12.10 | создано | Все команды выполняются через `server\.venv\Scripts\python.exe` |
| pip | 26.3.1 в `server\.venv` (системный: 25.0.1) | есть | Обновлён командой `python -m pip install --upgrade pip` |
| git | 2.56.1.windows.2 | есть | Репозиторий инициализирован ранее; `.venv/` в `.gitignore` |
| Java | OpenJDK 17.0.21.1 LTS (Microsoft build) | есть | Для Android-клиента (зона Агента 2) |
| Visual C++ Redistributable (x64) | 14.51.36247 (2015–2022, x64) | есть | Достаточно для колёс `av`/`aiortc` |
| Node.js | не установлен | нет | Для сервера не требуется. При необходимости для веб-клиента (зона Агента 2): `winget install OpenJS.NodeJS.LTS` |
| Docker / Docker Desktop | не установлен (`docker` не распознаётся) | нет | Нужен для S-47 (`deploy/docker-compose.yml`). План: установить Docker Desktop (WSL2 backend) или проверять compose в CI/на машине с Docker. Fallback до установки: ручной запуск на Windows (SQLite + InMemoryChannelLayer) |
| Redis | не установлен (`C:\Program Files\Redis` отсутствует, `redis-server` не найден) | нет | Для prod — контейнер `redis:7-alpine` в Docker Compose либо установка Memurai/Redis для Windows. Fallback для dev/test уже заложен: `InMemoryChannelLayer` в `config/settings/dev.py` и `test.py` |
| PostgreSQL | не установлен (служба не найдена, `psql` отсутствует) | нет | Для prod — контейнер `postgres:16-alpine` в Docker Compose. Fallback для dev/test уже заложен: SQLite (`db.sqlite3` / `:memory:`) |
| `aiortc` / `av` / Opus | aiortc 1.18.0, av 19.1.0, Opus `audio/opus` найден | есть, OK | Loopback Opus 48 кГц моно: 68–70 кадров за 1,5 с. **aiortc на Windows: OK** |
| Порт 8000 | занят процессом Python `manage.py runserver 127.0.0.1:8000 --noreload` (PID 21516) | занят чужим процессом | На момент проверки не освобождался (не наш процесс). Daphne проверен на `127.0.0.1:8010` |

## Детали проверок S-04 (aiortc/Opus)

Команда:

```powershell
.\server\.venv\Scripts\python.exe server\scripts\check_aiortc.py
```

Фактический вывод:

```
aiortc: 1.18.0
opus: found
loopback: 68 packets received
exit=0
```

Что делает скрипт `server/scripts/check_aiortc.py`:

1. Печатает версию `aiortc`.
2. Проверяет `aiortc.codecs.get_capabilities("audio")` на наличие `audio/opus` (в aiortc 1.18 возвращает объект `RTCRtpCapabilities` со списком `.codecs`).
3. Поднимает два `RTCPeerConnection` в одном процессе (без STUN: `RTCConfiguration(iceServers=[])`), добавляет `SineAudioTrack` (синус 440 Гц, 20 мс кадры = 960 сэмплов, 48 кГц, моно, s16).
4. Обменивается offer/answer (важно: в aiortc 1.18 удалённому пиру передаётся `sender.localDescription` / `receiver.localDescription` после сбора ICE-кандидатов; исходные объекты `createOffer()/createAnswer()` кандидатов не содержат).
5. Принимает кадры через `remote_track.recv()` в течение 1,5 с и завершается с кодом 0 при ≥ 10 кадрах.

Примечания по сети: aioice при сборе кандидатов логирует `Could not bind to 169.254.*` по отключённым адаптерам (безвредно); рабочий host-кандидат — `192.168.31.176`. UDP-доставка проверена на loopback и на LAN-адресе.

## Не выполнено/отложено

- Docker, Redis, Postgres не устанавливались (нет прав/желания менять систему без согласования); план установки указан в таблице, fallback для dev/test работает.
- `pre-commit` (опциональный шаг S-07) не подключался.
