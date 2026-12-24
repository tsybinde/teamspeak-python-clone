# Агент 1 — Серверная часть и медиаплоскость: пошаговый план работ

> Проект: self-hosted сервер голосовой связи «как TeamSpeak, но современнее» (Python + Django).
> Зона Агента 1: Django-проект, модели, REST API, WebSocket-сигналинг, SFU на aiortc, права, администрирование, развёртывание, тесты сервера.
> Зона Агента 2 (не здесь): веб-клиент, Android, ПК. Стыковка с ним — только через контракт из раздела 2.
> Архитектура: **Django 5 + Channels (ASGI) + Daphne** — управление, данные, права, администрирование, сигналинг; **медиаплоскость — WebRTC SFU на Python (`aiortc`)**; свой UDP-протокол поверх Opus не делаем.
> MVP-критерий: **два браузера в одной комнате слышат друг друга с задержкой < 500 мс в локальной сети**.

## 0. Легенда и правила выполнения

- **ID задач сквозные**: `S-01` … `S-57`. Задачи выполняются по одной, каждая заканчивается проверкой (критерии готовности) и коммитом.
- **Оценка** — в человеко-днях одного разработчика (≈ 6 продуктивных часов). Оценки ориентировочные, уточняются после Фазы 0.
- **Зависимости** — ID задач, которые должны быть закрыты до старта. Внешние зависимости (Агент 2, инфраструктура) помечены отдельно.
- **Статусы** в шапке задачи: `[ ]` не начата, `[~]` в работе, `[x]` готова. Отмечаются при выполнении.
- **Definition of Done (DoD)** для любой задачи: код в репозитории, `ruff` и `pytest` зелёные, критерии готовности выполнены, документация/комментарии к публичным интерфейсам обновлены, изменения отражены в `docs/`.
- **Ничего не считаем установленным заранее**: на Фазе 0 всё проверяется командами (Python, pip, aiortc, Postgres/Redis/Docker — по факту).
- Окружение разработки: Windows (PowerShell 5.1), Python 3.12 / 3.14, pip 25, Java 17, Node.js не установлен. Все команды ниже — для PowerShell; где нужен bash (Docker/CI) — указано явно.

## 1. Зона ответственности Агента 1 и структура репозитория

### 1.1. Что делает Агент 1

1. Проект Django 5 + DRF + Channels + Daphne: конфигурация, ASGI-приложение, маршрутизация HTTP и WebSocket.
2. Доменные модели и миграции: пользователи, серверы (Guild), каналы (голосовые/текстовые, дерево), роли/группы, права и override, баны, приглашения, сессии, токены, аудит, чат, файлы.
3. Аутентификация и авторизация: JWT/сессии, краткосрочные токены входа в комнату, матрица прав в духе TeamSpeak (наследование, приоритеты, grant/negate).
4. REST API `/api/v1/` и WebSocket-сигналинг `/ws/signaling/`.
5. SFU на `aiortc`: менеджер комнат, приём/раздача аудиотреков, mute/PTT/«говорит», ограничения битрейта, отключение неактивных.
6. Администрирование: Django Admin + REST (пользователи, каналы, кики, баны, муты, роли, инвайты).
7. Текстовый чат (WS + история), файлы, аудит, логирование, безопасность.
8. Тесты (`pytest`, `pytest-asyncio`, `pytest-django`, loopback aiortc), CI (GitHub Actions), Docker Compose, инструкция запуска, нагрузочные тесты, метрики, бэкапы, план масштабирования.

### 1.2. Что НЕ делает Агент 1

- Не пишет веб/Android/ПК-клиентов и их UI. Только публикует контракт и тестовые утилиты (`server/scripts/loopback_test.py`) для проверки стыковки.
- Не выбирает клиентские библиотеки (flutter/webrtc-rs и т.п.) — это зона Агента 2.
- Не настраивает пользовательские устройства и NAT-оборудование (только `coturn` и конфиг ICE на сервере).

### 1.3. Структура репозитория (целевая)

```
teamspeak-python-clone/
├─ docs/
│  ├─ agent-1-server.md          # этот документ
│  ├─ api-contract.md            # S-45: OpenAPI + WS-контракт (источник истины для Агента 2)
│  └─ deploy.md                  # S-47: инструкция запуска (Docker и вручную)
├─ server/
│  ├─ manage.py
│  ├─ pyproject.toml             # ruff, pytest, метаданные
│  ├─ requirements/
│  │  ├─ base.txt                # django, djangorestframework, channels, daphne, aiortc, ...
│  │  ├─ dev.txt                 # pytest, pytest-django, pytest-asyncio, factory_boy, ruff
│  │  └─ prod.txt                # psycopg[binary], channels-redis, gunicorn, whitenoise
│  ├─ .env.example               # все переменные окружения без секретов
│  ├─ config/
│  │  ├─ __init__.py
│  │  ├─ settings/{base,dev,prod,test}.py
│  │  ├─ urls.py                 # /api/v1/, /admin/, /healthz
│  │  ├─ asgi.py                 # Django + Channels + Daphne
│  │  └─ routing.py              # websocket_urlpatterns: /ws/signaling/
│  ├─ apps/
│  │  ├─ accounts/               # User, RoomToken, JWT
│  │  ├─ guilds/                 # Guild, Channel, Membership, Invite
│  │  ├─ permissions/            # Role, ChannelGroup, Permission, Override, resolver
│  │  ├─ moderation/             # Ban, Kick/Mute-сервисы
│  │  ├─ signaling/              # SignalingConsumer, presence
│  │  ├─ sfu/                    # RoomManager, PeerSession, aiortc-транспорт
│  │  ├─ chat/                   # ChatMessage, история
│  │  ├─ files/                  # Attachment, хранилище
│  │  └─ audit/                  # AuditLog, signals
│  ├─ tests/                     # pytest: unit, api, signaling, sfu (loopback)
│  ├─ scripts/
│  │  ├─ check_aiortc.py         # S-04: smoke aiortc/Opus на Windows
│  │  └─ loopback_test.py        # S-26: два peer'а в комнате
│  └─ docker/                    # Dockerfile, entrypoint.sh
├─ deploy/
│  ├─ docker-compose.yml         # django/daphne, redis, postgres, coturn, nginx
│  ├─ nginx/nginx.conf           # TLS, /ws/ upgrade, статика
│  └─ coturn/turnserver.conf
└─ .github/workflows/ci.yml
```

> Выделение `apps/` с пакетом `apps.<name>`: в `INSTALLED_APPS` указываем `"apps.accounts"` и т.д. (в каждом приложении свой `AppConfig`).

## 2. Точки стыковки с Агентом 2 (интерфейсный контракт)

Контракт базовый; детали фиксируются в `docs/api-contract.md` (S-45) и считаются источником истины после подтверждения Агентом 2.

### 2.1. REST `/api/v1/`

| Метод | Путь | Назначение |
|---|---|---|
| POST | `/api/v1/auth/register/` | регистрация (username, email, password) |
| POST | `/api/v1/auth/login/` | выдача `access`/`refresh` JWT |
| POST | `/api/v1/auth/refresh/` | обновление access-токена |
| POST | `/api/v1/auth/logout/` | отзыв refresh-токена |
| GET | `/api/v1/auth/me/` | профиль текущего пользователя |
| GET/POST | `/api/v1/servers/` | список / создание серверов |
| GET/PATCH/DELETE | `/api/v1/servers/{id}/` | сервер |
| GET | `/api/v1/servers/{id}/channels/` | дерево каналов |
| GET | `/api/v1/servers/{id}/members/` | участники и их роли |
| GET/POST | `/api/v1/servers/{id}/roles/` | роли сервера |
| GET/POST | `/api/v1/servers/{id}/bans/` | баны |
| GET/POST | `/api/v1/servers/{id}/invites/` | приглашения |
| POST | `/api/v1/servers/{id}/channels/` | создать канал (voice/text, parent, position) |
| GET/PATCH/DELETE | `/api/v1/channels/{id}/` | канал |
| GET | `/api/v1/channels/{id}/messages/` | история текстового чата |
| POST | `/api/v1/room-tokens/` | `{channel_id}` → краткосрочный токен входа в комнату (60–120 с) |
| POST | `/api/v1/channels/{id}/kick/` · `ban/` · `mute/` | модерация |
| GET | `/api/v1/servers/{id}/audit/` | журнал аудита |
| GET | `/healthz` | проверка живости |

### 2.2. WebSocket `/ws/signaling/?token=<room_token>`

Обёртка сообщения: JSON-объект с обязательным `type`, остальные поля — по типу. Формат, предлагаемый сервером (подлежит подтверждению):

- клиент → сервер: `join` `{channel_id, server_id}`, `leave`, `offer` `{sdp}`, `answer` `{sdp}`, `ice` `{candidate}`, `state_update` `{mute, deaf, ptt}`, `chat` `{text}`
- сервер → клиент: `joined` `{session_id, participants[], room}`, `participant_joined` `{participant}`, `participant_left` `{session_id, reason}`, `offer`/`answer`/`ice`, `state_update` `{session_id, mute, deaf, speaking}`, `chat` `{message}`, `error` `{code, message}`

Медиапоток — WebRTC (Opus, DTLS-SRTP) через SFU; ICE-серверы (STUN/TURN) сервер отдаёт в `joined` (поле `ice_servers`).

## 3. Фаза 0 — подготовка окружения (S-01 … S-07)

### [x] S-01. Ревизия окружения и фиксация версий
- **Цель:** убедиться, что в системе есть всё нужное, и зафиксировать фактические версии в `docs/env-report.md`.
- **Шаги:**
  1. Выполнить в PowerShell: `python --version`, `py -0p` (список установленных Python), `pip --version`, `git --version`, `docker --version`, `java -version`.
  2. Проверить наличие Python 3.12 (`py -3.12 --version`); если нет — установить 3.12 с python.org (3.14 использовать не как основной: часть колёс `aiortc`/`av` может отсутствовать).
  3. Проверить доступность `C:\Program Files\Redis`, Postgres (служба) и Docker Desktop; зафиксировать «есть/нет» в отчёте.
  4. Проверить Visual C++ Redistributable (x64) — нужен для колёс `av`/`aiortc` на Windows; зафиксировать версию.
  5. Записать результаты в `docs/env-report.md` (таблица: компонент, версия, статус).
- **Критерии готовности:**
  - [ ] `docs/env-report.md` создан, все проверки выполнены, для каждого отсутствующего компонента указан план установки.
  - [ ] Основной интерпретатор — Python 3.12, путь зафиксирован.
- **Оценка:** 0.5 д.
- **Зависимости:** —
- **Риски/примечания:** не полагаться на то, что что-то уже установлено; для Redis/Postgres в MVP предусмотрен fallback (SQLite + InMemoryChannelLayer), но Docker должен быть проверен здесь, т.к. от него зависит S-47.

### [x] S-02. Каркас репозитория и виртуальное окружение Python 3.12
- **Цель:** создать структуру каталогов из раздела 1.3 и изолированное окружение.
- **Шаги:**
  1. `git init` в `teamspeak-python-clone/` (если ещё не инициализирован), настроить `.gitignore` (`.venv/`, `__pycache__/`, `*.sqlite3`, `.env`, `media/`, `.pytest_cache/`, `.ruff_cache/`).
  2. `py -3.12 -m venv server/.venv`; активировать: `server\.venv\Scripts\Activate.ps1` (при ошибке политики: `Set-ExecutionPolicy -Scope Process RemoteSigned`).
  3. Создать каталоги `server/apps/`, `server/config/`, `server/tests/`, `server/scripts/`, `server/requirements/`, `deploy/`, `docs/`, `.github/workflows/`.
  4. Обновить `pip`: `python -m pip install --upgrade pip`.
  5. Добавить `server/.env.example` и `server/pyproject.toml` (пустой каркас).
  6. Первый коммит: `git add -A; git commit -m "chore: repo skeleton"`.
- **Критерии готовности:**
  - [ ] `server\.venv\Scripts\python.exe -c "import sys; print(sys.version)"` печатает 3.12.x.
  - [ ] `git status` чистый, `.venv` в игноре.
- **Оценка:** 0.5 д.
- **Зависимости:** S-01
- **Риски/примечания:** на Windows PowerShell 5.1 `Activate.ps1` может блокироваться ExecutionPolicy — лечится `-Scope Process`.

### [x] S-03. Зависимости проекта и воспроизводимая установка
- **Цель:** зафиксировать весь стек в `requirements/` и установить его.
- **Шаги:**
  1. `server/requirements/base.txt`: `Django>=5.0,<5.2`, `djangorestframework`, `djangorestframework-simplejwt`, `channels`, `daphne`, `aiortc`, `django-cors-headers`, `django-environ` (или `python-dotenv`), `drf-spectacular`, `av` (транзитивно с aiortc — проверить).
  2. `server/requirements/dev.txt`: `-r base.txt`, `pytest`, `pytest-django`, `pytest-asyncio`, `factory_boy`, `ruff`, `coverage`.
  3. `server/requirements/prod.txt`: `-r base.txt`, `psycopg[binary]`, `channels-redis`, `redis`, `gunicorn`, `whitenoise`, `prometheus-client`.
  4. Установить: `pip install -r requirements/dev.txt`; зафиксировать точные версии в `requirements/lock-dev.txt` (`pip freeze > requirements/lock-dev.txt`).
  5. Проверить импорты: `python -c "import django, rest_framework, channels, daphne, aiortc, av; print('ok')"`.
- **Критерии готовности:**
  - [ ] `pip install -r requirements/dev.txt` завершается без ошибок на чистом venv.
  - [ ] Команда проверки импортов печатает `ok`; версии записаны в lock-файл.
- **Оценка:** 0.5 д.
- **Зависимости:** S-02
- **Риски/примечания:** `aiortc` тянет `av` (PyAV) и `cryptography`; на Windows колёса под cp312 обычно есть — если сборка из исходников, проверить наличие компилятора/VC++ (см. S-04). Не смешивать Python 3.14 и 3.12 в одном venv.

### [x] S-04. Smoke-проверка aiortc и Opus на Windows
- **Цель:** доказать, что медиастек работает на машине разработчика до написания SFU.
- **Шаги:**
  1. `server/scripts/check_aiortc.py`: импорт `aiortc`, печать версии; создание `RTCPeerConnection`; `RTCRtpSender`/`RTCRtpReceiver`; проверка `aiortc.codecs` (наличие Opus: `get_capabilities("audio")` содержит `audio/opus`).
  2. В скрипте — локальный loopback: два `RTCPeerConnection` в одном процессе, `AudioStreamTrack` (синус/тишина) → `MediaStreamTrack` через `RTCRtpSender`, обмен offer/answer, приём пакетов ≥ 10 штук за 1–2 с.
  3. Запустить: `python server/scripts/check_aiortc.py`; при ошибке импорта — установить VC++ Redistributable и переустановить `av`/`aiortc`.
  4. Проверить порт/сеть: `netstat -ano | findstr 8000` (свободен ли 8000).
  5. Результат записать в `docs/env-report.md`.
- **Критерии готовности:**
  - [ ] Скрипт печатает `opus: found`, `loopback: 10+ packets received`, код возврата 0.
  - [ ] В `docs/env-report.md` отмечено «aiortc на Windows: OK».
- **Оценка:** 1 д.
- **Зависимости:** S-03
- **Риски/примечания:** главный технический риск Фазы 0. Если loopback не идёт из-за отсутствия Opus/VC++ — зафиксировать как блокер и рассмотреть альтернативу (напр., `aiortc` в WSL2/Docker), но не менять архитектуру без согласования.

### [x] S-05. Конфигурация Django по окружениям (12-factor)
- **Цель:** единый `config/settings/` с разделением dev/prod/test и чтением из `.env`.
- **Шаги:**
  1. Создать `config/settings/base.py`: `SECRET_KEY` из env, `INSTALLED_APPS` (django.contrib.*, rest_framework, corsheaders, channels, drf_spectacular, apps.*), `MIDDLEWARE`, `REST_FRAMEWORK` (JWT-аутентификация по умолчанию, пагинация, throttling-классы), `CHANNEL_LAYERS` (in-memory для dev/test, `channels_redis` для prod по env).
  2. `dev.py`: `DEBUG=True`, SQLite, `ALLOWED_HOSTS=['*']`, in-memory channel layer.
  3. `prod.py`: `DEBUG=False`, Postgres (`psycopg`), Redis, `SECURE_*`, `ALLOWED_HOSTS` из env.
  4. `test.py`: SQLite in-memory, `PASSWORD_HASHERS` быстрые, `CHANNEL_LAYERS` in-memory.
  5. Заполнить `.env.example`: `DJANGO_SETTINGS_MODULE`, `SECRET_KEY`, `DEBUG`, `DATABASE_URL`, `REDIS_URL`, `JWT_ACCESS_MINUTES`, `ROOM_TOKEN_TTL_SECONDS`, `TURN_URL`, `TURN_USER`, `TURN_PASS`, `CORS_ALLOWED_ORIGINS`, `MEDIA_ROOT`, `MAX_UPLOAD_MB`.
  6. `manage.py` читает `DJANGO_SETTINGS_MODULE` по умолчанию `config.settings.dev`.
- **Критерии готовности:**
  - [ ] `python manage.py check --settings=config.settings.dev` и `--settings=config.settings.test` — «System check identified no issues».
  - [ ] `.env.example` содержит все переменные, используемые в коде (проверка grep'ом).
- **Оценка:** 0.5 д.
- **Зависимости:** S-03
- **Риски/примечания:** `SECRET_KEY` в dev — только dev-значение; в prod отсутствие переменной должно ронять старт.

### [x] S-06. Скелет Django + ASGI + Channels + Daphne
- **Цель:** работающий HTTP- и WS-каркас с healthcheck.
- **Шаги:**
  1. `django-admin startproject config server` (либо вручную) и создать приложения `python manage.py startapp accounts apps/accounts` и аналогично для остальных (можно на последующих задачах).
  2. `config/asgi.py`: `ProtocolTypeRouter({"http": django_asgi_app, "websocket": AuthMiddlewareStack(URLRouter(websocket_urlpatterns))})`; `config/routing.py` — пустой список маршрутов.
  3. `config/urls.py`: `/admin/`, `/api/v1/` (пока пусто), `/healthz/` → `JsonResponse({"status":"ok"})`.
  4. Запуск: `daphne -b 127.0.0.1 -p 8000 config.asgi:application`; проверить `curl.exe http://127.0.0.1:8000/healthz/` (в PowerShell — `curl.exe`, не алиас `curl`).
  5. Убедиться, что WS-эндпоинт `/ws/signaling/` отвечает корректным отказом (пока нет consumer'а).
- **Критерии готовности:**
  - [ ] `curl.exe http://127.0.0.1:8000/healthz/` → `{"status": "ok"}`.
  - [ ] `python manage.py runserver` тоже поднимается (Channels 4 + Daphne), предупреждений об ASGI нет.
- **Оценка:** 1 д.
- **Зависимости:** S-05
- **Риски/примечания:** Channels 4 требует `daphne` в `INSTALLED_APPS` первым, чтобы `runserver` использовал ASGI.

### [x] S-07. Инструменты качества: pytest, ruff, pre-commit, git
- **Цель:** единая точка проверки качества до написания кода.
- **Шаги:**
  1. `pyproject.toml`: `[tool.pytest.ini_options]` (`DJANGO_SETTINGS_MODULE = "config.settings.test"`, `asyncio_mode = "auto"`, `testpaths = ["tests"]`, `pythonpath = ["."]`); `[tool.ruff]` (line-length 100, target py312, select E,F,I,B,UP).
  2. Создать `tests/test_health.py` — простой тест `/healthz/`.
  3. `ruff check .` и `pytest -q` — оба зелёные.
  4. Опционально `pre-commit`: `repos` с `ruff` и `pytest` (или локальный hook `.git/hooks/pre-commit`); `.gitignore` дополнен.
  5. Коммит «chore: tooling».
- **Критерии готовности:**
  - [ ] `pytest -q` → `1 passed`.
  - [ ] `ruff check .` → `All checks passed!`.
- **Оценка:** 0.5 д.
- **Зависимости:** S-02
- **Риски/примечания:** Node.js не установлен — pre-commit (Python-пакет) работает без него; не выбирать husky/eslint.

**Итог Фазы 0: 7 задач, 4.5 дня.** Выход фазы: пустой, но запускаемый ASGI-проект с проверенным медиастеком и тестовым тулингом.

## 4. Фаза 1 — MVP-ядро (S-08 … S-28)

> Цель фазы: **два браузера в одной комнате слышат друг друга < 500 мс в локальной сети** (проверяется в S-27), при этом есть аутентификация, серверы, каналы, базовые права, модерация и чат.

### [x] S-08. Доменные модели ядра: User, Guild, Channel, Membership
- **Цель:** базовая схема данных, на которой строятся API и сигналинг.
- **Шаги:**
  1. `accounts.User` — кастомный `AbstractUser` (`email` уникальный, `display_name`, `avatar`, `is_server_admin`, `created_at`); `AUTH_USER_MODEL = "accounts.User"`.
  2. `guilds.Guild` (сервер): `name`, `slug`, `owner FK User`, `description`, `max_users`, `icon`, `created_at`, `is_public`.
  3. `guilds.Channel`: `guild FK`, `parent FK self null`, `name`, `kind` (`voice`/`text`), `position`, `max_users`, `bitrate`, `is_default`, `created_at`; ограничение `unique(guild, parent, name)`; индекс по `guild, parent, position`.
  4. `guilds.Membership`: `user FK`, `guild FK`, `nickname`, `joined_at`, `is_owner`; `unique(user, guild)`.
  5. `guilds.Invite` (черновик полей: `code`, `guild`, `channel`, `created_by`, `expires_at`, `max_uses`, `uses`, `is_revoked`).
  6. `manage.py makemigrations` и `migrate`.
- **Критерии готовности:**
  - [ ] `python manage.py migrate` на пустой БД проходит; `python manage.py makemigrations --check` — «No changes detected».
  - [ ] В `tests/test_models.py` тесты: создание Guild/Channel/Membership, уникальность `(user, guild)`, каскадное удаление Guild→Channel.
- **Оценка:** 1 д.
- **Зависимости:** S-06
- **Риски/примечания:** кастомный `User` нужно объявить до первых миграций — иначе болезненная миграция `AUTH_USER_MODEL`; древовидность каналов — через `parent` (adjacency list), без сторонних библиотек (при необходимости позже — `django-mptt`, но для десятков каналов не нужен).

### [x] S-09. Миграции, сиды и bootstrap-команда
- **Цель:** воспроизводимое наполнение БД для разработки и тестов.
- **Шаги:**
  1. Management-команда `bootstrap`: создаёт admin-пользователя (`admin`/`admin`, только dev), демо-сервер, каналы «Lobby» (voice) и «General» (text), роль `Default`.
  2. Фикстуры или фабрики для тестов (заготовка `tests/factories.py`).
  3. Добавить `make`-подобные скрипты PowerShell (`server/scripts/dev.ps1`: bootstrap + runserver).
  4. Проверить `python manage.py bootstrap` дважды — идемпотентность (get_or_create).
- **Критерии готовности:**
  - [ ] Повторный `bootstrap` не падает и не дублирует записи.
  - [ ] Тест `test_bootstrap_idempotent` проходит.
- **Оценка:** 0.5 д.
- **Зависимости:** S-08
- **Риски/примечания:** dev-пароль admin не должен попадать в prod-команду; в prod bootstrap отключается флагом.

### [ ] S-10. Аутентификация: регистрация/логин, JWT + сессии
- **Цель:** пользователь может зарегистрироваться, войти и получить access/refresh.
- **Шаги:**
  1. Эндпоинты: `POST /api/v1/auth/register/`, `POST /api/v1/auth/login/` (simplejwt `TokenObtainPairView` с override для ответа с `user`), `POST /api/v1/auth/refresh/`, `POST /api/v1/auth/logout/` (blacklist refresh), `GET /api/v1/auth/me/`.
  2. `SIMPLE_JWT`: `ACCESS_TOKEN_LIFETIME=15m`, `REFRESH_TOKEN_LIFETIME=30d`, `ROTATE_REFRESH_TOKENS=True`, `BLACKLIST_AFTER_ROTATION=True`, `AUTH_HEADER_TYPES=("Bearer",)`.
  3. Сериализаторы с валидацией пароля (`validate_password`), уникальности `username`/`email`.
  4. Подключить `rest_framework_simplejwt.token_blacklist` в `INSTALLED_APPS`, миграции.
  5. Тесты: регистрация, логин, refresh, logout (старый refresh отклонён), доступ к `/me/` без токена → 401.
- **Критерии готовности:**
  - [ ] `pytest tests/test_auth.py` — все тесты зелёные.
  - [ ] `curl.exe -X POST http://127.0.0.1:8000/api/v1/auth/register/ -H "Content-Type: application/json" -d '{\"username\":\"u1\",\"password\":\"S3curePass!\"}'` → 201.
- **Оценка:** 1.5 д.
- **Зависимости:** S-08, S-09
- **Риски/примечания:** не отдавать `password`/`is_superuser` в ответах; `DEFAULT_AUTHENTICATION_CLASSES` = JWT (и SessionAuthentication для браузера Django Admin).

### [ ] S-11. Room-токены краткого срока действия
- **Цель:** WS-подключение к комнате авторизуется одноразовым/короткоживущим токеном, а не долгоживущим JWT в query-string.
- **Шаги:**
  1. Модель `accounts.RoomToken`: `token` (UUID/random 32 байта, `unique`), `user FK`, `channel FK`, `guild FK`, `expires_at` (по умолчанию now + `ROOM_TOKEN_TTL_SECONDS`, 120 с), `used_at null`, `max_uses` (по умолчанию 1), `created_at`.
  2. `POST /api/v1/room-tokens/` (auth required) с `{channel_id}`: проверка членства в guild и права `join_channel` (пока — просто членство), создание токена, ответ `{token, expires_at, ws_url, ice_servers[]}`.
  3. В `joined` и в ответе токена отдавать `ice_servers` (STUN/TURN из settings; в dev — пустой список или публичный STUN не обязателен).
  4. Валидатор токена: не истёк, не использован (или uses < max_uses), канал голосовой, пользователь не забанен.
  5. Тесты: просроченный токен → отказ; повторное использование одноразового → отказ; чужой канал → 403.
- **Критерии готовности:**
  - [ ] `pytest tests/test_room_tokens.py` зелёный.
  - [ ] `curl.exe -X POST .../api/v1/room-tokens/ -H "Authorization: Bearer <access>" -d '{"channel_id": <id>}'` → 201 с `token`, `expires_at`, `ws_url`.
- **Оценка:** 1 д.
- **Зависимости:** S-10
- **Риски/примечания:** TTL должен быть больше времени установления WS-соединения; для переподключения клиент запрашивает новый токен. Не логировать сам токен.

### [ ] S-12. REST: серверы (Guild) — CRUD, членство
- **Цель:** управление серверами через API.
- **Шаги:**
  1. ViewSet `/api/v1/servers/`: список серверов, где пользователь — участник; создание (создатель становится owner + `Membership.is_owner=True`, создаются дефолтные каналы); retrieve/update/delete (только owner/admin).
  2. `GET /api/v1/servers/{id}/members/` — список участников с ролями (пагинация).
  3. `DELETE /api/v1/servers/{id}/members/{user_id}/` — выход/исключение из сервера.
  4. Права доступа: объектные проверки (пока — `IsMember`, `IsOwnerOrAdmin` из `permissions`-приложения; полноценный резолвер в S-15).
  5. Сериализаторы с вложенными счётчиками (`member_count`, `channel_count`).
  6. Тесты: CRUD, доступ не-участника → 403/404, каскад при удалении.
- **Критерии готовности:**
  - [ ] `pytest tests/test_servers_api.py` зелёный.
  - [ ] `curl.exe .../api/v1/servers/` с Bearer-токеном возвращает JSON-список.
- **Оценка:** 1 д.
- **Зависимости:** S-08, S-10
- **Риски/примечания:** не раскрывать чужие (непубличные) серверы: фильтрация queryset по членству.

### [ ] S-13. REST: каналы — дерево, порядок, типы (voice/text)
- **Цель:** CRUD каналов и отдача дерева для клиента.
- **Шаги:**
  1. `GET /api/v1/servers/{id}/channels/` — плоский список или вложенное дерево (`?tree=1`), поля: `id, name, kind, parent, position, max_users, bitrate, is_default`.
  2. `POST /api/v1/servers/{id}/channels/` — создание (валидация: `parent` из того же guild, `kind in {voice,text}`, уникальность имени в parent); `PATCH/DELETE /api/v1/channels/{id}/`.
  3. Перемещение/сортировка: `PATCH` с `parent`/`position` (или `POST /api/v1/channels/{id}/move/`), проверка запрета циклов (канал нельзя сделать потомком самого себя).
  4. Удаление канала: голосовые — только если пуст (или принудительно с правом `manage_channels`), текстовые — каскадно с сообщениями.
  5. Тесты: дерево из 3 уровней, запрет цикла, уникальность имени, 403 для не-админа.
- **Критерии готовности:**
  - [ ] `pytest tests/test_channels_api.py` зелёный.
  - [ ] `curl.exe .../api/v1/servers/1/channels/?tree=1` возвращает вложенную структуру.
- **Оценка:** 1.5 д.
- **Зависимости:** S-12
- **Риски/примечания:** порядок `position` не обязан быть плотным; при удалении родителя — стратегия `PROTECT` (запрет) или каскад — зафиксировать в тесте.

### [ ] S-14. Модели прав: Role (ServerGroup), ChannelGroup, Permission, Override
- **Цель:** схема для матрицы прав в духе TeamSpeak.
- **Шаги:**
  1. `permissions.Permission`: `code` (`unique`, напр. `join_channel`, `speak`, `send_messages`, `kick`, `ban`, `move_members`, `manage_channels`, `manage_roles`, `manage_invites`), `description`, `category`, `default_value` (bool).
  2. `permissions.Role` (ServerGroup): `guild FK`, `name`, `priority` (int, больше — выше), `is_default`, `is_owner`, `color`, `sort_order`; `unique(guild, name)`.
  3. `permissions.ChannelGroup`: `guild FK`, `name`, `priority`, `is_default` — группы/приоритеты канала (используем для приоритетов в канале и talk power).
  4. `permissions.RolePermission`: `role FK`, `permission FK`, `value` (bool / `None` = не задано), `grant`/`negate` опционально — на MVP достаточно `value ∈ {True, False}` + отсутствие записи = inherit.
  5. `permissions.PermissionOverride`: `channel FK` (null → серверный уровень), `role FK` null, `user FK` null, `permission FK`, `value` bool; ограничение — задан ровно один из `role`/`user`.
  6. `guilds.Membership` M2M на `Role` (`roles = ManyToManyField(Role, blank=True)`), `Channel` M2M на `ChannelGroup`.
  7. Создать management-команду `seed_permissions` с каноническим списком кодов прав.
- **Критерии готовности:**
  - [ ] `migrate` и `makemigrations --check` чистые.
  - [ ] `python manage.py seed_permissions` создаёт реестр прав (идемпотентно); тест на ограничение `role/user` в override.
- **Оценка:** 1 д.
- **Зависимости:** S-08, S-12
- **Риски/примечания:** коды прав фиксируем сразу, т.к. на них ссылаются тесты и клиент (отдавать реестр прав через API в S-29).

### [ ] S-15. Резолвер прав (наследование, приоритеты, negate/grant)
- **Цель:** функция `has_permission(user, guild, permission, channel=None) -> bool`, которой пользуются API, сигналинг и SFU.
- **Шаги:**
  1. Алгоритм: базовое `default_value` → значения ролей сервера (по убыванию `priority`; учитывать `is_owner`) → серверные override → цепочка каналов от корня к целевому (родитель → ребёнок) с override канала (user-override приоритетнее role-override; выше приоритет роли — сильнее) → для `negate`/`grant`-пар учитывать порядок как в TeamSpeak (упрощённо: явное значение перекрывает; фиксируем правила в docstring и тестах).
  2. Кэш на время запроса/сессии (`functools.lru_cache` или `cachetools` с инвалидацией по версии прав guild, `cache_version` в Redis — позже).
  3. Хелперы: `require_permission(perm, channel=None)` для DRF-permission-классов, `get_effective_permissions(user, guild, channel)` для API.
  4. Набор табличных unit-тестов: наследование от Default-роли, override отключает право на канале, роль с большим приоритетом перекрывает меньшую, owner всегда проходит (кроме явных negate невозможных прав), исключённый/забаненный не проходит.
  5. Тест производительности: 1000 проверок < 100 мс (на кэше).
- **Критерии готовности:**
  - [ ] `pytest tests/test_permissions.py` — ≥ 12 кейсов, все зелёные.
  - [ ] `has_permission` используется в `permissions`-классах DRF хотя бы для `manage_channels`/`kick`.
- **Оценка:** 2 д.
- **Зависимости:** S-14
- **Риски/примечания:** самая тонкая логика фазы; расхождения с TeamSpeak-семантикой задокументировать в `docs/permissions.md` и подтвердить с Агентом 2 (что именно клиент показывает).

### [ ] S-16. WS-сигналинг: базовый SignalingConsumer (auth, join/joined, leave)
- **Цель:** рабочее WebSocket-соединение `/ws/signaling/`, авторизованное room-токеном.
- **Шаги:**
  1. `signaling/consumers.py`: `SignalingConsumer(AsyncJsonWebsocketConsumer)`; в `connect()` — взять `token` из query-string, валидировать (S-11), при ошибке `close(code=4401)`; принять соединение и отправить `{"type":"hello","session_id":...}`.
  2. `receive_json`: диспетчер по `type` (`join`, `leave`, `offer`, `answer`, `ice`, `state_update`, `chat`); неизвестный тип → `error` `{code:"unknown_type"}`.
  3. `join`: проверить, что канал голосовой и существует; пометить `session_id`; ответить `joined` `{session_id, channel, participants[], ice_servers[]}`; подписаться на группу канала (`group_add(f"voice_{channel_id}", ...)`).
  4. `leave`: убрать из группы, уведомить остальных `participant_left`, закрыть peer-сессию (заглушка до S-22).
  5. `disconnect`: очистка (вызов `leave`-логики).
  6. Тест на `channels.testing.WebsocketCommunicator` (`pytest-asyncio`): подключение с невалидным токеном закрывается, с валидным — получает `hello`.
- **Критерии готовности:**
  - [ ] `pytest tests/test_signaling_basic.py` зелёный (валидный токен → `hello`; невалидный → close 4401).
  - [ ] Ручная проверка `websocat`/скриптом `scripts/ws_smoke.py`: `join` → `joined`.
- **Оценка:** 1.5 д.
- **Зависимости:** S-10, S-11, S-13
- **Риски/примечания:** Channels 4: `group_add`/`group_send` только с `channel_layer`; в тестах — `InMemoryChannelLayer`. Токен в query-string нельзя логировать.

### [ ] S-17. Presence-реестр и события участников
- **Цель:** кто в какой комнате, их состояние (mute/deaf/speaking), корректные события для всех.
- **Шаги:**
  1. `signaling/presence.py`: `PresenceRegistry` (интерфейс) + `InMemoryPresenceRegistry` (dict по `guild_id/channel_id`, блокировка `asyncio.Lock`) + задел `RedisPresenceRegistry` (S-50).
  2. Структура участника: `{session_id, user_id, username, channel_id, mute, deaf, ptt, speaking, joined_at}`.
  3. События: при `join` — `participant_joined` всем в канале; при `leave`/`disconnect` — `participant_left` с `reason`; `state_update` от клиента (`mute`, `deaf`, `ptt`) — валидация и broadcast `state_update` (включая `speaking`).
  4. Определение «говорит»: смена `speaking` при получении аудио от peer (хук из S-19/S-21), с троттлингом (не чаще 2 раз/с).
  5. Лидер/приоритет: при конфликте состояний — last-write-wins по `session_id`.
  6. Тесты: 2 клиента в комнате видят друг друга; `state_update` доходит; после disconnect — `participant_left` и очистка реестра.
- **Критерии готовности:**
  - [ ] `pytest tests/test_presence.py` зелёный (сценарий join/state_update/leave для 2 участников).
  - [ ] После `disconnect` в реестре не остаётся «призраков» (тест).
- **Оценка:** 1.5 д.
- **Зависимости:** S-16, S-15
- **Риски/примечания:** in-memory реестр не переживает несколько процессов — осознанное ограничение MVP, решение в S-50.

### [ ] S-18. SFU: RoomManager, транспорт aiortc и жизненный цикл комнаты
- **Цель:** серверный медиатранспорт на комнату, без которого нет SFU.
- **Шаги:**
  1. `sfu/manager.py`: `RoomManager` (singleton на процесс) — `get_room(channel_id)`, `create_room`, `remove_room_if_empty`; `Room` хранит `peers: dict[session_id, PeerSession]`, `asyncio.Lock`.
  2. `sfu/peer.py`: `PeerSession` — обёртка над `aiortc.RTCPeerConnection`; `add_track_receiver` / `create_offer` / `set_remote_description` / `close`.
  3. Конфигурация: `RTCConfiguration(ice_servers=[RTCIceServer(urls=...)])` из настроек; `audio` кодек — Opus (проверка в `get_capabilities`).
  4. Настройки Opus на отправку (`RTCRtpSender`/`RTCRtpTransceiver`): `maxaveragebitrate`, `stereo=0` (моно), `useinbandfec=1`, `ptime=20` — через `setCodecPreferences`/параметры кодека, если доступно в вашей версии aiortc; иначе — задокументировать ограничение.
  5. Логирование жизненного цикла: created/closed, число peer'ов; закрытие комнаты при `peers == 0` через таймер-«хвост» (30 с).
  6. Unit-тест: `RoomManager` создаёт/возвращает одну комнату на `channel_id`, закрывает пустую; `PeerSession` создаётся и закрывается без утечек (чек `pc.connectionState`).
- **Критерии готовности:**
  - [ ] `pytest tests/test_room_manager.py` зелёный.
  - [ ] `python server/scripts/check_aiortc.py` по-прежнему зелёный после появления `sfu/`.
- **Оценка:** 1.5 д.
- **Зависимости:** S-04, S-07
- **Риски/примечания:** `RoomManager` в памяти процесса; при нескольких процессах (S-51) нужна маршрутизация по `channel_id` → процесс. aiortc не поддерживает simulcast — учитывать при S-41.

### [ ] S-19. SFU: приём аудиотрека (публикация) и настройки Opus
- **Цель:** участник присылает свой аудиотрек через SFU.
- **Шаги:**
  1. В `PeerSession` хранить входящий `audio_track` (`MediaStreamTrack` из `RTCRtpReceiver`); после `set_remote_description`/`track`-события — зарегистрировать трек в комнате (`room.publish(session_id, track)`).
  2. Проверка: трек должен быть аудио (`track.kind == "audio"`), иначе — `error` и игнор.
  3. Хук активности: при чтении кадров из входящего трека (`recv()` в обёртке) фиксировать `last_audio_at` и уровень (RMS) — для `speaking` и `last_seen` (S-21).
  4. Ограничение: один аудиотрек на сессию (повторная публикация заменяет трек).
  5. Тест (loopback): один `aiortc`-peer с `AudioStreamTrack` публикует в комнату → `room.participants[sid].track is not None` и кадры читаются.
- **Критерии готовности:**
  - [ ] `pytest tests/test_sfu_publish.py` — трек зарегистрирован, ≥ 5 кадров прочитано.
  - [ ] Входящий трек закрывается при `leave` без исключений (`track.stop()`/`pc.close()`).
- **Оценка:** 1 д.
- **Зависимости:** S-18
- **Риски/примечания:** чтение трека должен кто-то потреблять; если подписчиков нет — читать в фоновом task'е-«стопке», иначе буфер переполнится. Не блокировать event loop: `recv()` — async.

### [ ] S-20. SFU: раздача треков остальным участникам (подписки)
- **Цель:** каждый участник получает аудио всех остальных (SFU: 1 вход → N выходов).
- **Шаги:**
  1. При `join` нового peer'а: для каждого уже публикующего трека добавить `RTCRtpSender` новому peer'у с **отдельным** `MediaStreamTrack` (или relay-обёрткой `TrackRelay`), т.к. один aiortc-трек нельзя отдавать нескольким sender'ам.
  2. Реализовать `TrackRelay(MediaStreamTrack)`: подписка на «шину» входящего трека (`fan-out` через `asyncio.Queue` на подписчика с ограничением размера, при переполнении — дроп старых кадров, не блокируя источник).
  3. Симметрично: новому peer'у добавляются relay-треки всех существующих; существующим — relay нового.
  4. При `leave`/закрытии peer'а — отписать его relay от шины и `stop()`; при закрытии комнаты — остановить все relay.
  5. Учесть self-exclusion: свой трек участнику не отдаётся.
  6. Тест (loopback): 2 peer'а → у каждого `receiver.track` приносит ≥ 10 кадров за 1 с; 3 peer'а — то же; при уходе одного оставшиеся не падают.
- **Критерии готовности:**
  - [ ] `pytest tests/test_sfu_relay.py` зелёный для 2 и 3 участников.
  - [ ] Нет роста числа task'ов после 10 циклов join/leave (проверка `asyncio.all_tasks()`).
- **Оценка:** 2 д.
- **Зависимости:** S-19
- **Риски/примечания:** ключевая сложность — «один источник → много потребителей» в aiortc; без relay-обёртки второй sender получит тот же трек и не заработает. Backpressure обязателен, иначе один медленный клиент тормозит всех.

### [ ] S-21. SFU: mute/PTT, детект «говорит», таймауты и отключение неактивных
- **Цель:** голосовое состояние в реальном времени и защита от «мёртвых» сессий.
- **Шаги:**
  1. `PeerSession.muted` / `ptt` (push-to-talk): при `state_update` от клиента сервер игнорирует/пропускает аудио (не отдаёт подписчикам, пока mute или ptt=False).
  2. `speaking`: по RMS входящих кадров (порог из настроек, напр. -40 dBFS) с гистерезисом (hold 300 мс), троттлинг событий `state_update` в комнату.
  3. Keepalive: клиент шлёт `state_update`/ping; сервер хранит `last_seen` (обновляется при любом WS-сообщении и при приходе аудиокадров); при отсутствии активности > `IDLE_TIMEOUT_SECONDS` (напр. 90 с) — close + `participant_left` `{reason:"timeout"}`.
  4. Явный `leave` и закрытие WS: немедленный `pc.close()`, очистка relay.
  5. Метрика: `sfu_speaking_events_total`, `sfu_disconnects_total{reason}` (счётчики в памяти, экспорт в S-49).
  6. Тесты: mute → подписчик не получает кадры; ptt=False → тишина; таймаут закрывает сессию (с `IDLE_TIMEOUT_SECONDS=0.2` в тесте); speaking-событие приходит после подачи сигнала.
- **Критерии готовности:**
  - [ ] `pytest tests/test_sfu_state.py` зелёный (4 сценария).
  - [ ] После таймаута WS закрыт, `participant_left` разослан, комната очищается.
- **Оценка:** 1.5 д.
- **Зависимости:** S-18, S-19
- **Риски/примечания:** не путать mute (клиент/сервер) и «тишину» — при mute отправлять подписчикам `state_update`, а не рвать трек.

### [ ] S-22. Связка сигналинга и SFU: offer/answer/ice, контракт ошибок
- **Цель:** WebRTC-обмен через WS; клиент получает/отправляет SDP и ICE, сервер управляет peer'ами.
- **Шаги:**
  1. В consumer'е на `join`: создать `PeerSession` в комнате, отправить клиенту `joined` (с `ice_servers`) и инициировать `offer` от сервера (сервер — offerer, как в типовом SFU): `pc.createOffer()` → `setLocalDescription` → отправить `{"type":"offer","sdp":...}`.
  2. `answer` от клиента → `setRemoteDescription`; `ice` от клиента → `addIceCandidate`; `ice` от сервера → пересылать клиенту (trickle).
  3. Обработка ренайсхождений: `join` на уже занятый `session_id` → `error` `{code:"already_joined"}`; `answer` без offer → `error` `{code:"no_offer"}`; невалидный SDP → `error` `{code:"bad_sdp"}` (без падения consumer'а).
  4. Таймаут handshake (15 с) → `error` `{code:"handshake_timeout"}`, close.
  5. Все ошибки — в едином формате `{type:"error", code, message, request_type?}`.
  6. Тест на `WebsocketCommunicator` + реальный `aiortc`-клиент в тесте: сервер шлёт offer, тест-клиент отвечает answer, ICE-обмен, состояние `connected`.
- **Критерии готовности:**
  - [ ] `pytest tests/test_signaling_webrtc.py` зелёный: `connectionState` становится `connected` за < 5 с на localhost.
  - [ ] Тест на невалидный `answer` → приходит `error`, соединение не падает.
- **Оценка:** 2 д.
- **Зависимости:** S-16, S-17, S-20, S-21
- **Риски/примечания:** порядок ICE-кандидатов (до `setRemoteDescription`) — буферизовать; не блокировать WS-приёмник на `recv()` (все вызовы aiortc — в отдельных task'ах).

### [ ] S-23. Текстовый чат: WS `chat` + REST-история
- **Цель:** текстовые каналы с доставкой в реальном времени и историей.
- **Шаги:**
  1. Модель `chat.ChatMessage`: `channel FK` (text), `author FK`, `text` (до 4000 символов), `created_at`, `edited_at`; индекс `(channel, -created_at)`.
  2. WS-сообщение `chat` `{text, channel_id?}`: проверка права `send_messages` в канале (S-15), сохранение, broadcast `chat` `{id, channel_id, author:{id,username}, text, created_at}` в группу `text_{channel_id}`.
  3. REST: `GET /api/v1/channels/{id}/messages/?before=&limit=50` (пагинация курсором), `POST` для отправки без WS (fallback), `DELETE` для модераторов.
  4. Клиент подписывается на текстовый канал через `join` с `channel_id` текстового канала (или отдельный `subscribe_text` — согласовать в контракте).
  5. Санитизация: отклонять пустые/слишком длинные сообщения, rate limit 5 сообщений/сек на пользователя (`error` `{code:"rate_limited"}`).
  6. Тесты: сообщение из WS доходит второму клиенту; история возвращает 2 сообщения; пустое/длинное → ошибка; не-участник → 403.
- **Критерии готовности:**
  - [ ] `pytest tests/test_chat.py` зелёный.
  - [ ] `curl.exe .../api/v1/channels/{id}/messages/` возвращает историю.
- **Оценка:** 1 д.
- **Зависимости:** S-16, S-15
- **Риски/примечания:** чат-события идут через тот же WS, что и сигналинг; следить, чтобы `chat` не попадал в SFU-обработчики.

### [ ] S-24. Модерация MVP: kick, ban, server/channel mute, move
- **Цель:** базовые административные действия, доступные из REST и влияющие на активные сессии.
- **Шаги:**
  1. Модели `moderation.Ban`: `guild FK`, `user FK null` (бан по user_id), `ip null`, `reason`, `created_by`, `created_at`, `expires_at null` (null = навсегда), `is_active`; `moderation.Mute`: `guild`, `user`, `channel null` (null = серверный), `until null`, `reason`, `created_by`.
  2. Эндпоинты: `POST /api/v1/servers/{id}/bans/` (право `ban`), `DELETE .../bans/{id}/` (разбан), `POST /api/v1/channels/{id}/kick/` `{user_id, reason}` (право `kick`), `POST /api/v1/mutes/` `{guild, user, channel?, until?}` (право `mute_members`).
  3. Кик: найти активные `ClientSession`/WS-сессии пользователя в guild → отправить `error` `{code:"kicked", reason}` → `close(4403)` → очистить SFU.
  4. Бан: то же + запись в `Ban` + запрет `room-token` и входа в guild (проверка в S-11-валидаторе и в `join`).
  5. Муты: проверка при `speak`/`join`; серверный mute блокирует аудио независимо от клиентского `mute`.
  6. Тесты: кик закрывает WS (проверка close-code), забаненный не получает room-token (403), замученный не публикует аудио.
- **Критерии готовности:**
  - [ ] `pytest tests/test_moderation.py` зелёный (кик, бан, разбан, мут).
  - [ ] `curl.exe -X POST .../api/v1/channels/1/kick/ -H "Authorization: Bearer <admin>" -d '{"user_id": 2}'` → 204.
- **Оценка:** 1.5 д.
- **Зависимости:** S-15, S-17
- **Риски/примечания:** кик/бан должен уметь «дотянуться» до сессии в другом процессе — в MVP процессы один; задел под Redis Pub/Sub (S-50) заложить в виде события `session_revoke`.

### [ ] S-25. Приглашения (Invite)
- **Цель:** управление доступом на сервер через инвайт-ссылки.
- **Шаги:**
  1. `POST /api/v1/servers/{id}/invites/` `{expires_in_hours?, max_uses?, channel_id?}` → `{code, url}` (право `manage_invites`/owner); `GET` список; `DELETE /api/v1/invites/{code}/` — отзыв.
  2. `POST /api/v1/invites/{code}/accept/` — вступление в guild (создать `Membership`, выдать `Default`-роль), проверки: истёк/отозван/uses исчерпан/бан → 403/410.
  3. Уникальность `code` (secrets.token_urlsafe(8)), инкремент `uses` атомарно (`F()`).
  4. Тесты: вступление по инвайту, повторный отзыв, истёкший инвайт, забаненный пользователь.
- **Критерии готовности:**
  - [ ] `pytest tests/test_invites.py` зелёный.
  - [ ] `curl.exe -X POST .../api/v1/invites/<code>/accept/` → 200 и появляется участник.
- **Оценка:** 0.5 д.
- **Зависимости:** S-12, S-10
- **Риски/примечания:** не отдавать список инвайтов не-админам (утечка кодов).

### [ ] S-26. Pytest loopback-тест SFU: два peer'а в комнате слышат друг друга
- **Цель:** автоматическое доказательство работы медиаплоскости (без браузера).
- **Шаги:**
  1. `tests/sfu_harness.py`: тестовый «клиент» на `aiortc` — подключается к потребителю/комнате, публикует `AudioStreamTrack` (синус 440 Гц, 48 кГц, моно, 20 мс кадры), принимает входящие треки и считает кадры (`recv()`).
  2. `tests/test_sfu_loopback.py`: два клиента (A и B) в одной комнате; A публикует трек, B принимает; проверка: B получил ≥ 20 аудиокадров за ≤ 2 с; затем симметрично (B → A); затем уход A закрывает relay у B без ошибок.
  3. Проверка задержки в тесте (не строгая): время от `put` кадра до его получения подписчиком < 500 мс на loopback; печатать медиану.
  4. Прогнать 10 циклов join/leave — без утечек task'ов.
  5. Опционально: тест с подачей тишины (mute) — подписчик не получает «звучащих» кадров.
- **Критерии готовности:**
  - [ ] `pytest tests/test_sfu_loopback.py -v` — зелёный, выводит медианную задержку.
  - [ ] Тест включён в CI-набор (S-48) и не флакает на 5 последовательных запусках.
- **Оценка:** 2 д.
- **Зависимости:** S-20, S-21
- **Риски/примечания:** loopback на Windows может быть чувствителен к таймингам — давать разумные допуски (≥ 20 кадров, таймаут 5 с), не привязываться к точным миллисекундам.

### [ ] S-27. Браузерный smoke-тест MVP: два браузера, задержка < 500 мс
- **Цель:** проверить сквозной путь с реальным веб-клиентом и зафиксировать измерение.
- **Шаги:**
  1. Согласовать с Агентом 2 готовность веб-клиента, реализующего контракт раздела 2 (WS + RTCPeerConnection, `getUserMedia({audio:true})`).
  2. Поднять сервер (`daphne`), открыть два браузера (Chrome/Edge), зарегистрировать двух пользователей, войти в один voice-канал.
  3. Проверить: `participant_joined`/`state_update` в обоих, слышимость в обе стороны.
  4. Замерить задержку: измерительный стенд — короткий тон/щелчок в клиенте A, запись/таймкод в клиенте B; либо серверные метки времени на кадре (`put` → `recv`) — зафиксировать медиану и p95.
  5. Проверить сценарии: mute одного (второй не слышит), disconnect (второй получает `participant_left`), переподключение (новый room-токен → снова в комнате).
  6. Записать результат в `docs/mvp-acceptance.md` (дата, браузеры, ОС, задержки, замечания).
- **Критерии готовности:**
  - [ ] В `docs/mvp-acceptance.md` зафиксировано: «два браузера слышат друг друга, медиана задержки < 500 мс в локальной сети».
  - [ ] Все 3 сценария (mute, disconnect, reconnect) пройдены вручную и описаны.
- **Оценка:** 1.5 д.
- **Зависимости:** S-22, S-23, S-24; внешняя — веб-клиент Агента 2
- **Риски/примечания:** браузеры требуют secure context для `getUserMedia`: `http://localhost` разрешён, для LAN-IP нужен HTTPS (S-44). Если веб-клиент ещё не готов — проверить хотя бы `scripts/loopback_test.py` через headless-браузер/страницу-заглушку и перенести приёмку.

### [ ] S-28. Базовая безопасность MVP: CORS, rate limit, валидация, секреты
- **Цель:** закрыть очевидные дыры до выхода MVP.
- **Шаги:**
  1. `django-cors-headers`: `CORS_ALLOWED_ORIGINS` из env (dev — `http://localhost:5173`, `http://localhost:3000`), `CORS_ALLOW_CREDENTIALS=True`.
  2. DRF throttle-классы: анонимный/пользовательский (напр. 60/мин), скоуп `auth` для login/register (10/мин), `room_token` (30/мин); ответ 429.
  3. Валидация всех входных JSON-схем (DRF-сериализаторы, лимиты длин, `channel_id`-валидация в WS).
  4. Запрет `DEBUG` в prod, `SECRET_KEY` только из env, `.env` в `.gitignore`, проверка `python manage.py check --deploy` (устранить критичные предупреждения).
  5. Заголовки безопасности: `SECURE_CONTENT_TYPE_NOSNIFF`, `X_FRAME_OPTIONS=DENY`, `SESSION_COOKIE_HTTPONLY`, `CSRF_COOKIE_HTTPONLY` (для prod).
  6. Тесты: 429 после N+1 login-запросов; CORS-заголовок для разрешённого origin; отклонение слишком длинного поля.
- **Критерии готовности:**
  - [ ] `pytest tests/test_security_basic.py` зелёный.
  - [ ] `python manage.py check --deploy --settings=config.settings.prod` — без `ERROR`/критичных `WARNING` (или каждая оставшаяся описана).
- **Оценка:** 1 д.
- **Зависимости:** S-10, S-16
- **Риски/примечания:** `SECURE_SSL_REDIRECT` и HSTS включать только в prod (S-44), иначе локальная разработка сломается.

**Итог Фазы 1: 21 задача, 28 дней.** Выход фазы: MVP-критерий достигнут и зафиксирован, есть тесты API, сигналинга и SFU.

## 5. Фаза 2 — полнота TeamSpeak-функционала (S-29 … S-49)

> Цель фазы: сервер функционально сравним с TeamSpeak 3 (роли/права/приоритеты, иерархия каналов, баны/муты, файлы, аудит, админка), готов к развёртыванию в Docker и CI.

### [ ] S-29. Управление ролями, группами каналов и назначениями
- **Цель:** CRUD ролей/ServerGroup и ChannelGroup + назначение их участникам и каналам.
- **Шаги:**
  1. `GET/POST /api/v1/servers/{id}/roles/`, `GET/PATCH/DELETE /api/v1/servers/{id}/roles/{role_id}/` (право `manage_roles`); защита предустановленных ролей (`Default`, `Owner` нельзя удалить).
  2. `GET/PUT /api/v1/servers/{id}/roles/{role_id}/permissions/` — матрица «право → значение» (и `grant`/`negate`, если включено в S-31).
  3. `PUT /api/v1/servers/{id}/members/{user_id}/roles/` `{role_ids:[...]}` — назначение ролей (только роли с `priority` ниже, чем у назначающего, если включено в S-32).
  4. `GET /api/v1/servers/{id}/permissions/` — реестр кодов прав с описаниями (для клиента).
  5. ChannelGroup: `GET/PUT /api/v1/channels/{id}/groups/` и назначение группы каналу.
  6. Тесты: права на управление, запрет эскалации (назначить роль выше своей), реестр прав отдаётся.
- **Критерии готовности:**
  - [ ] `pytest tests/test_roles_api.py` зелёный.
  - [ ] `curl.exe .../api/v1/servers/1/permissions/` возвращает список кодов прав.
- **Оценка:** 1.5 д.
- **Зависимости:** S-15
- **Риски/примечания:** инвалидация кэша резолвера после каждого изменения ролей/override (version bump).

### [ ] S-30. Иерархия каналов: перемещение, сортировка, категории, права канала
- **Цель:** полноценное управление деревом каналов и override на каналах.
- **Шаги:**
  1. `POST /api/v1/channels/{id}/move/` `{parent_id, position}` — с проверкой цикла и каскадной пересортировкой; массовая перестановка `PATCH /api/v1/servers/{id}/channels/order/` `{items:[{id, parent, position}]}`.
  2. Override: `GET/PUT /api/v1/channels/{id}/overrides/` `{role_id|user_id, permission, value}` (право `manage_channels`/`manage_permissions`).
  3. Каскадное наследование прав при перемещении — проверять на тесте (перенос канала в другого родителя меняет итоговые права).
  4. Запрет/разрешение входа в канал (`join_channel` override) — проверка в S-16 `join` и в S-11 `room-tokens`.
  5. Тесты: move с циклом → 400, порядок сохраняется, override на дочернем перекрывает родительский.
- **Критерии готовности:**
  - [ ] `pytest tests/test_channel_tree.py` зелёный.
  - [ ] `curl.exe -X POST .../api/v1/channels/3/move/ -d '{"parent_id":2,"position":0}'` → 200 и дерево изменилось.
- **Оценка:** 1 д.
- **Зависимости:** S-13, S-15
- **Риски/примечания:** при большом дереве — только явные `parent`/`position`, без рекурсивных запросов на каждый канал (select_related/prefetch).

### [ ] S-31. Полная матрица прав TeamSpeak: реестр, наследование, negate/grant
- **Цель:** довести права до семантики, сопоставимой с TeamSpeak 3.
- **Шаги:**
  1. Расширить реестр прав до рабочего набора: `join_channel`, `speak`, `use_ptt`, `send_messages`, `move_members`, `kick`, `ban`, `mute_members`, `manage_channels`, `manage_roles`, `manage_permissions`, `manage_invites`, `manage_files`, `view_audit`, `client_priority` (talk power), `channel_priority` (для групп каналов).
  2. Модель значений: `Permission.value` как `-1/0/+1` (negate/neutral/grant) или пара `grant`/`negate` — привести `RolePermission` и `PermissionOverride` к единой семантике.
  3. Алгоритм (зафиксировать в `docs/permissions.md`): (a) значения по умолчанию; (b) значения ролей сервера, роли с большим `priority` перекрывают; (c) серверные override; (d) цепочка каналов от корня к целевому: override канала перекрывает родителя; (e) user-override перекрывает role-override в рамках одного уровня; (f) negate/grant: negate сильнее grant на одном уровне, если нет явного порядка — зафиксировать и покрыть тестами; (g) owner проходит всегда.
  4. Функция `explain_permission(user, guild, permission, channel)` — возвращает цепочку источников (для отладки админом и эндпоинта `GET /api/v1/servers/{id}/members/{user_id}/permissions/?channel=...`).
  5. Кэш с версией (`cache_version` инкрементируется при изменении ролей/override и хранится в БД `Guild.permissions_version`).
  6. Табличные тесты: 20+ кейсов, включая negate сильнее grant, приоритет роли, наследование на 3 уровнях, owner.
- **Критерии готовности:**
  - [ ] `pytest tests/test_permissions_matrix.py` — ≥ 20 кейсов, все зелёные.
  - [ ] `docs/permissions.md` описывает порядок разрешения и совпадает с тестами.
  - [ ] `explain_permission` возвращает корректную цепочку в тесте.
- **Оценка:** 2 д.
- **Зависимости:** S-15, S-29
- **Риски/примечания:** расхождение с TeamSpeak в деталях (например, точный порядок negate/grant) — приемлемо, если зафиксировано в документации и согласовано с Агентом 2.

### [ ] S-32. Приоритеты участников: talk power, command channel, иерархия
- **Цель:** поведение, отличающее TeamSpeak: приоритет в эфире и «командный канал».
- **Шаги:**
  1. Расчёт `client_priority` = max `priority` роли + `client_priority`-право (talk power); отдавать в `participant_joined`/`participants[]`.
  2. Приоритет в канале: `Channel.client_priority`; сортировка участников в канале по убыванию приоритета (для отображения клиентом и для «перебивания»).
  3. `is_command` (флаг канала): участники command channel слышны во всех каналах guild (маршрутизация relay: command-трек раздаётся всем), и слышат всё; проверка выдачи флага правом.
  4. Ограничение `max_users` при `join`: при заполненности — `error` `{code:"channel_full"}` (обходится правом `join_channel` с приоритетом/админом, если задано).
  5. Тесты: сортировка по приоритету; вход в переполненный канал → channel_full; command channel relay (loopback-тест на 2 канала).
- **Критерии готовности:**
  - [ ] `pytest tests/test_priorities.py` зелёный.
  - [ ] В `joined` и `participant_joined` присутствуют `client_priority` и `channel_id`.
- **Оценка:** 1.5 д.
- **Зависимости:** S-31, S-17
- **Риски/примечания:** command channel усложняет relay — реализовать через «дополнительную подписку» в `Room`, не ломая S-20.

### [ ] S-33. Баны: срок, причины, IP/UserID, обход, журнал
- **Цель:** полноценное управление банами.
- **Шаги:**
  1. Поля `Ban`: `user`, `uid` (accounts.User.id), `ip`, `hwid` (задел), `reason`, `created_by`, `expires_at`, `is_active`; `ban_type` (`user`/`ip`).
  2. `POST /api/v1/servers/{id}/bans/` с `{user_id|ip, duration_minutes?, reason}`; `GET` с фильтром `active`; `DELETE /api/v1/bans/{id}/` (разбан, право `ban`).
  3. Проверка бана: при `room-tokens` (по user_id и IP из `X-Forwarded-For`/REMOTE_ADDR), при `join` в WS, при попытке вступить по инвайту.
  4. Автоистечение: фильтр `expires_at is null or expires_at > now()` в проверке (без фоновой задачи); периодическая чистка — management-команда `purge_expired_bans`.
  5. Аудит: каждая операция бана/разбана → `AuditLog` (S-37, если ещё не готова — заготовка вызова).
  6. Тесты: бан на 1 минуту, попытка входа до/после истечения (freezegun/`time-machine`), бан по IP, разбан.
- **Критерии готовности:**
  - [ ] `pytest tests/test_bans.py` зелёный.
  - [ ] `curl.exe -X POST .../api/v1/servers/1/bans/ -d '{"user_id":3,"duration_minutes":60,"reason":"spam"}'` → 201.
- **Оценка:** 1 д.
- **Зависимости:** S-24, S-31
- **Риски/примечания:** IP за прокси — доверять `X-Forwarded-For` только от nginx (настройка `USE_X_FORWARDED_HOST`/`SECURE_PROXY_SSL_HEADER`), иначе бан по IP можно обойти подделкой заголовка.

### [ ] S-34. Муты: серверные/канальные, временные, обход правами, deaf
- **Цель:** полная модель мутов.
- **Шаги:**
  1. `Mute`: `guild`, `user`, `channel null`, `until null`, `reason`, `created_by`; проверка `is_muted(user, guild, channel)`.
  2. Эндпоинты: `POST /api/v1/mutes/`, `DELETE /api/v1/mutes/{id}/`, `GET /api/v1/servers/{id}/mutes/`.
  3. Применение: в `join`/`state_update`/`publish` — серверный mute запрещает публикацию аудио; при снятии — разблокировка; клиент получает `state_update` с `server_muted=true`.
  4. `deaf` (глухота) — клиентское состояние, но сервер может отключать доставку аудио участнику с `deaf=True` (экономия трафика) — флаг в `state_update`.
  5. Обход: право `mute_members` не отменяет мут; админ может снять мут.
  6. Тесты: мут на канал не действует в другом канале; временный мут истекает; серверный мут переживает переподключение (проверка в `joined`).
- **Критерии готовности:**
  - [ ] `pytest tests/test_mutes.py` зелёный.
  - [ ] После переподключения замученный участник получает `server_muted: true` в `joined`.
- **Оценка:** 1 д.
- **Зависимости:** S-24, S-31
- **Риски/примечания:** состояние мутов должно проверяться и в SFU-пути (S-21), и в API — единая функция.

### [ ] S-35. Django Admin: кастомизация для администрирования
- **Цель:** удобная админка для владельца сервера/администратора.
- **Шаги:**
  1. `list_display`, `search_fields`, `list_filter` для User, Guild, Channel, Membership, Role, Permission, Override, Ban, Mute, Invite, AuditLog, ChatMessage, Attachment.
  2. Inlines: Channel внутри Guild, RolePermissions внутри Role, Overrides внутри Channel.
  3. `actions`: «забанить», «разбанить», «кикнуть активные сессии», «выдать роль», «очистить историю чата».
  4. Кастомная форма пользователя с полями профиля; защита: суперпользователь Django Admin может всё, но пользовательские действия пишутся в аудит.
  5. Тесты: страницы админки открываются под superuser (smoke), действия работают.
- **Критерии готовности:**
  - [ ] `pytest tests/test_admin.py` зелёный (smoke-обход changelist'ов).
  - [ ] В админке доступны действия бана/кика/роли; они создают `AuditLog`.
- **Оценка:** 1 д.
- **Зависимости:** S-12, S-14, S-24, S-33
- **Риски/примечания:** не дублировать бизнес-логику в админке — вызывать те же сервисы, что и REST.

### [ ] S-36. Файлы: модель, загрузка/скачивание, квоты, права
- **Цель:** обмен файлами в текстовых каналах (как в TeamSpeak).
- **Шаги:**
  1. Модель `files.Attachment`: `channel FK`, `uploader FK`, `file` (FileField), `original_name`, `size`, `mime`, `created_at`, `message FK null`.
  2. `POST /api/v1/channels/{id}/files/` (multipart, право `manage_files`/участник), лимит `MAX_UPLOAD_MB` (env), проверка MIME по allowlist (изображения/pdf/текст/zip), генерация безопасного имени (`uuid4` + расширение).
  3. `GET /api/v1/files/{id}/` — скачивание (право `view`/участник канала), `DELETE` — загрузчик или админ.
  4. Хранение: `MEDIA_ROOT` в dev; в prod — том/объектное хранилище (зафиксировать в S-47); квота на guild (`max_storage_mb`).
  5. Связь с чатом: `POST /api/v1/channels/{id}/messages/` с `attachment_ids`.
  6. Тесты: загрузка, скачивание, превышение размера → 413/400, запрещённый MIME → 400, удаление.
- **Критерии готовности:**
  - [ ] `pytest tests/test_files.py` зелёный.
  - [ ] `curl.exe -F "file=@test.txt" .../api/v1/channels/1/files/` → 201 и файл доступен по ссылке.
- **Оценка:** 1.5 д.
- **Зависимости:** S-13, S-15, S-28
- **Риски/примечания:** nginx `client_max_body_size` должен соответствовать лимиту; не отдавать файлы без проверки прав (X-Accel-Redirect или Django-view).

### [ ] S-37. Аудит и логирование
- **Цель:** журнал действий администраторов и системных событий.
- **Шаги:**
  1. Модель `audit.AuditLog`: `guild FK null`, `actor FK null`, `action` (строка-код), `target_type`, `target_id`, `metadata` (JSON), `ip`, `created_at`; индексы `(guild, -created_at)`, `(action)`.
  2. Сервис `audit.log(actor, action, guild=None, **meta)`; вызовы из модерации, ролей, каналов, входов, банов, загрузок.
  3. `GET /api/v1/servers/{id}/audit/?action=&from=&to=&limit=` (право `view_audit`).
  4. Логирование приложения: `logging` с JSON-форматтером (`python-json-logger`), уровни `INFO/WARNING`; `X-Request-ID` middleware, чтобы связывать запросы и ошибки.
  5. Не логировать секреты/токены/пароли (фильтр полей).
  6. Тесты: действие → запись в `AuditLog`; запрос аудита без права → 403; фильтрация по action.
- **Критерии готовности:**
  - [ ] `pytest tests/test_audit.py` зелёный.
  - [ ] `curl.exe .../api/v1/servers/1/audit/` возвращает записи бана/роли.
- **Оценка:** 1 д.
- **Зависимости:** S-14, S-24, S-29
- **Риски/примечания:** аудит не должен ломать основную операцию при ошибке записи (try/except + лог).

### [ ] S-38. Серверные API-токены и query-доступ
- **Цель:** программный доступ к серверу (боты, внешние интеграции) по аналогии с ServerQuery.
- **Шаги:**
  1. Модель `accounts.ApiToken`: `user FK`, `guild FK null`, `name`, `prefix` (первые 8 символов), `hash` (sha256 от токена), `scopes` (JSON-список прав/эндпоинтов), `expires_at null`, `last_used_at`, `is_revoked`.
  2. Эндпоинты: `POST /api/v1/api-tokens/` (возвращает токен один раз), `GET` (только префиксы), `DELETE` (отзыв).
  3. Аутентификационный класс DRF `ApiTokenAuthentication`: `Authorization: Bearer <token>` или заголовок `X-API-Key`; проверка хэша, срока, scopes.
  4. Ограничение: API-токен действует только в рамках указанного guild и scopes.
  5. Тесты: создание/использование/отзыв, истёкший токен → 401, scope-ограничение → 403.
- **Критерии готовности:**
  - [ ] `pytest tests/test_api_tokens.py` зелёный.
  - [ ] Токен виден в списке только префиксом; полный — только в ответе на создание.
- **Оценка:** 1 д.
- **Зависимости:** S-10, S-15
- **Риски/примечания:** хранить только хэш; сравнение через `hmac.compare_digest`.

### [ ] S-39. Личные сообщения, контакты, уведомления, статусы
- **Цель:** социальные функции TeamSpeak (ЛС, друзья, статусы).
- **Шаги:**
  1. Модели: `chat.DirectMessage` (`from`, `to`, `text`, `created_at`, `read_at`), `accounts.Contact` (`user`, `friend`, `status: pending/accepted/blocked`), `accounts.User.status` (`online/away/dnd/offline`, `status_text`).
  2. REST: `GET/POST /api/v1/dm/{user_id}/`, `GET/POST/DELETE /api/v1/contacts/`; WS-доставка `dm` и `contact_update` (если адресат онлайн).
  3. Уведомления: при `participant_joined`, упоминании `@username` в чате, ЛС — событие `notification` (или `chat` с флагом) подписчикам.
  4. Статусы: вычисление online по presence-реестру; `PATCH /api/v1/auth/me/` для `status_text`.
  5. Тесты: ЛС доставляется, контакт-blocked не может писать, уведомление о входе приходит.
- **Критерии готовности:**
  - [ ] `pytest tests/test_social.py` зелёный.
  - [ ] `curl.exe .../api/v1/dm/2/` возвращает переписку.
- **Оценка:** 1.5 д.
- **Зависимости:** S-17, S-23, S-15
- **Риски/примечания:** приватность: ЛС доступны только отправителю и получателю; блокировка исключает доставку.

### [ ] S-40. Запись разговора (серверная запись микса)
- **Цель:** запись голосовой комнаты в файл (аналог TeamSpeak-рекордера).
- **Шаги:**
  1. `sfu/recorder.py`: `RoomRecorder` — подписывается на все аудиотреки комнаты, микширует через `av.AudioFifo`/`AudioResampler` в стерео/моно 48 кГц и пишет в Ogg/Opus или WAV (`av.open(output, "w")`).
  2. Управление: `POST /api/v1/channels/{id}/record/start/` (право `record`/админ) → `{recording_id}`, `POST .../stop/` → файл в `Recordings` (медиа-хранилище), `GET /api/v1/servers/{id}/recordings/`.
  3. Модель `sfu.Recording`: `channel`, `started_by`, `started_at`, `ended_at`, `file`, `size`, `status`.
  4. Ограничения: одна запись на канал; автостоп при опустении комнаты; лимит длительности/размера.
  5. Тест (loopback): запись 1 с двух источников → файл создан, размер > 0, длительность ≈ 1 с.
- **Критерии готовности:**
  - [ ] `pytest tests/test_recorder.py` зелёный.
  - [ ] `curl.exe -X POST .../api/v1/channels/1/record/start/` → 200; после `stop` файл скачивается.
- **Оценка:** 2 д.
- **Зависимости:** S-20, S-23
- **Риски/примечания:** микширование в Python CPU-затратно; при >10 участниках — только для admin-режима/отдельного процесса. Согласие участников на запись — уведомление событием `recording_started` в комнату.

### [ ] S-41. SFU: адаптивное качество, ограничение подписок, FEC
- **Цель:** управляемое потребление трафика и устойчивость к потерям.
- **Шаги:**
  1. Настройки отправки Opus на `RTCRtpSender`: `maxaveragebitrate` (по умолчанию 32–48 кбит/с, env `SFU_AUDIO_BITRATE_BPS`), `useinbandfec=1`, `ptime=20`, `stereo=0`; при недоступности параметров в версии aiortc — зафиксировать в `docs/sfu-limitations.md` и применить на уровне клиента (через контракт).
  2. Ограничение подписок: максимум N одновременных relay-треков на peer (`SFU_MAX_SUBSCRIPTIONS`), при превышении — приоритет по `client_priority`, остальным — `error`/уведомление.
  3. Адаптация при перегрузке: контроль очереди relay (drop старых кадров при > K), счётчики `sfu_relay_dropped_frames_total`.
  4. Наблюдаемость: `RTCRtpSender.getStats()`/`pc.getStats()` периодически (раз в 10 с) — `packetsLost`, `jitter`, `roundTripTime` в метрики/лог.
  5. Тест: при `SFU_MAX_SUBSCRIPTIONS=1` и 3 peer'ах третий получает уведомление, а не падает.
- **Критерии готовности:**
  - [ ] `pytest tests/test_sfu_limits.py` зелёный.
  - [ ] В `docs/sfu-limitations.md` перечислено, что из Opus-параметров реально применено сервером, а что — на клиенте.
- **Оценка:** 2 д.
- **Зависимости:** S-20, S-28
- **Риски/примечания:** aiortc не поддерживает simulcast/SVC — не обещать этого; при росте участников это главный аргумент за микшер (S-42) или внешний медиасервер.

### [ ] S-42. SFU: микшер при > 10 участниках (единый микс-трек)
- **Цель:** убрать квадратичный рост O(N²) трафика в больших комнатах.
- **Шаги:**
  1. `sfu/mixer.py`: `RoomMixer` — читает треки всех говорящих (не замьюченных), микширует в один `MediaStreamTrack` (наложение PCM с клиппингом; `av.AudioResampler`/`numpy`), отдаваемый подписчику одним sender'ом.
  2. Порог: при `len(peers) > MIXER_THRESHOLD` (env, по умолчанию 10) новые peer'ы подключаются к миксу; переключение — без разрыва существующих relay.
  3. Исключение собственного голоса: для каждого подписчика — свой микс без его трека (или общий микс с self-mute на клиенте; выбрать и зафиксировать).
  4. Учёт `mute`/`deaf`/`speak` при микшировании (mute → не входит в микс).
  5. Тест: 12 loopback-клиентов — у каждого 1 входящий трек; CPU-профиль замерить и записать.
- **Критерии готовности:**
  - [ ] `pytest tests/test_mixer.py` — 12 участников, у каждого 1 входящий трек, микширование работает (≥ 20 кадров).
  - [ ] В `docs/sfu-limitations.md` записаны измеренные CPU/трафик до/после.
- **Оценка:** 2 д.
- **Зависимости:** S-20, S-40
- **Риски/примечания:** звук микса хуже, чем отдельные потоки; включать порогом, а не всегда. Требует аккуратной работы с таймстемпами кадров (все треки 48 кГц, 20 мс).

### [ ] S-43. Устойчивость сессий: переподключение, resync, graceful shutdown
- **Цель:** корректное поведение при обрывах сети, рестарте процесса и повторном входе.
- **Шаги:**
  1. `ClientSession` (БД/Redis): `id`, `user`, `channel`, `session_id`, `state` (`muted`, `deaf`, `ptt`), `connected_at`, `last_seen`; восстановление состояния при переподключении в течение `RECONNECT_WINDOW_SECONDS` (30 с).
  2. Клиентский сценарий: при обрыве WS — новый `room-token` (S-11) и `join` с `resume: session_id` → сервер возвращает `joined` с сохранённым состоянием; старые relay-подписки пересоздаются.
  3. Graceful shutdown: обработчик SIGTERM → закрыть все `RTCPeerConnection`, разослать `error {code:"server_restart"}`, закрыть комнаты; `daphne` получает время на слив.
  4. Идемпотентность: повторный `join` в тот же канал тем же пользователем закрывает старую сессию (или отклоняется — зафиксировать в контракте).
  5. Тесты: обрыв WS → повторный join в течение окна → состояние сохранено; shutdown → все peer'ы закрыты, комнат 0.
- **Критерии готовности:**
  - [ ] `pytest tests/test_reconnect.py` зелёный.
  - [ ] После SIGTERM в логе нет «Task was destroyed»/незакрытых соединений.
- **Оценка:** 1.5 д.
- **Зависимости:** S-16, S-17, S-22, S-32
- **Риски/примечания:** переподключение — частая причина «призраков» в presence; тест на отсутствие утечек обязателен.

### [ ] S-44. TLS/HTTPS, WSS, ICE/TURN-конфигурация для клиентов
- **Цель:** безопасное подключение и работа медиа за NAT.
- **Шаги:**
  1. Dev: самоподписанный сертификат (`mkcert` или `openssl`) для локального HTTPS/WSS; инструкция в `docs/deploy.md`.
  2. Prod: nginx терминирует TLS (Let's Encrypt), проксирует HTTP → Daphne, `/ws/` → WebSocket upgrade (`proxy_http_version 1.1`, `Upgrade`, `Connection`), `X-Forwarded-For/Proto`.
  3. `SECURE_SSL_REDIRECT`, `SECURE_PROXY_SSL_HEADER=('HTTP_X_FORWARDED_PROTO','https')`, `SESSION_COOKIE_SECURE`, `CSRF_COOKIE_SECURE` в prod.
  4. ICE: `TURN_URL`, `TURN_USER`, `TURN_PASS` из env; `GET /api/v1/ice/` (auth) и поле `ice_servers` в `room-tokens`/`joined`; формат `[{urls:["stun:..."],"username":...,"credential":...}]`; для coturn — статический пользователь или time-limited credentials (REST API) — выбрать и задокументировать.
  5. Тест: поднятый nginx + daphne, `curl -k https://localhost/healthz/` → ok; wss-подключение через `wss://` (скрипт `scripts/ws_smoke.py --wss`).
- **Критерии готовности:**
  - [ ] `docs/sfu-limitations.md`/`docs/deploy.md` содержат рабочий конфиг nginx и параметры coturn.
  - [ ] Клиент получает `ice_servers` с TURN; wss-рукопожатие проходит (лог `101 Switching Protocols`).
- **Оценка:** 1.5 д.
- **Зависимости:** S-06, S-28
- **Риски/примечания:** без TURN интернет-клиенты за симметричным NAT не соединятся; STUN-only недостаточно. TURN должен быть на публичном IP/порту с диапазоном relay-портов.

### [ ] S-45. OpenAPI-документация и контрактные тесты
- **Цель:** зафиксировать контракт для Агента 2 и не допустить его случайной поломки.
- **Шаги:**
  1. `drf-spectacular`: `SPECTACULAR_SETTINGS` (title, version, `SERVE_URLCONF`), эндпоинты `/api/schema/`, `/api/docs/` (Swagger UI).
  2. Аннотации `@extend_schema` для нестандартных ответов; примеры тел запросов/ответов.
  3. `docs/api-contract.md`: таблица REST (раздел 2.1) + схема WS-сообщений (JSON Schema/примеры) + коды ошибок; версия контракта (`v1`), changelog.
  4. Контрактные тесты: `tests/test_contract.py` — проверка ключевых полей ответов REST и WS-сообщений по эталонным JSON (схема), чтобы изменения ломались на CI.
  5. Публикация артефакта `openapi.json` в CI.
- **Критерии готовности:**
  - [ ] `curl.exe http://127.0.0.1:8000/api/schema/` возвращает OpenAPI 3.1; `/api/docs/` открывается.
  - [ ] `pytest tests/test_contract.py` зелёный; `docs/api-contract.md` актуален.
- **Оценка:** 1 д.
- **Зависимости:** S-12, S-16, S-23, S-29
- **Риски/примечания:** контракт — совместное владение с Агентом 2; изменения только через PR с уведомлением.

### [ ] S-46. Тесты: покрытие API, прав, сигналинга; фабрики и фикстуры
- **Цель:** системная тестовая база, а не разрозненные тесты.
- **Шаги:**
  1. `tests/conftest.py`: фикстуры `api_client`, `user`, `admin`, `guild`, `voice_channel`, `text_channel`, `auth_client` (JWT), `websocket_communicator`.
  2. `tests/factories.py` (factory_boy): User, Guild, Channel, Role, Membership, Invite, Ban.
  3. Покрыть: все REST-эндпоинты (happy path + 401/403/404/400), матрицу прав (S-31), WS-сценарии (S-16/S-17/S-22/S-23/S-24), SFU (S-26).
  4. `coverage run -m pytest && coverage report` → цель ≥ 75% по `apps/` (без миграций), зафиксировать в `pyproject.toml` (`fail_under`).
  5. Отдельный маркер `@pytest.mark.slow` для loopback-медиа-тестов и SFU-тестов (запуск в CI отдельным шагом, чтобы не флакали с API-тестами).
- **Критерии готовности:**
  - [ ] `pytest` (unit+api) и `pytest -m "not slow"` зелёные; `coverage report` ≥ 75%.
  - [ ] `pytest -m slow` зелёный на локальной машине.
- **Оценка:** 2 д.
- **Зависимости:** S-15, S-22, S-24, S-29
- **Риски/примечания:** медиа-тесты на Windows-раннере GitHub Actions могут быть нестабильны — предусмотреть `continue-on-error`/отдельный джоб с ретраем, но фиксировать результат.

### [ ] S-47. Docker Compose и инструкция запуска
- **Цель:** воспроизводимый запуск всего стека одной командой.
- **Шаги:**
  1. `server/docker/Dockerfile`: `python:3.12-slim`, установка `build-essential`/`libopus0`/`libssl` при необходимости, `pip install -r requirements/prod.txt`, пользователь non-root, `entrypoint.sh` (`migrate`, `collectstatic`, `daphne -b 0.0.0.0 -p 8000 config.asgi:application`).
  2. `deploy/docker-compose.yml`: сервисы `django` (daphne, 8000), `postgres:16`, `redis:7`, `coturn` (network_mode host или проброс 3478/udp+tcp, 49160-49200/udp), `nginx` (80/443, volume сертификатов), тома для `pgdata`, `media`, `static`. Переменные через `.env`.
  3. Healthchecks (`pg_isready`, `redis-cli ping`, `/healthz/`), `depends_on` с `condition: service_healthy`.
  4. `deploy/coturn/turnserver.conf` (realm, static-auth-secret, min/max-port, no-multicast-peers), `deploy/nginx/nginx.conf` (TLS, WS upgrade, client_max_body_size = MAX_UPLOAD_MB).
  5. `docs/deploy.md`: запуск для Windows (Docker Desktop): `docker compose -f deploy/docker-compose.yml --env-file server/.env up -d --build`, проверка `curl.exe http://localhost/healthz/`, создание суперпользователя, остановка, логи.
  6. Проверка: `docker compose config` валиден; стенд поднимается; в контейнере работает `aiortc` (loopback-скрипт).
- **Критерии готовности:**
  - [ ] `docker compose -f deploy/docker-compose.yml up -d --build` → все сервисы `healthy`/`running`.
  - [ ] `curl.exe http://localhost/healthz/` → `{"status":"ok"}`; `docker compose exec django python scripts/check_aiortc.py` → OK.
  - [ ] `docs/deploy.md` содержит полную инструкцию от нуля до запуска.
- **Оценка:** 2 д.
- **Зависимости:** S-06, S-28, S-44
- **Риски/примечания:** `aiortc` в slim-образе может требовать системных библиотек (`libopus0`, `libvpx`, `ffmpeg`-кодеки) — проверить на образе, при необходимости `python:3.12-bookworm` вместо slim. На Windows Docker Desktop TURN-порты UDP могут конфликтовать — зафиксировать в инструкции.

### [ ] S-48. CI на GitHub Actions
- **Цель:** автоматическая проверка каждого PR/пуша.
- **Шаги:**
  1. `.github/workflows/ci.yml`: триггеры `push`/`pull_request`; matrix `python-version: [3.12]` (позже 3.14 — опционально).
  2. Шаги: `actions/checkout`, `setup-python`, кэш pip, `pip install -r requirements/dev.txt`, `ruff check .`, `pytest -q -m "not slow"`, отдельный шаг `pytest -q -m slow` (loopback SFU; допускается ретрай 1), `python manage.py check`.
  3. Линт миграций: `python manage.py makemigrations --check --dry-run`.
  4. Артефакт: `openapi.json` (S-45), отчёт coverage.
  5. Бейдж статуса в `docs/`/README; branch protection (по возможности).
- **Критерии готовности:**
  - [ ] PR с намеренной ошибкой в коде краснеет; чистый PR — зелёный.
  - [ ] Workflow выполняется < 10 минут.
- **Оценка:** 1 д.
- **Зависимости:** S-07, S-46
- **Риски/примечания:** медиа-тесты на `windows-latest` раннере GitHub могут не иметь нужных библиотек — использовать `ubuntu-latest` для CI и не привязываться к Windows-образу.

### [ ] S-49. Метрики и нагрузочное тестирование SFU/сигналинга
- **Цель:** понимать реальные пределы сервера и иметь наблюдаемость.
- **Шаги:**
  1. `django-prometheus`/`prometheus-client`: `/metrics` (защищён токеном или только внутренняя сеть), метрики: число активных комнат/peer'ов, кадров/с, dropped frames, длительность handshake, ошибки WS по кодам, время резолвера прав.
  2. `server/scripts/load_test_sfu.py`: N (2, 4, 8, 12, 20) loopback-клиентов aiortc в одну комнату на T секунд; собрать: медиана/задержка, CPU, память, потери.
  3. `server/scripts/load_test_ws.py`: M (100/500) WS-клиентов, подключённых и шлющих state_update/chat; замер RPS и задержки.
  4. Отчёт `docs/load-test-results.md`: таблицы, выводы, рекомендованные лимиты (`max_users` на комнату, порог микшера S-42).
  5. Убедиться, что при 20 клиентах сервер не деградирует катастрофически; зафиксировать предел MVP.
- **Критерии готовности:**
  - [ ] `curl.exe http://127.0.0.1:8000/metrics` возвращает метрики Prometheus-формата.
  - [ ] `docs/load-test-results.md` содержит замеры для 2/4/8/12/20 участников и вывод о пределе.
- **Оценка:** 1.5 д.
- **Зависимости:** S-26, S-20
- **Риски/примечания:** нагрузочный клиент на той же машине, что и сервер, искажает CPU-замеры — учитывать или выносить на вторую машину/контейнер с ограничением CPU.

**Итог Фазы 2: 21 задача, 30.5 дней.** Выход фазы: функциональная полнота TeamSpeak-уровня, Docker-развёртывание, CI, документация контракта.

## 6. Фаза 3 — эксплуатация и масштабирование (S-50 … S-57)

> Цель фазы: сервер готов к постоянной эксплуатации, обновлениям, резервному копированию и росту нагрузки.

### [ ] S-50. Redis Pub/Sub как шина событий между процессами
- **Цель:** снять ограничение MVP «один процесс — одно состояние».
- **Шаги:**
  1. Ввести `EventBus` (интерфейс): `publish(channel, event)`, `subscribe(channel) → async iterator`; реализации `InMemoryEventBus` и `RedisEventBus` (`redis.asyncio` Pub/Sub).
  2. Перевести на шину: presence-события (`participant_joined/left/state_update`), модерацию (`session_revoke` — кик/бан из любого процесса), доставку чата/DM.
  3. Redis-структуры: хэш `presence:{guild}:{channel}` (session → состояние, TTL), счётчики; ключи с префиксом `ts:`.
  4. Токен/сессия: `RoomToken` и `ClientSession` уже в БД — убедиться, что валидатор не держит состояние в памяти процесса.
  5. Тесты (с реальным Redis через `fakeredis` или контейнер): событие, опубликованное в одном «экземпляре», приходит другому; presence синхронизирован.
- **Критерии готовности:**
  - [ ] `pytest tests/test_event_bus.py` зелёный с `RedisEventBus` (в CI — сервис-контейнер `redis:7`).
  - [ ] Кик из «процесса A» закрывает WS в «процессе B» (интеграционный тест).
- **Оценка:** 1.5 д.
- **Зависимости:** S-17, S-22, S-47
- **Риски/примечания:** порядок и дубликаты событий; подписка должна переживать реконнект Redis (`retry` с backoff). Не хранить в Redis секреты в открытом виде.

### [ ] S-51. Несколько SFU-процессов: маршрутизация комнат и sticky-сессии
- **Цель:** горизонтально масштабировать медиаплоскость.
- **Шаги:**
  1. Архитектура: `daphne` (Web/WS) + отдельные SFU-процессы (или несколько `daphne` с ролями) — выбрать схему и описать в `docs/scaling.md`: вариант A — один WS-воркер на комнату (room affinity), вариант B — отдельный SFU-сервис с RPC/очередью.
  2. Маршрутизация: `channel_id → node_id` в Redis (`ts:room_node:{channel_id}`), при `join` — если комната занята другим узлом, проксировать/перенаправить (сообщение `redirect` `{node, ws_url}` в контракте) или закрепить пользователя за узлом на уровне nginx `ip_hash`/sticky cookie (обсудить с Агентом 2).
  3. Регистрация узлов: heartbeat узла в Redis (TTL 15 с), при падении — очистка его комнат, клиенты получают `error {code:"node_lost"}` и переподключаются.
  4. Нагрузочный баланс: выбор узла с минимальным числом peer'ов (`SFU_NODE_CAPACITY`).
  5. Тест: два процесса `daphne` + общий Redis → два клиента в одной комнате попадают на один узел (или корректно перенаправляются); падение узла → клиенты переподключаются на другой.
- **Критерии готовности:**
  - [ ] `docs/scaling.md` описывает выбранную схему и ограничения (`aiortc`-комнаты не могут быть разделены между процессами).
  - [ ] Интеграционный тест на 2 узла зелёный.
- **Оценка:** 2 д.
- **Зависимости:** S-50, S-18
- **Риски/примечания:** самый сложный пункт масштабирования: WebRTC-сессия жёстко привязана к процессу. Если реализация затягивается — зафиксировать «1 нода = 1 процесс SFU» и масштабировать вертикально/несколькими независимыми комнатами на разных портах.

### [ ] S-52. Масштабирование Django/Daphne за nginx
- **Цель:** выдержать много HTTP/WS-клиентов без деградации.
- **Шаги:**
  1. nginx: `upstream` на несколько `daphne` (HTTP + WS), `worker_connections`/`keepalive`, таймауты WS (`proxy_read_timeout 3600s`), `limit_conn`/`limit_req` для борьбы с флудом.
  2. ASGI-воркеры: `daphne -b 127.0.0.1 -p 8001..800N config.asgi:application` через `supervisor`/systemd или несколько сервисов в compose; для чистого HTTP можно `gunicorn -k uvicorn.workers.UvicornWorker` (если решим разделить) — зафиксировать в `docs/scaling.md`.
  3. Статика/медиа: `collectstatic` → nginx, `X-Accel-Redirect` для файлов (S-36).
  4. Настройка Postgres: `CONN_MAX_AGE`, пул соединений (pgbouncer — опционально), индексы под частые запросы (presence-запросы к Membership/Channel).
  5. Тест: 3 воркера за nginx, `scripts/load_test_ws.py` (S-49) на 500 соединений — без 5xx, задержки в пределах SLA.
- **Критерии готовности:**
  - [ ] Нагрузочный тест `docs/load-test-results.md` дополнен сценарием «за nginx, N воркеров»: 0 ошибок 5xx.
  - [ ] В `docs/scaling.md` описан профиль запуска и лимиты.
- **Оценка:** 1.5 д.
- **Зависимости:** S-47, S-50
- **Риски/примечания:** без room affinity несколько WS-воркеров сломают presence/сигналинг — масштабирование WS-воркеров возможно только после S-50/S-51 (или через sticky по комнате).

### [ ] S-53. Резервное копирование и восстановление
- **Цель:** не потерять данные при сбое/обновлении.
- **Шаги:**
  1. Скрипт `deploy/backup.sh` (или Python-команда `backup`): `pg_dump -Fc` (или копия SQLite для dev), tar медиа/записей, снапшот `.env` без секретов, загрузка в хранилище (локально/`rclone`/S3-совместимое — по env).
  2. Ротация: хранить N последних (7 дневных + 4 недельных), проверка целостности (`pg_restore --list`).
  3. Восстановление: `deploy/restore.sh` + инструкция в `docs/deploy.md` (остановить сервисы, восстановить БД, вернуть media, поднять).
  4. Регламент: cron/планировщик Windows Task Scheduler или systemd timer; RPO ≤ 24 ч, RTO ≤ 1 ч — зафиксировать.
  5. Учебное восстановление на чистом окружении: пройти по шагам и записать результат в `docs/deploy.md`.
- **Критерии готовности:**
  - [ ] `bash deploy/backup.sh` (или `manage.py backup`) создаёт архив; `restore` поднимает работоспособный стенд.
  - [ ] В `docs/deploy.md` есть раздел «Резервное копирование и восстановление» с проверенным прогоном.
- **Оценка:** 1.5 д.
- **Зависимости:** S-47, S-09
- **Риски/примечания:** бэкап без проверки восстановления бесполезен — обязателен учебный restore.

### [ ] S-54. Мониторинг, алерты и логи
- **Цель:** видеть состояние сервера и узнавать о проблемах раньше пользователей.
- **Шаги:**
  1. Стек (по выбору, минимально): Prometheus + Grafana + `node_exporter` в compose-профиле `monitoring`; дашборд: комнаты, peer'ы, кадры/с, ошибки WS, задержка handshake, CPU/память/RPS, количество 5xx.
  2. Алерты (Alertmanager или простой healthcheck-скрипт): `/healthz` не отвечает, доля 5xx > 1%, активных комнат 0 при наличии пользователей, Redis/Postgres недоступны, диск/медиа > 85%.
  3. Логи: централизованный сбор (json-логи в файл + `docker logs`), уровни, correlation-id (S-37); при необходимости — Loki (опционально).
  4. Healthcheck-эндпоинты: `/healthz` (liveness), `/readyz` (БД+Redis+channel layer).
  5. Тест: `/readyz` возвращает 503 при недоступной БД (тест с mock).
- **Критерии готовности:**
  - [ ] `/readyz` реализован и покрыт тестом.
  - [ ] В `docs/deploy.md` описано, как поднять мониторинг и куда смотреть при инциденте; дашборд открывается.
- **Оценка:** 1.5 д.
- **Зависимости:** S-47, S-49
- **Риски/примечания:** не тащить тяжёлый мониторинг в MVP-конфиг — только отдельный профиль compose.

### [ ] S-55. Обновления без простоя и миграции
- **Цель:** безопасно выкатывать новые версии.
- **Шаги:**
  1. Регламент миграций: обратно совместимые шаги (expand → migrate → contract), запрет разрушительных миграций в одном релизе, `--check` в CI (S-48).
  2. Blue-green/rolling для веб-слоя: два набора `daphne` за nginx, переключение upstream; для SFU — drain-режим: новый `join` не принимается, существующие комнаты доигрывают (`SFU_DRAIN`), затем остановка.
  3. Feature toggles через env для рискованных фич (микшер, запись).
  4. Скрипт деплоя `deploy/deploy.sh`: pull → build → migrate → reload nginx/daphne → проверка `/readyz`; rollback-процедура.
  5. Тест: обновление с миграцией на живой стенд с 1 активной комнатой — сессия переживает рестарт веб-слоя (клиент переподключается) или корректно завершается с `server_restart`.
- **Критерии готовности:**
  - [ ] `docs/deploy.md` содержит пошаговый runbook обновления и отката.
  - [ ] Проведён учебный деплой на тестовом стенде, замечания устранены.
- **Оценка:** 1.5 д.
- **Зависимости:** S-47, S-51, S-53
- **Риски/примечания:** для MVP допустимо окно обслуживания; blue-green для SFU не даёт сохранения активных WebRTC-сессий — честно описать в runbook.

### [ ] S-56. Эксплуатационная безопасность и hardening
- **Цель:** закрыть классы атак и правила эксплуатации.
- **Шаги:**
  1. Секреты: все через env/секрет-хранилище, ротация `SECRET_KEY` (процедура, чтобы не разлогинить всех — или принять разлогин), ротация TURN-секрета, JWT-ключей.
  2. Ограничения: `ALLOWED_HOSTS`, CORS whitelist (S-28), `CSRF_TRUSTED_ORIGINS`, `SECURE_*` (S-44), заголовки безопасности nginx (`Strict-Transport-Security`, `X-Content-Type-Options`, `Referrer-Policy`).
  3. Сканирование зависимостей: `pip-audit` в CI (не блокирующий, но с отчётом), Dependabot/обновления `requirements/lock-*.txt`.
  4. Валидация загрузок (S-36): антивирус/размер/тип; запрет исполнения из `media`.
  5. Аудит доступа к админке/аудиту; журнал входов (`AuditLog` + логи); ограничение частоты (S-28) на все чувствительные эндпоинты.
  6. Чек-лист безопасности `docs/security.md`: что проверено, что осталось (например, 2FA — вне объёма).
- **Критерии готовности:**
  - [ ] `pip-audit` не находит критичных уязвимостей в lock-файлах (или каждая описана с планом).
  - [ ] `docs/security.md` заполнен; `manage.py check --deploy` чистый в prod-настройках.
- **Оценка:** 1.5 д.
- **Зависимости:** S-44, S-48, S-54
- **Риски/примечания:** не включать HSTS до проверки TLS на реальном домене; не хранить секреты в compose-файле.

### [ ] S-57. Нагрузочный тест масштаба и финальная приёмка
- **Цель:** подтвердить готовность сервера к релизу и зафиксировать пределы.
- **Шаги:**
  1. Собрать итоговый стенд (compose + nginx + coturn + 2 SFU-узла, если S-51 реализована) и прогнать сценарии: 20/50 пользователей, 10 комнат по 5, 1 комната на 20, 500 WS-соединений, 30 минут стабильности.
  2. Метрики: задержка медиа (loopback/браузер), потери, CPU/RAM, 5xx, реконнекты; оформить `docs/load-test-results.md` (итоговая версия).
  3. Проверить чек-лист приёмки: все критерии Фаз 0–2, бэкап/восстановление, обновление, документация, контракт с Агентом 2 актуален.
  4. Совместный прогон с Агентом 2: веб-клиент + Android/ПК (что готово) в интернете через coturn.
  5. Тег `v1.0.0`, `CHANGELOG.md`, итоговый отчёт `docs/acceptance-report.md` (что сделано, ограничения, что дальше).
- **Критерии готовности:**
  - [ ] `docs/acceptance-report.md` подписан чек-листом (все пункты да/нет с комментарием).
  - [ ] 30-минутный прогон без падений и утечек памяти; тег `v1.0.0` поставлен.
- **Оценка:** 2 д.
- **Зависимости:** S-49, S-51, S-52, S-54
- **Риски/примечания:** если S-51 не завершена — приёмка проводится на одномузловой конфигурации с явным ограничением в отчёте.

**Итог Фазы 3: 8 задач, 13 дней.** Выход фазы: эксплуатационно готовый сервер с подтверждёнными пределами и процедурами.

## 7. Сводная таблица задач

| ID | Название | Дни | Зависимости |
|---|---|---|---|
| S-01 | Ревизия окружения и фиксация версий | 0.5 | — |
| S-02 | Каркас репозитория и venv Python 3.12 | 0.5 | S-01 |
| S-03 | Зависимости проекта и воспроизводимая установка | 0.5 | S-02 |
| S-04 | Smoke-проверка aiortc и Opus на Windows | 1 | S-03 |
| S-05 | Конфигурация Django по окружениям (12-factor) | 0.5 | S-03 |
| S-06 | Скелет Django + ASGI + Channels + Daphne | 1 | S-05 |
| S-07 | Инструменты качества: pytest, ruff, pre-commit, git | 0.5 | S-02 |
| S-08 | Доменные модели ядра: User, Guild, Channel, Membership | 1 | S-06 |
| S-09 | Миграции, сиды и bootstrap-команда | 0.5 | S-08 |
| S-10 | Аутентификация: регистрация/логин, JWT + сессии | 1.5 | S-08, S-09 |
| S-11 | Room-токены краткого срока действия | 1 | S-10 |
| S-12 | REST: серверы (Guild) — CRUD, членство | 1 | S-08, S-10 |
| S-13 | REST: каналы — дерево, порядок, типы | 1.5 | S-12 |
| S-14 | Модели прав: Role, ChannelGroup, Permission, Override | 1 | S-08, S-12 |
| S-15 | Резолвер прав (наследование, приоритеты, negate/grant) | 2 | S-14 |
| S-16 | WS-сигналинг: базовый SignalingConsumer | 1.5 | S-10, S-11, S-13 |
| S-17 | Presence-реестр и события участников | 1.5 | S-16, S-15 |
| S-18 | SFU: RoomManager, транспорт aiortc, жизненный цикл комнаты | 1.5 | S-04, S-07 |
| S-19 | SFU: приём аудиотрека (публикация) и настройки Opus | 1 | S-18 |
| S-20 | SFU: раздача треков остальным участникам (подписки) | 2 | S-19 |
| S-21 | SFU: mute/PTT, детект «говорит», таймауты и отключение неактивных | 1.5 | S-18, S-19 |
| S-22 | Связка сигналинга и SFU: offer/answer/ice, контракт ошибок | 2 | S-16, S-17, S-20, S-21 |
| S-23 | Текстовый чат: WS chat + REST-история | 1 | S-16, S-15 |
| S-24 | Модерация MVP: kick, ban, server/channel mute, move | 1.5 | S-15, S-17 |
| S-25 | Приглашения (Invite) | 0.5 | S-12, S-10 |
| S-26 | Pytest loopback-тест SFU | 2 | S-20, S-21 |
| S-27 | Браузерный smoke-тест MVP: 2 браузера, < 500 мс | 1.5 | S-22, S-23, S-24; веб-клиент Агента 2 |
| S-28 | Базовая безопасность MVP: CORS, rate limit, валидация, секреты | 1 | S-10, S-16 |
| S-29 | Управление ролями, группами каналов и назначениями | 1.5 | S-15 |
| S-30 | Иерархия каналов: перемещение, сортировка, override | 1 | S-13, S-15 |
| S-31 | Полная матрица прав TeamSpeak | 2 | S-15, S-29 |
| S-32 | Приоритеты участников: talk power, command channel | 1.5 | S-31, S-17 |
| S-33 | Баны: срок, причины, IP/UserID, обход, журнал | 1 | S-24, S-31 |
| S-34 | Муты: серверные/канальные, временные, обход, deaf | 1 | S-24, S-31 |
| S-35 | Django Admin: кастомизация | 1 | S-12, S-14, S-24, S-33 |
| S-36 | Файлы: модель, загрузка/скачивание, квоты, права | 1.5 | S-13, S-15, S-28 |
| S-37 | Аудит и логирование | 1 | S-14, S-24, S-29 |
| S-38 | Серверные API-токены и query-доступ | 1 | S-10, S-15 |
| S-39 | Личные сообщения, контакты, уведомления, статусы | 1.5 | S-17, S-23, S-15 |
| S-40 | Запись разговора (серверная запись микса) | 2 | S-20, S-23 |
| S-41 | SFU: адаптивное качество, лимиты подписок, FEC | 2 | S-20, S-28 |
| S-42 | SFU: микшер при > 10 участниках | 2 | S-20, S-40 |
| S-43 | Устойчивость сессий: переподключение, resync, graceful shutdown | 1.5 | S-16, S-17, S-22, S-32 |
| S-44 | TLS/HTTPS, WSS, ICE/TURN-конфигурация | 1.5 | S-06, S-28 |
| S-45 | OpenAPI-документация и контрактные тесты | 1 | S-12, S-16, S-23, S-29 |
| S-46 | Тесты: покрытие API, прав, сигналинга; фабрики | 2 | S-15, S-22, S-24, S-29 |
| S-47 | Docker Compose и инструкция запуска | 2 | S-06, S-28, S-44 |
| S-48 | CI на GitHub Actions | 1 | S-07, S-46 |
| S-49 | Метрики и нагрузочное тестирование SFU/сигналинга | 1.5 | S-26, S-20 |
| S-50 | Redis Pub/Sub как шина событий между процессами | 1.5 | S-17, S-22, S-47 |
| S-51 | Несколько SFU-процессов: маршрутизация и sticky-сессии | 2 | S-50, S-18 |
| S-52 | Масштабирование Django/Daphne за nginx | 1.5 | S-47, S-50 |
| S-53 | Резервное копирование и восстановление | 1.5 | S-47, S-09 |
| S-54 | Мониторинг, алерты и логи | 1.5 | S-47, S-49 |
| S-55 | Обновления без простоя и миграции | 1.5 | S-47, S-51, S-53 |
| S-56 | Эксплуатационная безопасность и hardening | 1.5 | S-44, S-48, S-54 |
| S-57 | Нагрузочный тест масштаба и финальная приёмка | 2 | S-49, S-51, S-52, S-54 |

### Суммарная оценка по фазам

| Фаза | Задачи | Кол-во задач | Дни |
|---|---|---|---|
| Фаза 0 — Подготовка окружения | S-01 … S-07 | 7 | 4.5 |
| Фаза 1 — MVP-ядро | S-08 … S-28 | 21 | 28 |
| Фаза 2 — Полнота TeamSpeak-функционала | S-29 … S-49 | 21 | 30.5 |
| Фаза 3 — Эксплуатация и масштаб | S-50 … S-57 | 8 | 13 |
| **Итого** | **S-01 … S-57** | **57** | **76** |

> Оценка 76 человеко-дней — для одного разработчика без учёта ожидания клиентской части (Агент 2) и без буфера на исследования (рекомендуется +15–20% на риски). Критический путь до MVP-критерия: S-01 → S-02 → S-03 → S-04 → S-05 → S-06 → S-08 → S-10 → S-11 → S-13 → S-16 → S-17 → S-18 → S-19 → S-20 → S-22 → S-26 → S-27 (≈ 19–20 дней до демо двух браузеров; S-04 нужно пройти как можно раньше, т.к. это главный технический риск).

## 8. Ключевые риски и способы их снижения

| # | Риск | Вероятность / влияние | Меры снижения |
|---|---|---|---|
| R-1 | `aiortc`/`av`/Opus не запускаются на Windows (нет колёс под 3.12/3.14, нет VC++ Redistributable, конфликт с Python 3.14) | Средняя / Высокое | S-01 и S-04 в самом начале; основной интерпретатор — Python 3.12; lock-файлы; запасной вариант — WSL2/Docker-образ для SFU-части (архитектуру не меняет) |
| R-2 | aiortc не поддерживает simulcast/SVC и плохо масштабируется (O(N²) relay, CPU на Python) | Высокая / Среднее | Явные лимиты комнаты (`max_users`), порог микшера (S-42), метрики и нагрузочный тест (S-49); в `docs/sfu-limitations.md` честно зафиксировать предел; при росте — вынос медиаплоскости на отдельный сервис/внешний SFU как отдельное решение, не ломающее контракт |
| R-3 | «Один источник → несколько sender'ов» в aiortc: трек нельзя отдавать двум потребителям напрямую | Высокая / Высокое | `TrackRelay` с per-subscriber очередью (S-20), тест на 2 и 3 участников до интеграции с сигналингом; backpressure с дропом кадров |
| R-4 | NAT/файрволы: клиенты в интернете не соединяются | Высокая / Высокое | `coturn` в compose (S-47), `ice_servers` в `joined`/room-token (S-44), проверка через интернет в приёмке (S-57); не обещать работу без TURN |
| R-5 | Браузер требует secure context для `getUserMedia`/WS | Высокая / Среднее | `http://localhost` для локального MVP, HTTPS/WSS для LAN и прода (S-44); самоподписанный сертификат в dev `docs/deploy.md` |
| R-6 | Сложность матрицы прав и расхождения с TeamSpeak | Средняя / Среднее | S-31 с `docs/permissions.md`, `explain_permission`, 20+ табличных тестов; раннее согласование семантики с Агентом 2 |
| R-7 | Утечки задач/«призраки» presence при обрывах и рестартах | Средняя / Среднее | S-43 (reconnect, graceful shutdown), тесты на `asyncio.all_tasks()` после цикла join/leave, heartbeat/таймауты S-21 |
| R-8 | Нестабильные медиа-тесты в CI (тайминги, Windows-раннер) | Средняя / Среднее | Маркер `slow`, отдельный джоб, разумные допуски (≥ 20 кадров, таймаут 5 с), CI на `ubuntu-latest`, ретрай |
| R-9 | Масштабирование комнат на несколько процессов (S-51) | Средняя / Среднее | Room affinity/маршрутизация в Redis; fallback «1 узел = 1 SFU-процесс» с вертикальным масштабированием; явно зафиксировать ограничение в `docs/scaling.md` |
| R-10 | Рассинхрон с Агентом 2 по контракту / формат WS-сообщений | Средняя / Среднее | `docs/api-contract.md` + контрактные тесты (S-45), ранняя версия контракта уже в разделе 2, PR-изменения с уведомлением |
| R-11 | Утечка секретов (JWT, TURN, `.env` в git) | Низкая / Высокое | `.env` в `.gitignore`, `.env.example` без значений, секреты только из env, `pip-audit` (S-56), не логировать токены |
| R-12 | Потеря данных при сбое/обновлении | Низкая / Высокое | S-53 с обязательным учебным восстановлением, S-55 runbook отката, RPO/RTO зафиксированы |
| R-13 | Зависимость от Docker Desktop на Windows (WSL2, порты UDP) | Средняя / Среднее | S-01 фиксирует наличие Docker; ручной запуск (venv + SQLite) как fallback для разработки; `coturn` проверяется отдельно |
| R-14 | CPU-затраты Python-микшера/рекордера | Средняя / Среднее | Включать порогом/по запросу, выносить в отдельный процесс, замеры в S-49, ограничение `max_users` |

## 9. Порядок работы и статус-отчётность

1. Задачи выполняются строго по ID в пределах фазы; параллелить можно только задачи без взаимных зависимостей (например, S-15 и S-18, S-36 и S-37).
2. После каждой задачи: обновить чекбокс `[x]` в этом файле, сделать коммит `feat(server): S-XX <краткое название>`, прогнать `ruff check .` и `pytest -q`.
3. После каждой фазы — короткий отчёт в `docs/progress.md`: что закрыто, что перенесено, отклонения от оценок, открытые вопросы к Агенту 2.
4. Точки синхронизации с Агентом 2: (а) после S-11/S-13 — черновик контракта; (б) после S-22 — рабочий WS-сигналинг для веб-клиента; (в) после S-27 — приёмка MVP; (г) после S-45 — заморозка контракта `v1`.
5. Вопросы, требующие решения пользователя/лида: выбор схемы масштабирования SFU (S-51), необходимость записи разговоров (S-40), политика хранения файлов (S-36), состав мониторинга (S-54).

---

## Статус выполнения

### Фаза 0 (S-01…S-07) — завершена 2026-12-24

- S-01: `docs/env-report.md` создан; Python 3.12.10 (основной), pip 26.3.1 в venv, git 2.56.1, Java 17, VC++ 14.51.36247. Docker, Redis, PostgreSQL, Node.js — отсутствуют; планы установки/fallback зафиксированы в отчёте.
- S-02: созданы `server/.venv` (Python 3.12.10), каталоги `server/apps`, `server/config/settings`, `server/tests`, `server/scripts`, `server/requirements`, `deploy/`, `.github/workflows/`; корневой `.gitignore` не изменялся.
- S-03: установлены `requirements/dev.txt` (Django 5.1.15, DRF 3.17.2, channels 4.3.2, daphne 4.2.3, aiortc 1.18.0, av 19.1.0, drf-spectacular 0.30.0 и др.); lock — `server/requirements/lock-dev.txt`. Импорты django/rest_framework/channels/daphne/aiortc/av — ok.
- S-04: `server/scripts/check_aiortc.py` — `opus: found`, `loopback: 68–70 packets received`, exit 0. Примечание: в aiortc 1.18 удалённому пиру нужно передавать `localDescription` после сбора кандидатов (исходный объект `answer` кандидатов не содержит), иначе ICE не стартует; в скрипте STUN отключён (`RTCConfiguration(iceServers=[])`).
- S-05: `config/settings/{base,dev,prod,test}.py`, `.env.example` (все переменные сверены grep'ом), `manage.py` с дефолтом `config.settings.dev`; в prod отсутствие `SECRET_KEY`/`DATABASE_URL`/`REDIS_URL` роняет старт.
- S-06: `config/asgi.py` (ProtocolTypeRouter, http + websocket AuthMiddlewareStack), `config/routing.py` (пустой список), `config/urls.py` (`/admin/`, `/healthz/`, `/api/v1/` → `config/api_urls.py`). `manage.py check` для dev/test — no issues. Daphne проверен на 127.0.0.1:8010 (порт 8000 занят чужим процессом `manage.py runserver 127.0.0.1:8000 --noreload`, PID 21516): `curl.exe http://127.0.0.1:8010/healthz/` → `{"status": "ok"}` (200). WS `/ws/signaling/` пока не обслуживается (пустой `websocket_urlpatterns`, consumer появится в S-16).
- S-07: `pyproject.toml` (pytest: DJANGO_SETTINGS_MODULE=config.settings.test, asyncio_mode=auto, testpaths=["tests"], pythonpath=["."]; ruff: line-length 100, py312, E/F/I/B/UP; исключены .venv, __pycache__, для миграций отключён E501), `tests/test_health.py`. `ruff check .` — All checks passed; `pytest -q` — зелёный. `pre-commit` не подключался (опционально).

### S-08, S-09 (сверх Фазы 0)

- S-08: модели `accounts.User` (кастомный AbstractUser, `AUTH_USER_MODEL="accounts.User"`), `guilds.Guild`, `guilds.Channel` (voice/text, parent, unique(guild,parent,name) + unique(guild,name) для корневых, индекс по guild/parent/position), `guilds.Membership` (unique(user,guild)), `guilds.Invite`. Миграции `apps/accounts/migrations/0001_initial.py`, `apps/guilds/migrations/0001_initial.py`; `migrate` и `makemigrations --check` чистые. Тесты: `tests/test_models.py` (6 тестов), `tests/factories.py`.
- S-09: management-команда `bootstrap` (admin/admin, Guild demo, Lobby/General, Membership owner; отключается `ALLOW_DEV_BOOTSTRAP=False`, в prod False), `server/scripts/dev.ps1`, `tests/test_bootstrap.py::test_bootstrap_idempotent`. Отклонение: роль `Default` не создаётся — модель `Role` появится в S-14 (`permissions`), тогда команда `bootstrap`/`seed_permissions` будет дополнена.
- Проверки: `ruff check .` — All checks passed; `pytest -q` — 8 passed; `manage.py check` dev/test — no issues; `manage.py makemigrations --check` — No changes detected; `check_aiortc.py` — exit 0; `bootstrap` дважды — без ошибок и дублей.

### Отклонения и открытые вопросы

- Порт 8000 занят посторонним процессом Python (`manage.py runserver 127.0.0.1:8000 --noreload`, PID 21516) — не освобождался; проверка Daphne выполнена на порту 8010.
- Docker/Redis/PostgreSQL не устанавливались (см. `docs/env-report.md`); dev/test работают на SQLite + InMemoryChannelLayer.
- Корневой `.gitignore` не изменялся; дополнять не требуется (`.venv/`, `.env`, `db.sqlite3`, `__pycache__`, кэши уже игнорируются).
- Коммиты не выполнялись (по указанию лида).

