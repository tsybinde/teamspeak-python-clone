# Golos — голосовой сервер в духе TeamSpeak на Python + Django

Self-hosted сервер голосовой связи «как TeamSpeak, но современнее»: каналы, права, голос в реальном времени, текст и администрирование. Сервер — **Python + Django** (управление, API, права, сигналинг), голос — **WebRTC SFU** (Opus, DTLS-SRTP, эхоподавление). Клиенты — **веб**, **Android**, **ПК**.

> **Статус на 2026-12-24:** Фаза 0 закрыта полностью (контракт `v1` заморожен, `aiortc`/Opus работают на Windows, каркасы сервера и веб-клиента собираются и проходят проверки, `C-04`/`C-06` доукомплектованы). Дополнительно закрыты `S-08`, `S-09` (доменные модели и миграции). Окружение для Фазы 1–2 готово: PostgreSQL 17.12 и Redis 5.0.14.1 локально, Android SDK 35 + `adb` в PATH, mkcert с CA и dev-сертификатом, Playwright Chromium, PyQt6 + PyQt6-WebEngine в `desktop/.venv`. Текущая фаза — **Фаза 1 (MVP-ядро)**.

## Документация

- [docs/api-contract.md](docs/api-contract.md) — **замороженный контракт v1** REST `/api/v1/` и WebSocket-сигналинга (источник истины для сервера и клиентов).
- [docs/architecture.md](docs/architecture.md) — архитектура, модель прав, безопасность, развёртывание.
- [docs/roadmap.md](docs/roadmap.md) — сводный пошаговый список работ по фазам, гейты, график и реестр рисков.
- [docs/agent-1-server.md](docs/agent-1-server.md) — детальный план **Агента 1**: сервер, медиаплоскость SFU, инфраструктура (статусы задач — в конце файла).
- [docs/agent-2-clients.md](docs/agent-2-clients.md) — детальный план **Агента 2**: веб-клиент, Android, ПК-клиент; прогресс — [docs/agent-2-progress.md](docs/agent-2-progress.md).
- [docs/agent-2-contract-clarifications.md](docs/agent-2-contract-clarifications.md) — ответы на 9 вопросов по контракту (все `agreed`).
- [docs/issues.md](docs/issues.md) — индекс всех 114 задач со ссылками на GitHub Issues (метки `agent-1-server`, `agent-2-clients`, `contract`, `phase-0…4`; вехи по фазам).
- [docs/env-report.md](docs/env-report.md) и [docs/environment-report.md](docs/environment-report.md) — отчёты о проверке окружения (сервер и клиенты).
- [docs/adr/ADR-001-web-stack.md](docs/adr/ADR-001-web-stack.md) — выбор стека веб-клиента.

Все задачи заведены в [GitHub Issues](https://github.com/tsybinde/teamspeak-python-clone/issues).

## Быстрый старт

**Требования:** Python 3.12 (`py -3.12`; 3.14 не использовать), Node.js 26 LTS + npm (только для сборки веба, см. `web/.nvmrc`), JDK 17 (Android-клиент), Android SDK 35 (`adb` и `sdkmanager` в PATH). Dev-окружение по умолчанию использует SQLite и in-memory channel layer; PostgreSQL 17.12 и Redis 5.0.14.1 установлены локально (per-user, без служб) и запускаются скриптом `scripts/local-services.ps1` (`start|stop|status`). Docker Desktop не установлен (нужен админ и WSL2) — `docker-compose` из `deploy/` проверяется в CI/на машине с Docker.

Сервер (Django + Channels + Daphne):

```powershell
cd server
.\.venv\Scripts\python.exe -m pip install -r requirements\dev.txt   # если venv ещё не создан: py -3.12 -m venv .venv
.\.venv\Scripts\python.exe manage.py migrate
.\.venv\Scripts\python.exe manage.py bootstrap --demo               # опционально: демо-данные
.\.venv\Scripts\python.exe manage.py runserver 127.0.0.1:8000        # или: .\.venv\Scripts\python.exe -m daphne -b 127.0.0.1 -p 8000 config.asgi:application
```

Проверка сервера: `curl.exe http://127.0.0.1:8000/healthz/` → `{"status": "ok"}`; `pytest -q`; `ruff check .`; `python scripts\check_aiortc.py` (Opus + loopback SFU). На этой машине порт 8000 занят сторонним процессом — используйте `127.0.0.1:8010` или освободите порт.

Веб-клиент (Vite + React + TypeScript):

```powershell
cd web
npm.cmd ci
npm.cmd run dev        # http://localhost:5173 (прокси /api → http://localhost:8000)
npm.cmd run build; npm.cmd run typecheck; npm.cmd run lint; npm.cmd test
```

> В PowerShell политика ExecutionPolicy может блокировать `npm.ps1` — используйте `npm.cmd` или `Set-ExecutionPolicy -Scope Process Bypass`.

Локальные сервисы (PostgreSQL `127.0.0.1:5432`, БД/пользователь `golos`/`golos`; Redis `127.0.0.1:6379`):

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\local-services.ps1 start   # stop | status
```

Клиентские инструменты: Android SDK 35 + `adb`/`sdkmanager` в пользовательском PATH (устройство `7113f357` авторизовано); mkcert v1.4.4 с пользовательским CA и dev-сертификатом `certs/dev-cert.pem` (SAN: `localhost`, `127.0.0.1`, `192.168.31.176`; `certs/` в `.gitignore`); Playwright Chromium в `%LOCALAPPDATA%\ms-playwright`; `desktop/.venv` с PyQt6 6.12.2 и PyQt6-WebEngine 6.140.1. Подробности — в `docs/env-report.md` и `docs/environment-report.md`.

## Архитектура кратко

| Слой | Технологии | За что отвечает |
|---|---|---|
| Управление | Django 5, DRF, PostgreSQL/SQLite | пользователи, серверы, каналы, роли, права, баны, аудит |
| Сигналинг | Django Channels (ASGI), Redis | presence, события комнат, offer/answer/ICE, mute/PTT/«говорит» |
| Медиа | aiortc (Python SFU) | приём и раздача аудиотреков участникам комнаты |
| NAT | coturn | работа через интернет и мобильные сети |
| Клиенты | веб (эталон), Android (Kotlin + WebRTC), ПК (PyQt6 + QWebEngineView) | UI, микрофон, WebRTC |

Голос **не идёт** через WebSocket/Django: для голоса используется WebRTC. Свой UDP-протокол поверх Opus на первых этапах не делается.

Критерий MVP: **два браузера в одной комнате слышат друг друга с задержкой < 500 мс в локальной сети.**

## Разбиение работы на двух агентов

| Направление | Агент | Зона ответственности | Папки | Метка задач |
|---|---|---|---|---|
| Сервер и медиа | **Агент 1** | Django-проект, модели, REST API, права, WebSocket-сигналинг, SFU на aiortc, администрирование, Docker, CI сервера | `server/` | `agent-1-server` |
| Клиенты и поставка | **Агент 2** | веб-клиент (эталон), Android-приложение, ПК-приложение, сборки, CI клиентов, пользовательская документация | `web/`, `android/`, `desktop/` | `agent-2-clients` |

Общий контракт API и сигналинга — [docs/api-contract.md](docs/api-contract.md) v1 (заморожен, `CONTRACT_VERSION = 1`). Изменение контракта — через issue с меткой `contract` и подтверждение второй стороны.

## Пошаговый план по фазам

| Фаза | Цель | Результат (гейт) |
|---|---|---|
| **0. Подготовка** | проверить окружение и реализуемость `aiortc` на Windows, поднять Node.js и Android SDK, завести каркасы, заморозить контракт API/сигналинга (`X-01`) | smoke-тест WebRTC: два браузера слышат друг друга; контракт `v1` заморожен |
| **1. MVP-ядро** | Django-модели, auth, REST, сигналинг, SFU, веб-клиент | **MVP:** 2 браузера в LAN слышат друг друга < 500 мс |
| **2. Полнота TeamSpeak** | права и роли, админка, модерация, файлы, Docker, Android (нативный WebRTC-клиент), ПК-обёртка | все три платформы в голосовом канале; docker-compose поднимает сервер |
| **3. Эксплуатация и масштаб** | нагрузочные тесты, масштабирование SFU, бэкапы, полировка, релиз | релиз `v1.0`: Docker-образ, APK, `.exe`, документация |

**Объём и оценки:** Агент 1 — 57 задач (`S-01…S-57`), 76 человеко-дней; Агент 2 — 56 задач (`C-01…C-56`), 68,5 человеко-дня; совместная заморозка контракта `X-01`. При двух агентах и полной параллельности — ≈ 15–16 недель до `v1.0`, критический путь до MVP — 3–4 недели; буфер на риски (+15–20 %) не включён.

**Рамки v1.0:** Gate 1 — LAN-only, 2 участника, без TURN; coturn — Фаза 2. E2EE вне объёма v1.0 (DTLS-SRTP до SFU). Deliverable Android — нативный WebRTC-клиент (WebView-обёртка — стенд/запасной вариант); deliverable ПК — PyQt6 + `QWebEngineView` поверх веб-клиента. Поддерживаемый Python фиксируется после проверки `aiortc`/`PyQt6` на Фазе 0 (основной кандидат — 3.12).

Подробные шаги каждой фазы — в [docs/roadmap.md](docs/roadmap.md). Каждая задача из планов агентов заведена отдельным GitHub Issue с ID (`S-XX` / `C-XX` / `X-01`), оценкой, зависимостями и критериями готовности.

## Структура репозитория

```
.
├── README.md
├── docs/
│   ├── architecture.md      # архитектура и контракт API/сигналинга
│   ├── roadmap.md           # сводный пошаговый план и график
│   ├── agent-1-server.md    # детальные задачи Агента 1 (S-XX)
│   └── agent-2-clients.md   # детальные задачи Агента 2 (C-XX)
├── server/                  # Django + Channels + aiortc SFU (Агент 1)
├── web/                     # веб-клиент (Агент 2)
├── android/                 # Android-приложение (Агент 2)
├── desktop/                 # ПК-приложение (Агент 2)
└── .github/workflows/       # CI
```

Папки `server/`, `web/`, `android/`, `desktop/` создаются в Фазе 0–1 по мере выполнения задач.

## Как работать с задачами

1. Выбрать задачу в GitHub Issues с меткой своего агента (`agent-1-server` или `agent-2-clients`), у которой закрыты зависимости.
2. Создать ветку `agent-1/<ID>-<краткое-имя>` или `agent-2/<ID>-<краткое-имя>`.
3. Выполнить шаги задачи, приложить проверку по критериям готовности в PR.
4. PR в `main` с указанием `Closes #<номер issue>`; ревью — второй агент, если затронут контракт или общие файлы.
5. Закрыть issue после мержа.

## Открытые вопросы (нужно решить до Фазы 1)

1. Только локальная сеть или выход в интернет (обязателен ли coturn)?
2. Сколько человек одновременно в комнате (≤ 6 или > 10)?
3. Нужно ли сквозное шифрование клиент–клиент или достаточно DTLS-SRTP?
4. Приоритетная ОС ПК-клиента (Windows / Linux / macOS)?
5. Нужна ли публикация Android-приложения в RuStore / Google Play?

## Лицензия

MIT (см. [LICENSE](LICENSE)).
