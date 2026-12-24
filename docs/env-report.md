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

## Локальные сервисы (PostgreSQL + Redis)

- Дата установки/проверки: 2026-12-24
- Пользователь: `tsybi`, `IsAdmin=False` (все установки — per-user, без UAC, службы Windows не регистрировались)
- WSL и Docker Desktop на машине отсутствуют; Docker Desktop не устанавливался
- Пункт таблицы выше «Redis / PostgreSQL не установлены» закрывается этим разделом: для локального dev-стенда подняты портативные Redis и PostgreSQL как обычные процессы пользователя

### Сводка

| Компонент | Версия | Расположение | Порт / адрес | Учётные данные dev-стенда |
|---|---|---|---|---|
| Redis (Windows-порт tporadowski/redis) | 5.0.14.1 (официальный Windows-порт Redis 5.0.14, x64) | `C:\Users\tsybi\redis` (~46 МБ), конфиг `redis.windows.conf` | `127.0.0.1:6379` | без пароля (`requirepass` не задан), `protected-mode yes`, `bind 127.0.0.1` |
| PostgreSQL (EDB binaries x64) | 17.12 (x86_64-windows, msvc-19.44, 64-bit) | бинарники `C:\Users\tsybi\pgsql` (~961 МБ), кластер `C:\Users\tsybi\pgdata` (~48 МБ), лог `C:\Users\tsybi\pgdata\postgres.log` | `127.0.0.1:5432` (и `[::1]:5432`) | суперпользователь `golos` / пароль `golos`; БД `golos` (владелец `golos`, UTF8); аутентификация `scram-sha-256` |

Строка подключения для Django (`server/.env`):

```
DATABASE_URL=postgres://golos:golos@127.0.0.1:5432/golos
REDIS_URL=redis://127.0.0.1:6379/0
```

Это только локальные dev-учётные данные. В prod планируются отдельные контейнеры (`postgres:16-alpine`, `redis:7-alpine` — см. план S-47 в таблице выше; файла `deploy/docker-compose.yml` в репозитории пока нет), а фактические prod-учётные данные задаются окружением/секретами стенда и в репозиторий не попадают.

### Как устанавливались

Redis:

1. Скачан архив `https://github.com/tporadowski/redis/releases/download/v5.0.14.1/Redis-x64-5.0.14.1.zip` (12 617 669 байт) во временную папку `C:\Users\tsybi\AppData\Local\Temp\gigatool`.
2. Распакован в `C:\Users\tsybi\redis` (до этого порт 6379 был свободен).
3. Конфиг `C:\Users\tsybi\redis\redis.windows.conf` оставлен штатным: `bind 127.0.0.1`, `port 6379`, `protected-mode yes`, `dir ./`, `logfile ""` (вывод в консоль процесса), персистентность RDB по умолчанию.
4. Запуск как процесс, без службы Windows: `redis-server.exe redis.windows.conf` с рабочей папкой `C:\Users\tsybi\redis`.

PostgreSQL:

1. Проверены доступные сборки EDB; выбрана и скачана последняя доступная 17.x: `https://get.enterprisedb.com/postgresql/postgresql-17.12-1-windows-x64-binaries.zip` (386 263 884 байт; 17.13 отдаёт 403).
2. Архив распакован в `C:\Users\tsybi` (верхняя папка архива — `pgsql`, получилось `C:\Users\tsybi\pgsql\bin\...`). В сборку входят и pgAdmin/StackBuilder — для работы не используются.
3. Кластер инициализирован (порт 5432 был свободен):
   `pgsql\bin\initdb.exe -D C:\Users\tsybi\pgdata -U golos -A scram-sha-256 --pwfile=<временный файл с паролем golos> -E UTF8 --locale=C`
   (временный файл с паролем удалён; `pg_hba.conf`: `scram-sha-256` для `127.0.0.1/32` и `::1/128`).
4. Запуск: `pgsql\bin\pg_ctl.exe -D C:\Users\tsybi\pgdata -l C:\Users\tsybi\pgdata\postgres.log -o "-p 5432" start` (служба не регистрировалась, UAC не требовался).
5. Создана БД: `CREATE DATABASE golos OWNER golos ENCODING 'UTF8' TEMPLATE template0;` (роль `golos` уже создана initdb как суперпользователь).

### Команды запуска/остановки

Рекомендуемый способ — скрипт `scripts/local-services.ps1` (PowerShell 5.1, без админа; проверяет занятость портов 6379/5432, ждёт готовности, показывает PID и результат проверок):

```powershell
# статус (код возврата 0 — оба сервиса запущены и отвечают, 1 — нет)
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\local-services.ps1 status

# запустить оба / только один
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\local-services.ps1 start
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\local-services.ps1 start -Service redis
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\local-services.ps1 start -Service postgres

# остановить оба / только один
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\local-services.ps1 stop
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\local-services.ps1 stop -Service postgres
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\local-services.ps1 stop -Service redis
```

Команды вручную (эквивалент):

```powershell
# Redis
Start-Process 'C:\Users\tsybi\redis\redis-server.exe' -ArgumentList 'redis.windows.conf' -WorkingDirectory 'C:\Users\tsybi\redis' -WindowStyle Hidden
& 'C:\Users\tsybi\redis\redis-cli.exe' -h 127.0.0.1 -p 6379 ping
& 'C:\Users\tsybi\redis\redis-cli.exe' -h 127.0.0.1 -p 6379 shutdown

# PostgreSQL
& 'C:\Users\tsybi\pgsql\bin\pg_ctl.exe' -D 'C:\Users\tsybi\pgdata' -l 'C:\Users\tsybi\pgdata\postgres.log' -o '"-p 5432"' -w start
& 'C:\Users\tsybi\pgsql\bin\pg_ctl.exe' -D 'C:\Users\tsybi\pgdata' -m fast -w stop
$env:PGPASSWORD = 'golos'
& 'C:\Users\tsybi\pgsql\bin\psql.exe' -h 127.0.0.1 -p 5432 -U golos -d golos -c "select version();"
```

Скрипт `scripts/local-services.ps1`:

- `start` — если сервис уже запущен (порт слушает процесс `redis-server`/`postgres`), сообщает об этом и ничего не делает; если порт занят чужим процессом — ошибка без принудительной остановки; после запуска ждёт порт и проверяет `redis-cli ping` / `pg_isready`.
- `stop` — Redis: `redis-cli shutdown` (с резервным `Stop-Process` только для процесса `redis-server`); PostgreSQL: `pg_ctl -m fast stop`; затем ждёт освобождения порта. Чужие процессы не останавливаются.
- `status` — версии, каталоги, PID владельца порта, `ping -> PONG` для Redis, `pg_isready -> принимает подключения` для PostgreSQL.
- `pg_ctl` запускается через `cmd.exe /c ... > файл 2> файл` оболочкой (ShellExecute), чтобы фоновый `postgres` не наследовал stdout вызывающего процесса — иначе вызов скрипта с перенаправленным выводом (CI, захват вывода) зависал бы до остановки сервера. Вывод `pg_ctl` локализован (кодовая страница cp866), поэтому готовность определяется по коду возврата `pg_isready` и порту.
- Код возврата: 0 — успех (для `status` — все выбранные сервисы запущены и отвечают), 1 — ошибка.

### Результаты проверок

Порты до установки: `5432` и `6379` были свободны.

Redis:

```
> redis-cli -h 127.0.0.1 -p 6379 ping
PONG
> redis-server --version
Redis server v=5.0.14.1 sha=ec77f72d:0 malloc=jemalloc-5.2.1-redis bits=64 build=5627b8177c9289c
> redis-cli info server
redis_version:5.0.14.1
tcp_port:6379
config_file:C:\Users\tsybi\redis\redis.windows.conf
```

PostgreSQL:

```
> psql -h 127.0.0.1 -p 5432 -U golos -d postgres -c "select version();"
 PostgreSQL 17.12 on x86_64-windows, compiled by msvc-19.44.35229, 64-bit
> psql -h 127.0.0.1 -p 5432 -U golos -d postgres
CREATE DATABASE
> psql -h 127.0.0.1 -p 5432 -U golos -d golos -c "select current_database(), current_user, ..."
 db=golos | usr=golos | enc=UTF8
```

Python (`server\.venv\Scripts\python.exe`):

```
psycopg: PostgreSQL 17.12 on x86_64-windows, compiled by msvc-19.44.35229, 64-bit
psycopg select 1: (1,)
redis.ping(): True
```

Скрипт `scripts\local-services.ps1` (PowerShell 5.1): проверены `status` (запущены → exit 0; остановлены → exit 1), `stop` (оба и по одному), `start` (оба и по одному), повторный `start` (идемпотентность: «уже запущен»), цикл stop → start → status. Итоговый статус — оба сервиса запущены, `ping -> PONG`, `pg_isready -> принимает подключения`, exit 0.

### Prod-зависимости сервера (`server/requirements/prod.txt`)

Установлено в `server\.venv` (Python 3.12.10) командой `python -m pip install -r requirements/prod.txt`; существующие пакеты не менялись (Django 5.1.15 и др. остались прежних версий):

| Пакет | Версия |
|---|---|
| psycopg (+ psycopg-binary) | 3.3.11 |
| channels-redis | 4.3.0 |
| redis | 8.2.1 |
| gunicorn | 27.0.1 |
| whitenoise | 6.12.0 |
| prometheus-client | 0.27.0 |

Точные версии зафиксированы в `server/requirements/lock-prod.txt` (полный набор base+prod без dev-инструментов: 54 пакета; соответствует `pip freeze` в `server/.venv`).

Импорты проверены: `psycopg`, `channels_redis`, `redis`, `gunicorn`, `whitenoise` (`WhiteNoiseMiddleware`, `CompressedManifestStaticFilesStorage`), `prometheus_client` — OK.

Примечание: `redis-py` 8.2.1 при подключении к Redis 5.0.14.1 пишет предупреждение `Server/proxy at 127.0.0.1:6379 does not support HELLO (RESP3). Falling back to RESP2.` и работает по RESP2; на работу не влияет (канальный слой `channels_redis.core.RedisChannelLayer` проверен: `group_add` → `group_send` → `receive` → `flush` прошли). Чтобы убрать предупреждение, нужен Redis 6+/7 (в prod — `redis:7-alpine`) либо клиент с `protocol=2`; на dev-стенде оставлено как есть.

### Проверка Django с prod-настройками

Временно создавался `server/.env` (`DATABASE_URL=postgres://golos:golos@127.0.0.1:5432/golos`, `REDIS_URL=redis://127.0.0.1:6379/0`, `SECRET_KEY=<временный случайный>`, `ALLOWED_HOSTS=localhost`, `DEBUG=False`, `SECURE_SSL_REDIRECT=False`), после проверок файл удалён (`.env` в `.gitignore`, код сервера не менялся).

```
> python manage.py check --settings=config.settings.prod
System check identified no issues (0 silenced).   (exit=0)

> python manage.py migrate --noinput --settings=config.settings.prod
Apply all migrations: accounts, admin, auth, contenttypes, guilds, sessions ... OK   (exit=0)

> python manage.py showmigrations --settings=config.settings.prod
accounts 0001_initial [X], admin 0001–0003 [X], auth 0001–0012 [X],
contenttypes 0001–0002 [X], guilds 0001_initial [X], sessions 0001 [X]
```

`migrate` для prod прошёл без доработок кода; в БД `golos` создано 14 таблиц в схеме `public`. `gunicorn` в Windows-venv установлен, но как WSGI-сервер на Windows не запускается — он предназначен для prod-образа (Linux/Docker).

### Текущее состояние

- На момент составления отчёта Redis (`127.0.0.1:6379`) и PostgreSQL (`127.0.0.1:5432`) оставлены **запущенными** для финальной проверки лидом; остановить: `powershell -NoProfile -ExecutionPolicy Bypass -File scripts\local-services.ps1 stop`.
- Службы Windows не регистрировались: после перезагрузки/логаута процессы не поднимаются автоматически — запускать скриптом `local-services.ps1 start`.
- Скачанные архивы остались во временной папке `C:\Users\tsybi\AppData\Local\Temp\gigatool` (`Redis-x64-5.0.14.1.zip`, `postgresql-17.12-1-windows-x64-binaries.zip`); их можно удалить.
- Код Django-приложения, `web/`, `android/`, `desktop/`, `docs/environment-report.md`, `docs/agent-2-progress.md`, `README.md`, `.gitignore` не изменялись; `git add/commit/push` не выполнялись.
