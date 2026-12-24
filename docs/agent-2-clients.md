# План Агента 2 — клиентские приложения (веб, Android, ПК)

> Проект: Golos — self-hosted голосовой сервер в духе TeamSpeak (сервер и медиаплоскость — Агент 1).
> Документ: `teamspeak-python-clone/docs/agent-2-clients.md`, версия 1.0.
> Связанные документы: `docs/architecture.md` (контракт §4), `docs/agent-1-server.md`, `docs/roadmap.md`.
> Оценки — в человеко-днях одного исполнителя (0,25 д. ≈ 2 ч, 0,5 д. ≈ 4 ч, 1 д. ≈ 8 ч); итог — в §7.

## 0. Как читать и вести план

- Задачи пронумерованы сквозным образом: `C-01 … C-56`. Формат ID: `C-<номер>`.
- Каждая задача содержит: цель, шаги, критерии готовности (DoD — то, что проверяемо), оценку, зависимости (ID задач, без которых нельзя начинать) и риски/примечания.
- Задача считается выполненной только при закрытых пунктах DoD; статус отмечается в `docs/agent-2-progress.md` (таблица: ID, статус `todo/in_progress/done/blocked`, дата, ссылка на PR/коммит, примечание).
- Ветки: `feat/web-…`, `feat/android-…`, `feat/desktop-…`, `ci/…`, `docs/…`; один PR — одна задача или логически связанная группа (не более 3 задач).
- Команды приведены для PowerShell на Windows; пути указаны относительно корня репозитория `teamspeak-python-clone/`.

## 1. Зона ответственности и границы

### 1.1. Что входит в зону Агента 2

1. **Веб-клиент (`web/`)** — эталонный клиент: вход/регистрация, выбор сервера, дерево каналов, голос через WebRTC (один исходящий аудиотрек в SFU, N−1 входящих), mute/deafen/PTT/VAD, индикация «говорит», список участников, настройки аудио, чат, переподключение, метрики `getStats`, админ-панель.
2. **Android-клиент (`android/`)** — Kotlin + Jetpack Compose; WebView-обёртка как быстрый стенд и нативный WebRTC-клиент как продукт; foreground service, аудиорежим и маршрутизация, PTT, фоновое удержание связи.
3. **ПК-приложение (`desktop/`)** — PyQt6 + QWebEngineView поверх собранного веб-клиента: трей, глобальные горячие клавиши PTT, автозапуск, сборка `.exe`/установщик, опционально Linux/macOS.
4. **Общая инженерная обвязка**: GitHub Actions CI для трёх платформ, версионирование, релизы, документация пользователя, матрица тестирования, чек-лист приёмки MVP.
5. **Уточнения к контракту** (совместно с Агентом 1): вопросы по §4 `architecture.md` фиксируются в `docs/agent-2-contract-clarifications.md` (C-07).

### 1.2. Что НЕ входит в зону Агента 2

- Django/Channels-приложение, модели, права, REST-эндпоинты, WebSocket-сигналинг, SFU на aiortc, coturn, nginx, docker-compose (это Агент 1). Клиентские задачи **не редактируют** `server/`.
- Собственный UDP-протокол, Opus-кодек «вручную», видео, screen-share, оверлей, whisper, запись, боты, iOS — вне MVP (см. §1 `architecture.md`).
- Хостинг, домены, выпуск публичных TLS-сертификатов (нужен только dev-сертификат для LAN — C-06).

### 1.3. Принципы

- **Один протокол — три платформы**: веб-клиент задаёт семантику (сообщения, состояния, поведение при реконнекте), Android и ПК повторяют её.
- **WebRTC по умолчанию**: Opus, DTLS-SRTP, встроенные `echoCancellation`/`noiseSuppression`/`autoGainControl`, джиттер-буфер — «из коробки» браузера, WebView/Android SDK и Qt WebEngine.
- **Сначала вертикальный срез, потом полировка**: критерий MVP — два браузера в одной комнате слышат друг друга с задержкой < 500 мс в локальной сети (C-16, C-29, C-56).
- **Ничего не считать установленным**: Фаза 0 — это проверки и установка, а не предположения.
- **Node.js нужен только для сборки веба**, не для рантайма: ПК-обёртка и сервер раздают готовый `web/dist`.

## 2. Структура репозитория (целевая)

```
teamspeak-python-clone/
├─ server/                         # Агент 1 (не трогаем)
├─ docs/
│  ├─ architecture.md
│  ├─ agent-1-server.md
│  ├─ agent-2-clients.md           # этот документ
│  ├─ agent-2-contract-clarifications.md   # C-07
│  ├─ environment-report.md        # C-01
│  ├─ adr/ADR-001-web-stack.md … ADR-004-android.md   # C-08, C-31, C-42
│  ├─ mvp-acceptance.md, testing-matrix.md, agent-2-progress.md
│  └─ user-guide-web.md, user-guide-android.md, user-guide-desktop.md, faq.md
├─ scripts/                        # check-env.ps1, build-web.ps1, bump-version.ps1, dev-tls.ps1
├─ web/                            # эталонный веб-клиент (Vite + React + TypeScript)
│  ├─ package.json, package-lock.json, .nvmrc, tsconfig.json, vite.config.ts, eslint.config.js
│  ├─ .env.example                 # VITE_API_BASE=/api/v1, VITE_WS_BASE, VITE_DEV_HTTPS
│  ├─ index.html
│  ├─ public/
│  └─ src/
│     ├─ main.tsx, App.tsx, router.tsx
│     ├─ api/        client.ts, auth.ts, servers.ts, channels.ts, members.ts, admin.ts, types.ts
│     ├─ signaling/  messages.ts, SignalingClient.ts, protocol.ts
│     ├─ voice/      VoiceEngine.ts, PeerConnection.ts (perfect negotiation), devices.ts,
│     │              vadWorklet.ts, ptt.ts, stats.ts, audioLevels.ts, remoteAudio.ts
│     ├─ store/      authStore.ts, serverStore.ts, voiceStore.ts, chatStore.ts, settingsStore.ts
│     ├─ pages/      LoginPage.tsx, RegisterPage.tsx, ServersPage.tsx, ServerPage.tsx, AdminPage.tsx
│     ├─ components/ auth/, servers/, channels/, voice/, chat/, admin/, ui/
│     ├─ hooks/      useAudioLevel.ts, useHiddenTab.ts, useHotkeys.ts
│     └─ styles/
│  └─ tests/         unit/, e2e/ (Playwright, C-29), fixtures/
├─ android/                        # Kotlin + Jetpack Compose
│  ├─ settings.gradle.kts, build.gradle.kts, gradle.properties, gradlew.bat
│  ├─ gradle/libs.versions.toml    # единый каталог версий
│  └─ app/
│     ├─ build.gradle.kts
│     └─ src/main/
│        ├─ AndroidManifest.xml
│        ├─ assets/web/            # опционально: web/dist для WebView-стенда (C-33)
│        ├─ java/com/golos/client/
│        │  ├─ ui/  login/ servers/ channels/ voice/ settings/ theme/
│        │  ├─ data/ api/ TokenStore.kt ServerRepository.kt
│        │  ├─ signaling/ SignalingClient.kt Messages.kt
│        │  ├─ voice/ VoiceEngine.kt AudioRouteManager.kt VoiceService.kt
│        │  └─ util/
│        └─ res/xml/network_security_config.xml (debug)
├─ desktop/                        # PyQt6 + QWebEngineView
│  ├─ pyproject.toml, requirements.txt, requirements-dev.txt
│  ├─ golos_desktop/ __main__.py, app.py, webview.py, bridge.py (QWebChannel),
│  │                 tray.py, hotkeys.py, single_instance.py, autostart.py, settings.py, logging_setup.py, updater.py
│  ├─ assets/ icon.ico, icon.png, ptt-keys.json
│  ├─ packaging/ golos.spec, installer.iss, version_info.txt
│  └─ tests/
└─ .github/workflows/ ci-web.yml, ci-android.yml, ci-desktop.yml, release.yml
```

Соглашения: TypeScript — strict, без `any` в `src/api` и `src/signaling`; имена WS-событий и полей — ровно как в §4.2 `architecture.md`; CSS — модули/переменные; версия контракта — константа `CONTRACT_VERSION = 1` в `web/src/signaling/messages.ts` и `android/.../Messages.kt`.

## 3. Контракт и уточнения к нему

### 3.1. Что берём из `architecture.md` §4 без изменений

- REST `/api/v1/`: `auth/register|login|refresh`, `me`, `servers/`, `servers/{id}/channels/`, `channels/{id}/messages/`, `servers/{id}/members/`, `servers/{id}/roles/`, `channels/{id}/voice-token/`, `servers/{id}/bans/`, `servers/{id}/invites/`, `members/{id}/kick|mute`, `servers/{id}/audit-log/`. Аутентификация — `Authorization: Bearer <access>`.
- WebSocket `wss://<host>/ws/signaling/?token=<access>`; JSON с полем `type`; клиент→сервер: `join, leave, offer, answer, ice, state_update, chat`; сервер→клиент: `joined, offer, answer, ice, participant_joined, participant_left, state_update, chat, error`.
- Порядок установления голоса: `voice_token` → WS → `join` → `joined` → offer/answer/ICE с SFU → SFU ретранслирует треки остальных.

### 3.2. Уточнения, которые нужно согласовать с Агентом 1 (C-07)

| № | Вопрос | Предложение Агента 2 |
|---|---|---|
| 1 | Откуда клиент берёт `iceServers` (STUN/TURN)? | Ответ `POST /channels/{id}/voice-token/`: `{voice_token, expires_at, ws_url, ice_servers[]}` — TURN-креденшлы короткоживущие, выдаёт сервер |
| 2 | Кто инициирует offer? | Стартовый offer — клиент (`sendrecv` аудио, один m-line); при появлении нового участника SFU шлёт renegotiation-offer существующим клиентам → клиент отвечает `answer`. Роли: клиент «вежливый» (polite) при коллизии offer'ов — см. perfect negotiation |
| 3 | Как сопоставить входящий трек и участника? | SFU кладёт `stream.id = peer_id` (msid) **или** в `joined`/`offer` передаёт `track_map: {mid: peer_id}`. Без этого невозможно связать `ontrack` с участником |
| 4 | Приходят ли события вне голосового канала? | Минимум: `channel_created/updated/deleted`, `member_updated`, `kicked`, `banned` в том же WS (иначе дерево каналов обновляется только по REST-поллингу/действию). Если в MVP нет — клиент опрашивает REST после действий |
| 5 | Ограничения `state_update` | Клиент шлёт `speaking` только при изменении + keepalive раз в 5 с; сервер нормализует и рассылает `{id, muted, deafened, speaking}` |
| 6 | Переподключение | `voice_token` живёт 5 мин: нужен способ получить новый по WS (или повторный REST-вызов). Grace-период при обрыве WS: 10–15 с, затем `participant_left` |
| 7 | Точный состав `joined` | `{room, peer_id, participants:[{id, username, muted, deafened, speaking}], ice_servers?}`, `peer_id` — идентификатор собственной сессии для сопоставления с `id` в событиях |
| 8 | Формат ошибок и пагинация | HTTP-ошибки: `{code, message, details?}`; WS `error {code, message}` с кодами `invalid_token, no_permission, banned, channel_full, voice_token_expired, rate_limited`; история: `?before=<id>&limit=50` |
| 9 | CORS для dev | Разрешить origins `http://localhost:5173`, `https://<lan-ip>:8443` в dev-профиле |

### 3.3. Форматы сообщений (эталон для всех трёх клиентов)

```ts
// web/src/signaling/messages.ts — discriminated union
export type ClientToServer =
  | { type: 'join'; channel_id: number; voice_token: string }
  | { type: 'leave' }
  | { type: 'offer'; sdp: string }
  | { type: 'answer'; sdp: string }
  | { type: 'ice'; candidate: RTCIceCandidateInit }
  | { type: 'state_update'; muted: boolean; deafened: boolean; speaking: boolean }
  | { type: 'chat'; channel_id: number; text: string };

export type ServerToClient =
  | { type: 'joined'; room: string; peer_id: string; participants: Participant[]; ice_servers?: RTCIceServer[] }
  | { type: 'offer'; sdp: string; peer_id?: string }
  | { type: 'answer'; sdp: string; peer_id?: string }
  | { type: 'ice'; candidate: RTCIceCandidateInit; peer_id?: string }
  | { type: 'participant_joined'; id: string; username: string; muted: boolean; deafened: boolean; speaking?: boolean }
  | { type: 'participant_left'; id: string }
  | { type: 'state_update'; id: string; muted?: boolean; deafened?: boolean; speaking?: boolean }
  | { type: 'chat'; channel_id: number; from: string; text: string; ts: string }
  | { type: 'error'; code: string; message: string };
```

Парсинг на клиенте — через type guard (`isServerToClient`), неизвестный `type` логируется и игнорируется (не роняет клиент).

## 4. Фазы и задачи

### Фаза 0 — подготовка окружения (C-01 … C-07, 4,25 д.)

#### C-01 — Аудит рабочего окружения и отчёт о состоянии
- **Цель:** зафиксировать фактические версии инструментов и ничего не устанавливать; получить список пробелов.
- **Шаги:**
  1. Создать `scripts/check-env.ps1` (только чтение, без изменений системы): проверяет `python --version`, `py -0p`, `java -version`, `javac -version`, `$env:JAVA_HOME`, `node -v`, `npm -v`, `git --version`, `where.exe adb`, `where.exe sdkmanager`, наличие `C:\Program Files\Android\Android Studio`, `Get-Command winget`, версию Windows, свободное место на диске, включённость WHPX/Hyper-V (`Get-WindowsOptionalFeature -Online -FeatureName HypervisorPlatform`).
  2. Запустить скрипт и сохранить вывод в `docs/environment-report.md` (таблица: инструмент / требуется / обнаружено / действие / задача).
  3. Явно отметить: Node.js **не установлен** → C-02; Android SDK/Studio **не проверялись** → C-04; Java 17 по условию есть — подтвердить выводом `javac` → C-03.
  4. Проверить, что порты 8000, 5173, 8443, 443 свободны (`Get-NetTCPConnection -State Listen`).
- **Критерии готовности:**
  - [ ] `docs/environment-report.md` содержит дату, вывод всех команд и таблицу пробелов.
  - [ ] `scripts/check-env.ps1` идемпотентен и не требует прав администратора.
- **Оценка:** 0,5 д.
- **Зависимости:** —
- **Риски/примечания:** нет прав администратора или корпоративные политики — зафиксировать и выбрать установку per-user (MSI/zip-дистрибутивы). `winget` может отсутствовать — тогда установка вручную по ссылкам в C-02…C-04.

#### C-02 — Установка и фиксация Node.js LTS
- **Цель:** получить `node`/`npm` для сборки веб-клиента и Playwright-тестов (в рантайме не используются).
- **Шаги:**
  1. Установить LTS: `winget install --id OpenJS.NodeJS.LTS -e` (альтернатива — MSI с nodejs.org или `winget install CoreyButler.NVMforWindows`, затем `nvm install lts; nvm use lts`).
  2. Открыть новое окно терминала, проверить `node -v`, `npm -v`, `npm config get registry`.
  3. Зафиксировать версию: `web/.nvmrc` (например, `22`), поле `"engines": {"node": ">=20"}` в `web/package.json`.
  4. Создать `web/package-lock.json` при первом `npm install` (в C-09) и коммитить его.
- **Критерии готовности:**
  - [ ] `node -v` соответствует `web/.nvmrc`; `npm -v` ≥ 10.
  - [ ] После перезапуска терминала команды доступны без ручной правки PATH.
- **Оценка:** 0,5 д.
- **Зависимости:** C-01
- **Риски/примечания:** LTS-ветка со временем меняется — версия зафиксирована в `.nvmrc`, CI читает её через `node-version-file`. Прокси/зеркало npm — задать `npm config set registry`. Антивирус может блокировать установку — ставить в интерактивном режиме.

#### C-03 — Проверка и настройка JDK 17
- **Цель:** убедиться, что для Gradle доступен именно JDK 17.
- **Шаги:**
  1. `java -version`, `javac -version`, `keytool -help`, `echo $env:JAVA_HOME`.
  2. Если `javac` нет или версия не 17.x — `winget install EclipseAdoptium.Temurin.17.JDK`.
  3. Задать пользовательскую переменную: `[Environment]::SetEnvironmentVariable('JAVA_HOME','C:\Program Files\Eclipse Adoptium\jdk-17.x.x-hotspot','User')` и добавить `%JAVA_HOME%\bin` в `Path`.
  4. Зафиксировать в `docs/environment-report.md` путь к JDK и версию.
- **Критерии готовности:**
  - [ ] `javac -version` → 17.x; `JAVA_HOME` указывает на JDK 17; `keytool` доступен (понадобится для keystore в C-40).
- **Оценка:** 0,25 д.
- **Зависимости:** C-01
- **Риски/примечания:** несколько JDK в PATH; Android Studio использует свой Embedded JDK, а CLI-сборка — `JAVA_HOME`. При расхождении задать `org.gradle.java.home` в `~/.gradle/gradle.properties`.

#### C-04 — Установка Android Studio, SDK и подготовка устройств
- **Цель:** рабочая сборка Android-проекта и возможность запуска на эмуляторе и физическом устройстве.
- **Шаги:**
  1. Установить: `winget install --id Google.AndroidStudio -e` (или с developer.android.com); при первом запуске — стандартный SDK в `%LOCALAPPDATA%\Android\Sdk`.
  2. SDK Manager: Android SDK Platform 35 (и 34), Build-Tools, Platform-Tools, Emulator; NDK **не обязателен** — WebRTC-библиотека подключается готовым AAR с нативными `.so`.
  3. Проверить `sdkmanager --list_installed` и `adb devices` (добавить `platform-tools` в PATH).
  4. Создать AVD: Pixel 6, API 35, x86_64; в настройках AVD включить «Microphone → Virtual microphone uses host audio input».
  5. Подключить физическое устройство: «Для разработчиков» → USB-отладка → `adb devices` → `authorized`.
  6. Проверить свободное место (нужно ≥ 12 ГБ).
- **Критерии готовности:**
  - [ ] `sdkmanager --list_installed` показывает `platforms;android-35`, `build-tools;35.0.0`, `platform-tools`.
  - [ ] AVD запускается; `adb devices` видит устройство/эмулятор.
- **Оценка:** 1,0 д.
- **Зависимости:** C-01, C-03
- **Риски/примечания:** аппаратная виртуализация (WHPX) может быть выключена — эмулятор будет медленным; тогда основной стенд — физическое устройство. Микрофон эмулятора работает нестабильно — приёмку (C-41) проводить на «железе». `adb reverse tcp:8000 tcp:8000` — для доступа к `localhost` ПК с устройства по USB.

#### C-05 — Каркас репозитория и общие соглашения
- **Цель:** создать папки и правила, в которых будут работать все последующие задачи.
- **Шаги:**
  1. Создать `web/`, `android/`, `desktop/`, `docs/adr/`, `scripts/`, `.github/workflows/` (содержимое — в соответствующих задачах).
  2. Дополнить существующий `.gitignore`: `android/.idea/`, `android/*.aab`, `web/coverage/`, `web/playwright-report/`, `web/test-results/`, `desktop/.venv/`, `desktop/logs/`, `*.pem`, `*.key`, `certs/` (dev-сертификаты не коммитить), `keystore.properties`.
  3. Добавить `.editorconfig` (charset utf-8, LF; TS — 2 пробела, Python — 4, Kotlin — 4), шаблон ADR `docs/adr/ADR-000-template.md`, `docs/agent-2-progress.md` (таблица статусов всех C-ID).
  4. Обновить `README.md` корня: описание, карта репозитория, быстрый старт со ссылками на документы; завести `CHANGELOG.md` (Keep a Changelog).
  5. Зафиксировать: `server/` — зона Агента 1, коммиты Агента 2 его не меняют; первый коммит с каркасом.
- **Критерии готовности:**
  - [ ] Структура создана, `git status` чист после коммита, README описывает карту репозитория.
- **Оценка:** 0,5 д.
- **Зависимости:** C-01
- **Риски/примечания:** не коммитить секреты и сертификаты; согласовать с Агентом 1, кто владеет корневым README и `docs/roadmap.md`.

#### C-06 — Локальный стенд, TLS для LAN и доступ с Android
- **Цель:** `getUserMedia` работает в браузере ПК и на телефоне по сети (secure context), сигналинг — по `wss://`.
- **Шаги:**
  1. Установить mkcert (`winget install FiloSottile.mkcert`), выполнить `mkcert -install`, выпустить сертификат на LAN-IP: `mkcert -cert-file certs/dev-cert.pem -key-file certs/dev-key.pem 192.168.x.x localhost 127.0.0.1`.
  2. Корневой CA (`mkcert -CAROOT` → `rootCA.pem`) установить в доверенные на Windows и как пользовательский сертификат на Android (Настройки → Безопасность → Шифрование и учётные данные → Установить сертификат → «Сертификат ЦС»).
  3. Настроить HTTPS для dev-сервера Vite (`server.https` с `certs/dev-cert.pem`/`dev-key.pem`, `server.host: true`, порт 8443) — в `vite.config.ts` (C-09) или отдельным `vite.config.https.ts`.
  4. Проверить проксирование `/api` и `/ws` на сервер Агента 1 (Daphne/nginx) — по его инструкции запуска; при отсутствии сервера использовать mock-стенд (C-15).
  5. Для нативного Android (C-34…C-36): добавить `res/xml/network_security_config.xml` с `<certificates src="user"/>` **только в debug-сборке** (иначе OkHttp не доверяет пользовательскому CA).
  6. Проверить с телефона: `https://<lan-ip>:8443` открывается без предупреждения, `navigator.mediaDevices` определён, `isSecureContext === true`.
- **Критерии готовности:**
  - [ ] С Android-браузера открывается https-страница без предупреждений, доступ к микрофону запрашивается.
  - [ ] В `docs/environment-report.md` записаны LAN-IP, порты, пути к сертификатам, команда запуска стенда.
- **Оценка:** 1,0 д.
- **Зависимости:** C-04, C-05
- **Риски/примечания:** на Android 7+ пользовательским CA не доверяют приложения (но доверяет браузер); для release-сборок — настоящий сертификат или отказ от проверки только в debug. Динамический IP меняется — перевыпуск сертификата. Windows Firewall может блокировать порт — добавить правило для частной сети.

#### C-07 — Согласование уточнений контракта с Агентом 1
- **Цель:** до начала кодирования зафиксировать ответы на 9 вопросов из §3.2, чтобы не переписывать транспорт.
- **Шаги:**
  1. Прочитать `architecture.md` §4 и (если готов) `agent-1-server.md`.
  2. Оформить `docs/agent-2-contract-clarifications.md`: по каждому пункту — вопрос, предложение, статус (`open/agreed/rejected`), дата.
  3. Отправить Агенту 1/лиду через `team_message` компактный список вопросов 1–9 и предложить срок ответа (1–2 дня).
  4. По ответам обновить TypeScript-типы (C-10) и Kotlin-модели (C-34); при отказе — зафиксировать компромисс.
  5. Если Агент 1 ещё не отвечает — не блокироваться: начать C-08…C-09, для C-15/C-16 использовать mock-сервер сигналинга с этими же типами.
- **Критерии готовности:**
  - [ ] Документ содержит все 9 пунктов со статусом и итоговым решением.
  - [ ] Для каждого «agreed» есть точный JSON-пример/тип.
- **Оценка:** 0,5 д.
- **Зависимости:** C-05
- **Риски/примечания:** критичны пункты 1–3 (ICE-конфиг, инициатор offer, маппинг трек↔участник): без них голос не заработает. Изменение контракта после старта C-16 — дорого; лучше подождать 1 день.

### Фаза 1 — MVP: веб-клиент (C-08 … C-30, 29,25 д.)

#### C-08 — ADR-001: выбор стека веб-клиента
- **Цель:** обоснованно выбрать стек и зафиксировать последствия.
- **Шаги:**
  1. Сравнить варианты: (A) Vite + React 18 + TypeScript (strict) + Zustand + React Router + CSS Modules; (B) минималистичный vanilla TypeScript/ES-модули без фреймворка; (C) Next.js/Nuxt.
  2. Критерии: типизация WS-контракта, тестируемость (Vitest), скорость разработки админ-панели, размер бандла, отсутствие Node в рантайме (сборка → статика), пригодность `web/dist` для встройки в PyQt WebEngine и Android WebView.
  3. Выбрать (A); отвергнуть (B) — админка и голосовое состояние плохо тестируются без компонентной модели; (C) — серверный рендер не нужен.
  4. Записать `docs/adr/ADR-001-web-stack.md`: контекст, решение, альтернативы, последствия (Node нужен только на этапе сборки; `npm ci` в CI).
- **Критерии готовности:**
  - [ ] ADR-001 заполнен и согласован с лидом; зафиксированы точные мажорные версии.
- **Оценка:** 0,25 д.
- **Зависимости:** C-06, C-07
- **Риски/примечания:** если Node поставить нельзя — fallback (B); но по C-02 Node ставится, поэтому выбор (A) безопасен.

#### C-09 — Каркас `web/`: сборка, линтеры, тесты, окружение
- **Цель:** пустое приложение, которое собирается, линтуется и тестируется одной командой.
- **Шаги:**
  1. `npm create vite@latest web -- --template react-ts` (в корне репо), затем `cd web; npm install`.
  2. Настроить `tsconfig.json`: `strict`, `noUncheckedIndexedAccess`, `noFallthroughCasesInSwitch`, alias `@/ → src/`; `vite.config.ts`: `server.host`, `server.port: 5173`, опциональный https из C-06, `server.proxy['/api'] → http://localhost:8000`.
  3. ESLint 9 flat config (`eslint.config.js`): `@eslint/js`, `typescript-eslint`, `eslint-plugin-react-hooks`, `eslint-plugin-react-refresh`; Prettier (`.prettierrc`).
  4. Vitest + `@testing-library/react` + `jsdom`; `tests/unit/setup.ts`.
  5. Скрипты: `dev`, `build`, `preview`, `lint`, `typecheck`, `test` (`vitest run`), `test:watch`, `test:e2e`.
  6. `.env.example`: `VITE_API_BASE=/api/v1`, `VITE_WS_BASE=`, `VITE_DEV_HTTPS=false`; `.env.local` не коммитить.
- **Критерии готовности:**
  - [ ] `npm run dev` открывает страницу; `npm run build`, `npm run typecheck`, `npm run lint`, `npm test` — зелёные.
  - [ ] `package-lock.json` закоммичен; `node_modules/` и `dist/` игнорируются.
- **Оценка:** 0,5 д.
- **Зависимости:** C-02, C-05, C-08
- **Риски/примечания:** расхождения версий peer-зависимостей — фиксировать версии точно; не добавлять тяжёлые UI-библиотеки без нужды.

#### C-10 — Типы контракта и API-клиент
- **Цель:** единая типизированная обёртка REST `/api/v1/` с обновлением токена.
- **Шаги:**
  1. `src/api/types.ts`: `User, Server, Channel, ChannelNode, Member, Role, Permission, Ban, Invite, Message, VoiceTokenResponse, ApiError`.
  2. `src/api/client.ts`: `apiFetch<T>(path, {method, body, auth})` на `fetch` + `AbortController` (таймаут 10 с); `Authorization: Bearer`; разбор ошибок `{code, message}` → класс `ApiError(status, code, message)`; базовый URL из `import.meta.env.VITE_API_BASE`.
  3. Хранилище токенов `src/api/tokens.ts`: access — в памяти, refresh — в `localStorage` (MVP; пометка о риске XSS; переход на httpOnly-cookie согласовать в C-07); `refreshTokens()` при 401 — один in-flight запрос, остальные ждут; при неудаче — logout.
  4. Модули: `auth.ts` (`register, login, refresh, me`), `servers.ts` (`list, create, joinByInvite`), `channels.ts` (`tree, create, update, delete, messages, voiceToken`), `members.ts` (`list, kick, mute`), `admin.ts` (`roles, bans, invites, audit`).
  5. Юнит-тесты (C-28) на 401→refresh→retry и на повторный 401.
- **Критерии готовности:**
  - [ ] Типы покрывают все эндпоинты §4.1 `architecture.md`; нет `any`.
  - [ ] `refresh` работает: протухший access → запрос повторяется один раз.
- **Оценка:** 1,0 д.
- **Зависимости:** C-07, C-09
- **Риски/примечания:** имена полей уточнять у Агента 1; при изменении контракта правится только `types.ts` + модуль.

#### C-11 — Аутентификация: вход, регистрация, выход
- **Цель:** пользователь может зарегистрироваться, войти, выйти; сессия переживает перезагрузку.
- **Шаги:**
  1. `pages/LoginPage.tsx`, `pages/RegisterPage.tsx`: логин/пароль (и e-mail/username по контракту), валидация до отправки, состояние загрузки, вывод ошибок 400/401/429 понятным текстом.
  2. `store/authStore.ts` (Zustand): `user, status, login(), register(), logout(), bootstrap()` — на старте пытается `me` по refresh-токену.
  3. `RequireAuth` (React Router) и редирект `login → servers`; `logout` очищает токены, закрывает WS, отправляет `leave`.
- **Критерии готовности:**
  - [ ] Регистрация → вход → `/me` работает вручную против сервера/мока.
  - [ ] После F5 сессия сохраняется; неверный пароль даёт понятное сообщение без сырого JSON.
- **Оценка:** 1,0 д.
- **Зависимости:** C-10
- **Риски/примечания:** разные коды ошибок у сервера — свести в маппинг в C-25.

#### C-12 — Экран серверов: список, создание, вход по инвайту
- **Цель:** выбор сервера — точка входа в дерево каналов.
- **Шаги:**
  1. `pages/ServersPage.tsx`: `GET /servers/` → карточки (название, число участников/каналов, роль пользователя).
  2. Создание сервера (`POST /servers/`) — модальное окно, имя, описание.
  3. Вступление по инвайту: поле/ссылка `…/invite/<code>` → REST-эндпоинт из C-07 → после успеха сервер появляется в списке.
  4. Пустое состояние и ошибки; переход → `/servers/:serverId`.
- **Критерии готовности:**
  - [ ] Список отображается; создание и вход по инвайту работают; пустой список показывает подсказку.
- **Оценка:** 1,0 д.
- **Зависимости:** C-11
- **Риски/примечания:** точный путь эндпоинта вступления — из C-07; без него кнопка скрыта.

#### C-13 — Оболочка сервера: дерево каналов, участники, выбор канала
- **Цель:** главный экран сервера с навигацией по каналам.
- **Шаги:**
  1. `pages/ServerPage.tsx`: трёхколоночный layout — дерево каналов слева, контент по центру, участники справа (на узких экранах — панели сворачиваются, см. C-27).
  2. `components/channels/ChannelTree.tsx`: рекурсивный рендер (`ChannelNode[]`): категории, голосовые/текстовые каналы, иконки, сортировка по `position`, выделение текущего.
  3. `store/serverStore.ts`: загрузка `GET /servers/{id}/channels/` и `/members/`; действия `selectChannel`, `refreshTree`.
  4. `components/channels/ChannelView.tsx`: для голосового канала — сцена с участниками и кнопкой «Подключиться» (передаёт управление C-16); для текстового — панель чата (C-21).
  5. Обновление дерева после админских действий (C-26) и по WS-событиям, если они есть (C-07 п.4); иначе — кнопка «Обновить» и поллинг 30 с.
- **Критерии готовности:**
  - [ ] Дерево любой вложенности рендерится; выбор канала переключает центральную область; список участников сервера виден.
- **Оценка:** 1,5 д.
- **Зависимости:** C-12
- **Риски/примечания:** формат дерева (плоский список с `parent_id` или вложенный) — уточнить в C-07; предусмотреть нормализацию в `ChannelNode`.

#### C-14 — Аудиоустройства и захват микрофона
- **Цель:** надёжно получить `MediaStream` микрофона и подготовить аудиоинфраструктуру браузера.
- **Шаги:**
  1. `src/voice/devices.ts`: `getUserMedia({ audio: { echoCancellation: true, noiseSuppression: true, autoGainControl: true, channelCount: 1, sampleRate: 48000 }, video: false })`.
  2. Маппинг ошибок: `NotAllowedError` («разрешите доступ к микрофону в настройках сайта»), `NotFoundError`, `NotReadableError` (занят другим приложением), `OverconstrainedError`, `SecurityError` (не HTTPS/localhost).
  3. `enumerateDevices()` после получения разрешения (до него `label` пустые); подписка на `navigator.mediaDevices.addEventListener('devicechange', …)`.
  4. `src/voice/audioContext.ts`: singleton `AudioContext`, `ensureRunning()` по первому жесту (`pointerdown`/`keydown`, `{ once: true }`); если `state === 'suspended'` — оверлей «Нажмите, чтобы включить звук».
  5. Проверка `window.isSecureContext`: на `http://<ip>` — экран-объяснение «Нужен https или localhost» с ссылкой на C-06.
  6. Тестовый индикатор уровня микрофона в настройках (использует `analyser`, C-19).
- **Критерии готовности:**
  - [ ] В Chrome, Edge, Firefox микрофон захватывается, `AudioContext.state === 'running'`; каждая ошибка даёт человекочитаемый текст.
  - [ ] На `http://<lan-ip>` показывается объяснение, а не молчаливый отказ.
- **Оценка:** 1,5 д.
- **Зависимости:** C-09
- **Риски/примечания:** автозапуск AudioContext до жеста пользователя запрещён политикой браузеров; в Firefox `echoCancellation` может игнорироваться — не ошибка. `sampleRate` — пожелание, не `exact`.

#### C-15 — Транспорт сигналинга: типизированный WebSocket-клиент
- **Цель:** надёжный канал «клиент ↔ сервер сигналинга» для голоса и чата.
- **Шаги:**
  1. `src/signaling/messages.ts`: `ClientToServer`, `ServerToClient` (см. §3.3), type guards `isServerToClient`, фабрики сообщений, `CONTRACT_VERSION = 1`.
  2. `src/signaling/SignalingClient.ts`: конечный автомат `idle → connecting → open → reconnecting → closed`; URL `${VITE_WS_BASE || location.origin.replace(/^http/, 'ws')}/ws/signaling/?token=<access>`; подписка `on(type, handler)`/`off`.
  3. Очередь исходящих при `connecting/reconnecting` (ограничить 50 сообщений, `offer/answer` не ставить в очередь, а отбрасывать как устаревшие); `send()` возвращает `boolean`.
  4. Heartbeat: если сервер не шлёт ping/pong — таймаут 30 с без входящих сообщений → принудительный reconnect.
  5. Reconnect: exponential backoff 0,5 → 1 → 2 → 4 → 8 → 15 с + jitter ±20 %; коды закрытия: `4001` (токен истёк) → `refreshTokens()` и reconnect сразу; `4003` (бан/нет прав) → не ретраить, показать ошибку; `1000` (нормальное закрытие по нашему `leave`) → не ретраить.
  6. `scripts/mock-signaling.mjs` (Node): минимальный WS-сервер, принимающий `join` и отвечающий `joined`/`participant_joined`/`error` — для ручной и юнит-проверки без Агента 1.
- **Критерии готовности:**
  - [ ] Юнит-тесты (fake WebSocket): backoff-последовательность, очередь, коды 4001/4003, парсинг всех типов.
  - [ ] `node scripts/mock-signaling.mjs` + ручной тест из консоли: `join` → `joined`.
- **Оценка:** 1,5 д.
- **Зависимости:** C-10, C-14
- **Риски/примечания:** токен в query попадает в логи — принять для MVP с оговоркой (в C-07 предложить header/subprotocol). Не использовать `onmessage` без try/catch — битый JSON не должен ронять клиент.

#### C-16 — Голосовое ядро MVP: два браузера слышат друг друга (ключевая задача)
- **Цель:** установить WebRTC-соединение с SFU, отправить свой аудиотрек и воспроизвести N−1 входящих.
- **Шаги:**
  1. `src/voice/VoiceEngine.ts`: сценарий подключения — `POST /channels/{id}/voice-token/` → `SignalingClient.connect(access)` → `send({type:'join', channel_id, voice_token})` → обработка `joined {room, peer_id, participants, ice_servers?}`.
  2. `RTCPeerConnection` с `{ iceServers, bundlePolicy: 'max-bundle' }` (ICE-сервера из `voice-token`/`joined`; без них — пустой список для LAN); `addTransceiver('audio', { direction: 'sendrecv', streams: [localStream] })`; `createOffer({ offerToReceiveAudio: true })` → `setLocalDescription` → `send({type:'offer', sdp})`.
  3. Приём: `answer` → `setRemoteDescription`; входящие `ice` → `addIceCandidate` с буфером до появления `remoteDescription`; исходящие `icecandidate` (`event.candidate`) → `send({type:'ice', candidate})`.
  4. `pc.ontrack`: взять `event.streams[0]`; `peerId = event.streams[0].id` (или `track_map`, C-07 п.3) → `<audio>`-элемент на участника (`id="remote-audio-<peerId>"`, `autoplay`, `playsInline`, `srcObject = stream`), вызвать `play()` (после жеста пользователя или `ensureRunning()`); для `event.streams` пустого — собрать `MediaStream([track])`.
  5. Renegotiation: если сервер присылает `offer` (новый участник) — `setRemoteDescription(offer)` → `createAnswer` → `setLocalDescription` → `send({type:'answer'})`; при коллизии (offer от SFU во время нашего offer) — правило polite/impolite из C-07 п.2 (сравнение `peer_id`/строк).
  6. Уход: `leave` / закрытие страницы (`sendBeacon`/`beforeunload` → `send({type:'leave'})`), остановка локального трека, `pc.close()`, удаление `<audio>` по `participant_left` и по `track.onended`.
  7. Логирование состояний: `pc.connectionState`, `pc.iceConnectionState`, `pc.signalingState`, `iceGatheringState` в `console.debug` и в диагностику (C-23).
- **Критерии готовности:**
  - [ ] **Два окна/браузера (Chrome + Edge или Chrome + Firefox) одного ПК в одном голосовом канале слышат друг друга**; при `mute` собеседника на его стороне звук пропадает.
  - [ ] `await pc.getStats()` содержит `outbound-rtp(kind=audio)` с `bytesSent > 0` и `inbound-rtp(kind=audio)` с `bytesReceived > 0`.
  - [ ] При выходе одного участника у второго его трек исчезает (`participant_left`), звук не «зависает».
- **Оценка:** 2,5 д.
- **Зависимости:** C-13, C-14, C-15; **внешняя** — готовность SFU Агента 1 (или его loopback-заглушки).
- **Риски/примечания:** критический путь MVP. Если SFU не готов — не ждать: поднять временный `aiortc`-echo-шлюз либо тестировать на двух браузерах через mock-сигналинг; но итоговая приёмка — с реальным SFU. Автовоспроизведение: `audio.play()` может быть отклонён до жеста — кнопка «Включить звук». Эхо при тесте на одном ПК с колонками — норма, использовать наушники или два устройства. Не отключать `echoCancellation`.

#### C-17 — Mute / Deafen и синхронизация состояния
- **Цель:** управление собственным микрофоном и звуком собеседников с отражением статуса у всех.
- **Шаги:**
  1. `store/voiceStore.ts`: `selfMuted`, `selfDeafened`, `remoteVolumes: Record<peerId, number>`, вычисляемое `micEnabled = !selfMuted && !selfDeafened`.
  2. Применение: `localTrack.enabled = micEnabled`; при `deafened` — `audio.muted = true` для всех удалённых `<audio>` (индивидуальные громкости не терять, восстанавливать при снятии).
  3. Отправка `{type:'state_update', muted, deafened, speaking:false}` при каждом изменении; после реконнекта — повторно.
  4. UI: кнопки в нижней панели управления с состоянием, горячие клавиши `M` (mute) и `D` (deafen) — игнорировать при вводе текста в `input/textarea`.
- **Критерии готовности:**
  - [ ] При mute второй клиент перестаёт слышать (проверка по `inbound-rtp.audioLevel`/на слух) и видит иконку mute у первого.
  - [ ] Deafen глушит всех локально, не меняя статус mute; состояние переживает реконнект.
- **Оценка:** 1,0 д.
- **Зависимости:** C-16
- **Риски/примечания:** `track.enabled=false` прекращает передачу пакетов, но не отключает захват микрофона (индикатор ОС может гореть) — допустимо; для полного отключения можно `replaceTrack(null)`/`track.stop()`, но это усложняет возврат — оставить на потом.

#### C-18 — Push-to-talk и голосовая активация (VAD)
- **Цель:** три режима микрофона: «открытый», PTT (удержание клавиши), VAD (по уровню речи).
- **Шаги:**
  1. `store/settingsStore.ts`: `micMode: 'open' | 'ptt' | 'vad'`, `pttKey` (по умолчанию `Space` или `V`), `vadThresholdDb` (−45), `vadHoldMs` (300); сохранение в `localStorage` (`golos.settings.v1`).
  2. `src/voice/ptt.ts`: `keydown` (игнорировать `event.repeat`, `input/textarea/contenteditable`) → `pttActive=true`; `keyup`, `window.blur`, `visibilitychange(hidden)` → `pttActive=false` (защита от «залипшего» микрофона).
  3. `micEnabled` = f(режим, `selfMuted/selfDeafened`, `pttActive`, `vadSpeaking`); применение к `localTrack.enabled` и к `speaking` (C-19).
  4. VAD: `src/voice/vadWorklet.ts` — `AudioWorkletProcessor` `vad-processor` (фрейм 20 мс, RMS → `this.port.postMessage({db})`), подключение через `AudioWorkletNode` к источнику микрофона; в основном потоке — гистерезис: открытие при `db > порог`, закрытие при `db < порог − 5 дБ`, удержание `vadHoldMs`.
  5. Индикация режима на кнопке микрофона (иконка/подпись: «PTT: V», «VAD», «Открыт»); переключение режима в настройках.
- **Критерии готовности:**
  - [ ] В режиме PTT микрофон активен только при удержании (проверяется вторым клиентом и индикатором); отпускание при сворачивании окна выключает.
  - [ ] VAD включает/выключает микрофон на речи и тишине без «дребезга»; юнит-тесты на гистерезис.
- **Оценка:** 1,5 д.
- **Зависимости:** C-14, C-16
- **Риски/примечания:** `AudioWorklet` требует secure context (уже обеспечен) и загрузки модуля по URL (`new URL('./vadWorklet.ts', import.meta.url)` — Vite поддерживает). `Space` конфликтует с прокруткой/кнопками — `preventDefault` только когда PTT активен и фокус не в поле ввода.

#### C-19 — Индикация «говорит» и уровни громкости
- **Цель:** визуальная обратная связь «кто и насколько громко говорит».
- **Шаги:**
  1. `src/voice/audioLevels.ts`: `AnalyserNode` (`fftSize = 512`, `getFloatTimeDomainData`) → RMS → dBFS; опрос через `requestAnimationFrame` с троттлингом до 10 Гц.
  2. Локальный уровень — из того же источника, что VAD (не создавать второй `MediaStreamSource`); при `mute` индикатор гаснет.
  3. Удалённые уровни — по `MediaStream` каждого участника (или по `inbound-rtp.audioLevel` из stats — предпочтительнее, не требует AudioContext на каждый поток).
  4. `speaking` локально: при переходе через порог −45 дБ; отправка `state_update` только при изменении + keepalive каждые 5 с, пока активен.
  5. UI: подсветка рамки/аватара и полоска уровня у участника (`components/voice/SpeakingRing.tsx`).
- **Критерии готовности:**
  - [ ] При речи пользователя А у Б подсветка появляется < 300 мс и гаснет < 600 мс после тишины.
  - [ ] При mute индикатор гаснет у обоих; объём трафика `state_update` — не более 1 сообщения на изменение + keepalive.
- **Оценка:** 1,5 д.
- **Зависимости:** C-16
- **Риски/примечания:** не поднимать частоту обновления React-состояния выше 10 Гц (иначе лишние ре-рендеры); делить на «уровень» (ref/DOM) и «speaking» (store).

#### C-20 — Список участников голосового канала и статусы
- **Цель:** актуальный состав комнаты у каждого клиента.
- **Шаги:**
  1. `components/voice/ParticipantList.tsx`: источник — `voiceStore.participants` (из `joined.participants` + `participant_joined/left` + `state_update`).
  2. Отметки: «вы» (`id === peer_id/own user id`), mute, deaf, speaking, «подключается…» (участник есть, трек ещё не пришёл).
  3. При `participant_left` — удалить `<audio>` и освободить поток; при `participant_joined` — добавить запись без звука до `ontrack`.
  4. Счётчик участников у канала в дереве (если сервер отдаёт `participant_count`/события — иначе локальный для своего канала).
- **Критерии готовности:**
  - [ ] У двух клиентов список совпадает; вход/выход отражается ≤ 1 с; юнит-тесты редьюсера на последовательностях событий (включая `participant_left` до `ontrack`).
- **Оценка:** 1,0 д.
- **Зависимости:** C-13, C-16
- **Риски/примечания:** идентификаторы: `participant.id` — строка; не путать с числовым `user_id`; согласовать тип в C-07.

#### C-21 — Текстовый чат канала
- **Цель:** обмен сообщениями в канале в реальном времени.
- **Шаги:**
  1. `components/chat/ChatPanel.tsx`: поле ввода (Enter — отправить, Shift+Enter — перенос, лимит 2000 символов, пустое не отправлять), список сообщений (автор, время, текст).
  2. Отправка `{type:'chat', channel_id, text}` через WS; приём `chat` (фильтр по `channel_id`), сообщения других каналов — в счётчик непрочитанных.
  3. История: `GET /channels/{id}/messages/?limit=50` при входе в канал, догрузка `?before=`; склейка без дублей.
  4. Оптимистичный рендер своего сообщения + сверка с эхом сервера; при ошибке `error` — пометка «не отправлено» с повтором.
  5. Безопасность: только текстовые узлы (никакого `dangerouslySetInnerHTML`), автоскролл внизу при новых сообщениях, если пользователь не пролистал вверх.
- **Критерии готовности:**
  - [ ] Два браузера обмениваются сообщениями; история подгружается; строка `<img src=x onerror=alert(1)>` отображается как текст.
- **Оценка:** 1,0 д.
- **Зависимости:** C-13, C-15
- **Риски/примечания:** если чат в MVP идёт только для голосового канала — не страшно, фильтр по `channel_id`. Пагинация уточняется в C-07 п.8.

#### C-22 — Настройки аудио: устройства, громкость, режим
- **Цель:** пользователь управляет тем, что слышит и как говорит.
- **Шаги:**
  1. `components/settings/AudioSettings.tsx`: список входов (`enumerateDevices().filter(kind==='audioinput')`), выбор → `getUserMedia({audio:{deviceId:{exact}}})` → `sender.replaceTrack(newTrack)` без пересоздания `RTCPeerConnection`; при ошибке — откат на прежнее устройство и toast.
  2. Выбор выхода: `HTMLMediaElement.setSinkId(deviceId)` с проверкой `'setSinkId' in HTMLMediaElement.prototype`; если не поддерживается — подсказка «выберите устройство вывода в ОС».
  3. Громкость: общий ползунок и на каждого участника (0–200 %, `audio.volume = Math.min(1, v)` + `GainNode` для >100 % — опционально); сохранение в `localStorage`.
  4. `localStorage`-ключ `golos.settings.v1`: `{ inputDeviceId, outputDeviceId, micMode, pttKey, vadThresholdDb, vadHoldMs, masterVolume, participantVolumes }`.
  5. Кнопка «Проверить микрофон» с индикатором уровня; обработка `devicechange` (исчезло устройство — переключиться на `default`).
- **Критерии готовности:**
  - [ ] Смена микрофона во время звонка: собеседник слышит новый микрофон, соединение не рвётся.
  - [ ] Громкость участника меняется на лету; настройки переживают перезагрузку.
- **Оценка:** 1,5 д.
- **Зависимости:** C-14, C-16
- **Риски/примечания:** `deviceId` до разрешения — пустые; запрашивать список после `getUserMedia`. `setSinkId` в Firefox может отсутствовать — не считать ошибкой.

#### C-23 — Состояние сети и качества связи (`getStats`)
- **Цель:** видеть задержку, потери, битрейт и качество соединения.
- **Шаги:**
  1. `src/voice/stats.ts`: раз в 2 с `pc.getStats()` → разбор:
     - исходящий: `outbound-rtp` (`kind === 'audio'`): `bytesSent`, `packetsSent`, `audioLevel`, `retransmittedPacketsSent` → битрейт (разность за интервал);
     - входящие: `inbound-rtp`: `bytesReceived`, `packetsLost`, `jitter`, `audioLevel`, `totalAudioEnergy`, `jitterBufferDelay`, `jitterBufferEmittedCount` (средняя задержка буфера = `jitterBufferDelay / jitterBufferEmittedCount`);
     - `candidate-pair` (`state === 'succeeded'`/`nominated`): `currentRoundTripTime`;
     - `remote-inbound-rtp`: `roundTripTime`, `fractionLost`.
  2. Классификация `quality = good | warning | bad` (RTT < 150 мс, потери < 2 %, jitter < 30 мс → good; RTT > 400 мс или потери > 8 % → bad).
  3. UI: статус-бар — значок качества, RTT, потери %, битрейт; вкладка «Диагностика» — сырые значения, `connectionState`, `iceCandidatePair`, кнопка «Скопировать отчёт».
  4. Чистые функции расчёта вынесены в `statsMath.ts` с юнит-тестами на фикстурах getStats.
- **Критерии готовности:**
  - [ ] Значения обновляются в реальном времени; при отключении сети качество → bad; расчёты покрыты тестами.
- **Оценка:** 1,0 д.
- **Зависимости:** C-16
- **Риски/примечания:** формат `getStats` различается между браузерами — проверять `type` и `kind`, не полагаться на порядок записей; для LAN RTT обычно < 5 мс.

#### C-24 — Переподключение и отказоустойчивость
- **Цель:** переживать обрывы сети, перезапуск сервера и смену сети без перезагрузки страницы.
- **Шаги:**
  1. Единый конечный автомат сессии в `VoiceEngine` (`generation`-счётчик): любое устаревшее событие/промис отбрасывается.
  2. WS `close` (кроме 4003 и нашего `leave`) → backoff (C-15) → после открытия: `refreshTokens()` при необходимости → новый `voice_token` через REST → `join` → пересоздание `RTCPeerConnection` (проще и надёжнее ICE restart).
  3. `pc.connectionState` `failed` / `disconnected` дольше 5 с → `pc.restartIce()` (если `iceRestart` поддерживается) или пересоздание соединения; счётчик попыток, чтобы не зациклиться (max 5 → показать ошибку с кнопкой «Повторить»).
  4. `visibilitychange`: при возврате на вкладку/из фона (мобильные) — проверка `pc.connectionState`, при `failed` — переподключение.
  5. Сохранение `muted/deafened` и повторная отправка `state_update` после `joined`; баннер «Соединение потеряно. Переподключаемся… (попытка N)».
- **Критерии готовности:**
  - [ ] Выключение Wi‑Fi на 10 с → связь восстанавливается ≤ 15 с без перезагрузки страницы, звук возвращается.
  - [ ] Остановка сервера → баннер «нет соединения», после запуска — автоматический возврат в канал.
  - [ ] Юнит-тесты на конечный автомат (двойной join, устаревший ответ, исчерпание попыток).
- **Оценка:** 1,5 д.
- **Зависимости:** C-15, C-16
- **Риски/примечания:** «гонки» при быстрых реконнектах; при 4003 (бан) не ретраить. `voice_token` может истечь за время простоя — всегда запрашивать новый.

#### C-25 — Обработка ошибок и UX-состояния
- **Цель:** ни один сбой не приводит к «белому экрану» или непонятному сообщению.
- **Шаги:**
  1. `components/ui/ErrorBoundary.tsx` (сообщение + «Перезагрузить»); `ToastProvider` (ошибки API/WS/медиа, автоскрытие 6 с, «Повторить» для сетевых).
  2. Маппинг кодов ошибок (REST `code` и WS `error.code`) → русские тексты: `invalid_token` → «Сессия истекла, войдите снова», `no_permission` → «Недостаточно прав», `banned` → «Вы забанены на сервере», `channel_full` → «Канал заполнен», `voice_token_expired`, `rate_limited` → «Слишком много попыток, подождите».
  3. Состояния экранов: загрузка (скелетон), «пусто», ошибка сети с повтором; `unhandledrejection` и `error` → в лог и toast.
  4. Статус-бар: WS (`подключено / переподключение…`), голос (`в канале / подключение… / ошибка`).
- **Критерии готовности:**
  - [ ] При отключённом сервере, 401, 403, 500 и отказе в микрофоне показываются понятные сообщения; сырых стеков нет.
- **Оценка:** 1,0 д.
- **Зависимости:** C-11, C-16
- **Риски/примечания:** коды ошибок — из C-07 п.8; неизвестный код показывать как есть с текстом «Ошибка сервера».

#### C-26 — Админ-панель: каналы, пользователи, баны, права, инвайты
- **Цель:** администрирование сервера из веб-клиента (по правам).
- **Шаги:**
  1. `pages/AdminPage.tsx` с разделами (вкладки) и проверкой прав из `me`/роли/`permissions`; без прав раздел не показывается, но сервер всё равно проверяет (UI — не защита).
  2. **Каналы:** список, создание (имя, тип, родитель, позиция), переименование, удаление, порядок (кнопки ↑/↓ или drag-and-drop).
  3. **Участники:** список членов сервера, назначение серверных групп/ролей, кик, мут.
  4. **Баны:** список, выдача (пользователь + причина + срок), снятие.
  5. **Инвайты:** создание (срок, максимум использований), отзыв, копирование ссылки.
  6. **Аудит:** журнал `audit-log` с пагинацией; **Права:** просмотр каталога и назначений роли; подтверждение опасных действий (удаление канала, бан) диалогом.
  7. После каждой операции — обновление `serverStore` и дерева каналов.
- **Критерии готовности:**
  - [ ] Все операции §4.1 доступны из UI; изменения видны второму клиенту после обновления (или сразу, если есть WS-события); при 403 — внятное сообщение.
- **Оценка:** 2,5 д.
- **Зависимости:** C-10, C-13
- **Риски/примечания:** самый объёмный экран; приоритет MVP: каналы, баны, инвайты, кик/мут; роли — во вторую очередь. Формат прав (имена `channel.create`, `client.ban`, …) — из `architecture.md` §5.

#### C-27 — Адаптивная вёрстка, шорткаты, доступность
- **Цель:** клиент пригоден на ноутбуке, планшете и телефоне (веб).
- **Шаги:**
  1. Брейкпоинты: ≥ 1024 px — три колонки; 768–1023 px — две; < 768 px — одна, панели по кнопке (дерево/участники — выдвижные).
  2. Шорткаты: `M` mute, `D` deaf, удержание PTT-клавиши, `Esc` — закрыть модалку; окно «Горячие клавиши» (`?`).
  3. Доступность: `aria-label` у иконочных кнопок, `aria-live="polite"` для списка участников и чата, видимый фокус, контраст ≥ 4.5:1, навигация Tab, `role="dialog"` и фокус-ловушка в модалках.
  4. Проверка по чек-листу WCAG AA (вручную) и на разрешениях 360×640, 768×1024, 1440×900.
- **Критерии готовности:**
  - [ ] Все действия доступны с клавиатуры; на 360×640 нет горизонтального переполнения; чек-лист доступности заполнен.
- **Оценка:** 1,0 д.
- **Зависимости:** C-16, C-21
- **Риски/примечания:** не тратить на «дизайн ради дизайна» — простая тёмная тема по умолчанию.

#### C-28 — Юнит-тесты логики веб-клиента
- **Цель:** защитить критическую логику от регрессий.
- **Шаги:**
  1. Настроить покрытие: `vitest run --coverage` (`@vitest/coverage-v8`).
  2. Тесты: `messages` (type guards, неизвестный тип), `SignalingClient` (fake WebSocket: backoff, очередь, 4001/4003, таймаут heartbeat), `vad` (гистерезис, hold), `ptt` (keydown/keyup/blur/`repeat`/фокус в input), `voiceStore` (mute/deafen/участники), `statsMath` (фикстуры getStats), `api/client` (401 → refresh → retry, повторный 401 → logout).
  3. Моки: `navigator.mediaDevices`, `RTCPeerConnection`, `AudioContext`/`AudioWorkletNode` — классы-заглушки в `tests/unit/mocks/`.
  4. Цель покрытия: ≥ 70 % строк в `src/signaling`, `src/voice`, `src/store`, `src/api`.
- **Критерии готовности:**
  - [ ] `npm run test` зелёный, порог покрытия выполняется; тесты не требуют браузера и сети.
- **Оценка:** 1,5 д.
- **Зависимости:** C-16, C-18, C-24
- **Риски/примечания:** не гнаться за 100 % UI-компонентов — приоритет логике.

#### C-29 — Автотест приёмки MVP «два браузера слышат друг друга»
- **Цель:** воспроизводимый автоматический прогон главного критерия MVP + протокол замера задержки.
- **Шаги:**
  1. `npm i -D @playwright/test`, `npx playwright install chromium`; `playwright.config.ts` с `use.launchOptions.args`: `--use-fake-ui-for-media-stream`, `--use-fake-device-for-media-stream`, `--use-file-for-fake-audio-capture=tests/fixtures/tone.wav` (сгенерировать тон 440 Гц 5 с скриптом на Python), `--autoplay-policy=no-user-gesture-required`.
  2. Сценарий `tests/e2e/two-browsers.spec.ts`: два `browser.newContext()` → регистрация/вход двух пользователей (или заранее созданные) → вход обоих в один голосовой канал → ожидание у обоих `participant_joined`/второго участника в списке → через `page.evaluate` получить из `window.__golosDebug` (экспортируется в dev/test) `getStats`: наличие `inbound-rtp` с `bytesReceived > 0` и `totalAudioEnergy > 0` у обоих; затем `leave` → у второго участник исчез.
  3. Замер: RTT `candidate-pair.currentRoundTripTime`, средняя задержка `jitterBufferDelay/jitterBufferEmittedCount`; субъективный замер задержки «рот → ухо» (эхо-тест на двух устройствах с таймером/метрономом) — сделать 3 замера, записать.
  4. Ручной чек-лист `docs/mvp-acceptance.md` (дублирует автоматику + то, что не проверить без реального звука).
- **Критерии готовности:**
  - [ ] `npx playwright test` зелёный против локального стенда (реальный SFU Агента 1); в отчёте — дата, версии, RTT, задержка буфера, субъективная оценка < 500 мс в LAN.
- **Оценка:** 1,5 д.
- **Зависимости:** C-16, C-23
- **Риски/примечания:** fake-аудио не даёт «слышимости» — проверяем энергетику/байты; Playwright не гарантирует WebRTC-обмен между контекстами при блокировках — использовать Chromium. Если сервер ещё не отвечает — сначала прогнать против mock-стенда (C-15).

#### C-30 — Сборка и поставка веб-клиента
- **Цель:** готовый `web/dist`, который раздаётся сервером/nginx и встраивается в ПК- и Android-обёртки.
- **Шаги:**
  1. `npm run build` → `web/dist`; в `vite.config.ts` задать `base: './'` (или конфигурируемый) для встраивания; sourcemap выключить в production.
  2. Договориться с Агентом 1 о раздаче: Django (`STATICFILES_DIRS`/`TemplateView` + `try_files`) или nginx `root web/dist; try_files $uri /index.html;`; SPA-fallback обязателен.
  3. Проверить, что `VITE_API_BASE=/api/v1` и WS-URL корректны при открытии с другого origin (CORS из C-07 п.9).
  4. `scripts/build-web.ps1`: `npm ci; npm run lint; npm run typecheck; npm test; npm run build` + вывод размера бандла.
  5. Smoke: `npm run preview -- --host` → вход, канал, голос; зафиксировать размер JS gzip.
- **Критерии готовности:**
  - [ ] Production-сборка проходит сценарий голоса; размер JS gzip зафиксирован (ориентир ≤ 300 КБ); скрипт сборки отрабатывает с нуля.
- **Оценка:** 1,0 д.
- **Зависимости:** C-16, C-25
- **Риски/примечания:** `/api` и `/ws` должны идти на тот же origin, что и страница (или через прокси), иначе CORS/WS-ограничения; запомнить это для PyQt-обёртки (C-43).

### Фаза 2 — Android-приложение (C-31 … C-41, 16,25 д.)

#### C-31 — ADR-002: подход к Android-клиенту (WebView-обёртка vs нативный WebRTC)
- **Цель:** выбрать основной путь и не потратить время на тупиковый вариант.
- **Шаги:**
  1. Сравнить: (A) **WebView-обёртка** над `web/dist`: 1–2 дня, весь UI готов, но фоновое удержание микрофона, PTT с экрана блокировки, аудиорежим и Bluetooth-маршрутизация ограничены политикой WebView/Chrome; зависимость от версии системного WebView. (B) **Нативный** Kotlin + Compose + WebRTC SDK: полный контроль (`AudioDeviceModule`, `AudioManager`, foreground service, Bluetooth SCO), дороже (≈ 12–14 д.). (C) Гибрид: (A) как быстрый демо-стенд для проверки сервера с телефона, (B) — продукт.
  2. Рекомендовать **(C): WebView — для внутренних сборок и быстрой проверки контракта, нативный — целевое приложение**.
  3. Проверить ограничения: minSdk 26 (Android 8.0) — WebRTC SDK и Compose; targetSdk 35 — требования Android 14/15 к foreground service.
  4. Записать `docs/adr/ADR-002-android.md`.
- **Критерии готовности:**
  - [ ] ADR-002 с решением, обоснованием, последствиями (в т.ч. «WebView-сборка не является продуктом»).
- **Оценка:** 0,25 д.
- **Зависимости:** C-04, C-16
- **Риски/примечания:** для WebView нужен готовый `web/dist`; если к этому моменту веб-клиент не готов — начать с нативного каркаса (C-32), WebView-стенд делать после C-30.

#### C-32 — Каркас Android-проекта
- **Цель:** собираемый Compose-проект с единым каталогом версий.
- **Шаги:**
  1. Android Studio → New Project → Empty Activity (Compose), package `com.golos.client`, minSdk 26, compileSdk/targetSdk 35, Kotlin 2.x, AGP 8.x, Gradle wrapper.
  2. `gradle/libs.versions.toml`: Compose BOM, `androidx.navigation:navigation-compose`, `lifecycle-viewmodel-compose`, OkHttp, Retrofit + `kotlinx-serialization-json`, DataStore, `androidx.security:security-crypto`, `androidx.webkit`, `androidx.core:core-ktx`, `org.jetbrains.kotlinx:kotlinx-coroutines-android`, WebRTC-зависимость (в C-36).
  3. Структура пакетов из §2; тема Material 3 (тёмная по умолчанию).
  4. `./gradlew.bat assembleDebug` и `installDebug` на эмулятор.
  5. Проверка `local.properties` в `.gitignore` (уже есть).
- **Критерии готовности:**
  - [ ] `gradlew.bat assembleDebug` и `installDebug` проходят; пустое приложение запускается на эмуляторе и на устройстве; `gradlew.bat testDebugUnitTest` запускается.
- **Оценка:** 1,0 д.
- **Зависимости:** C-04, C-31
- **Риски/примечания:** первая загрузка Gradle тянет ~1 ГБ; при корпоративном прокси — `gradle.properties` с прокси или зеркало Maven. Не коммитить `local.properties`.

#### C-33 — WebView-обёртка (быстрый стенд для проверки сервера с телефона)
- **Цель:** APK, загружающий локальный `web/dist` и работающий с голосом (при удалённом `https`-сервере — отдельная настройка URL).
- **Шаги:**
  1. Gradle-задача копирования `web/dist` → `app/src/main/assets/web/` перед сборкой.
  2. `WebViewAssetLoader` (`androidx.webkit`) отдаёт ассеты по `https://appassets.androidplatform.net/assets/web/index.html` — это secure origin, `getUserMedia` разрешён; `assetLoader.shouldInterceptRequest(url)` в `WebViewClient.shouldInterceptRequest`.
  3. `WebView.settings`: `javaScriptEnabled = true`, `domStorageEnabled = true`, `mediaPlaybackRequiresUserGesture = false`, `allowFileAccess = false`.
  4. `WebChromeClient.onPermissionRequest(request)`: проверить/запросить `RECORD_AUDIO` через `ActivityCompat.requestPermissions`, затем `request.grant(request.resources)`. В манифесте: `INTERNET`, `RECORD_AUDIO`, опционально `MODIFY_AUDIO_SETTINGS`.
  5. Настройка адреса сервера (поле входа) → `window.__golosConfig = { apiBase, wsBase }`; `setWebContentsDebuggingEnabled(true)` только в debug.
  6. Обработка кнопки «Назад» (навигация WebView), `keepScreenOn` в голосовом канале; при release — minify и проверка, что ассеты на месте.
- **Критерии готовности:**
  - [ ] APK ставится, логин и голос работают в WebView на устройстве; в `chrome://inspect` виден WebView; при отказе в разрешении приложение не падает.
- **Оценка:** 1,5 д.
- **Зависимости:** C-30, C-32
- **Риски/примечания:** WebView должен доверять dev-сертификату LAN (пользовательский CA; на Android 7+ WebView его принимает, но проверять); старый системный WebView может не поддерживать часть API — фиксировать minSdk. Это стенд, не продукт (см. ADR-002).

#### C-34 — Нативный клиент: сеть, токены, экраны входа/серверов/каналов
- **Цель:** нативное приложение, повторяющее REST-часть веб-клиента.
- **Шаги:**
  1. `data/api/`: Retrofit-интерфейс `GolosApi` (все эндпоинты §4.1), DTO с `kotlinx.serialization`, `Json { ignoreUnknownKeys = true }`.
  2. `TokenStore`: DataStore + `EncryptedSharedPreferences` (или `androidx.security.crypto`); OkHttp `Authenticator` — refresh при 401 (один in-flight), при неудаче — выход на экран входа.
  3. Экраны Compose: `LoginScreen`, `RegisterScreen`, `ServersScreen` (список, создание, вход по инвайту), `ServerScreen` (дерево каналов, список участников, выбор канала).
  4. `ViewModel` + `StateFlow<UiState>` (loading/success/error), навигация `navigation-compose`, обработка ошибок по кодам.
  5. Debug: `network_security_config.xml` с user CA (C-06).
- **Критерии готовности:**
  - [ ] Приложение логинится, показывает каналы и участников; токен переживает перезапуск; release-запросы к серверу с валидным сертификатом проходят.
- **Оценка:** 2,0 д.
- **Зависимости:** C-32, C-07
- **Риски/примечания:** админ-функции на Android в MVP не обязательны (только просмотр); не тащить Hilt — ручной DI/singleton в `AppContainer`.

#### C-35 — Нативный сигналинг (OkHttp WebSocket)
- **Цель:** типизированный WS-клиент с реконнектом, семантически совпадающий с вебом.
- **Шаги:**
  1. `signaling/Messages.kt`: `@Serializable sealed interface ServerMessage` с `@JsonClassDiscriminator("type")` (или ручной разбор `JsonObject` по `type` с игнорированием неизвестных) — все типы §4.2; исходящие — `ClientMessage`.
  2. `SignalingClient`: `OkHttpClient.newWebSocket(wsUrl, listener)`, `StateFlow<ConnState>`, `send(msg)` (буфер при переподключении), `onMessage` → `SharedFlow<ServerMessage>`.
  3. Heartbeat: OkHttp `pingInterval(25, SECONDS)` (если сервер отвечает на pong) + таймаут 30 с на отсутствие входящих.
  4. Reconnect: корутина с backoff 0,5→15 с, refresh токена при 4001, отсутствие ретрая при 4003.
- **Критерии готовности:**
  - [ ] JVM-юнит-тесты: парсинг каждого типа сообщений (включая неизвестный), backoff; на устройстве `join` → `joined` с реальным сервером.
- **Оценка:** 1,5 д.
- **Зависимости:** C-34
- **Риски/примечания:** `kotlinx.serialization` и sealed-иерархия по `type` требуют точного совпадения имён; при сомнениях — ручной парсер (надёжнее и проще в отладке).

#### C-36 — Нативный WebRTC: приём и передача аудио
- **Цель:** два Android-устройства (или Android ↔ веб) слышат друг друга.
- **Шаги:**
  1. Зависимость WebRTC: в `libs.versions.toml` добавить `io.github.webrtc-sdk:android:<версия>` (поддерживаемый форк, Maven Central) **или** `org.webrtc:google-webrtc:1.0.32006` (последний официальный релиз, давно не обновляется) — на старте задачи проверить актуальные координаты/версию в Maven Central и зафиксировать выбор в ADR-002; `abiFilters += listOf("arm64-v8a", "armeabi-v7a")` (эмулятор — добавить `x86_64` в debug).
  2. `PeerConnectionFactory.initialize(InitializationOptions(context, null, ...))`; `DefaultAudioDeviceModule` (или `JavaAudioDeviceModule.builder(context).setUseHardwareAcousticEchoCanceler(true).setUseHardwareNoiseSuppressor(true).createAudioDeviceModule()` — проверить поддержку на устройстве).
  3. Локальный трек: `factory.createAudioSource(MediaConstraints().apply { mandatory.add(KeyValuePair("echoCancellation", "true")); … noiseSuppression, autoGainControl })`, `factory.createAudioTrack("audio0", source)`, `localStream.addTrack(track)`.
  4. `PeerConnection.RTCConfiguration(iceServers).apply { sdpSemantics = SDP_SEMANTICS_UNIFIED_PLAN }`; `addTrack(track, listOf(localStream))`; `createOffer` → `setLocalDescription` → отправка `offer`; приём `answer` → `setRemoteDescription`; `onIceCandidate` → `{type:'ice', candidate}`; входящие `ice` → `addIceCandidate(IceCandidate(sdpMid, sdpMLineIndex, candidate))`.
  5. `onTrack` → `RemoteAudioTrack` → `setEnabled(true)`, `setAudioPlayout(true)` (в `onTrack` важно вызвать `track.setEnabled(true)` и сохранить ссылку); renegotiation: `onOffer` от SFU → `setRemoteDescription(offer)` → `createAnswer` → `setLocalDescription(answer)` → отправить `answer`; `onIceConnectionChange`/`onConnectionChange` → логи и реконнект.
  6. `leave`: `pc.close()`, `localStream.dispose()`, `factory.dispose()` (осторожно с порядком).
- **Критерии готовности:**
  - [ ] Два Android-устройства (или Android + браузер) в одной комнате слышат друг друга; `RTCStatsCollector`/`getStats` показывает `bytesSent > 0`, `bytesReceived > 0`; при отключении участника его трек исчезает.
- **Оценка:** 2,5 д.
- **Зависимости:** C-32, C-35
- **Риски/примечания:** проверить 16 КБ page size (Android 15) для нативных библиотек; при падении на конкретном устройстве — попробовать другую сборку SDK; эмулятор с хост-микрофоном нестабилен — приёмка на железе (C-41). Не блокировать шаги: сначала WebView-стенд (C-33) доказывает работоспособность сервера, затем нативный стек.

#### C-37 — Аудиорежим, фокус и маршрутизация (динамик/наушники/Bluetooth)
- **Цель:** звук идёт туда, куда ожидает пользователь, и не конфликтует с другими приложениями.
- **Шаги:**
  1. `AudioRouteManager`: `AudioManager.mode = MODE_IN_COMMUNICATION` (для Bluetooth — `MODE_IN_CALL` при SCO), `AudioAttributes` (`USAGE_VOICE_COMMUNICATION`, `CONTENT_TYPE_SPEECH`), `requestAudioFocus` (`AUDIOFOCUS_GAIN_TRANSIENT_EXCLUSIVE`), `abandonAudioFocus` при выходе.
  2. API 31+: `setCommunicationDevice(device)` для `TYPE_BUILTIN_SPEAKER` / `TYPE_WIRED_HEADSET` / `TYPE_BLUETOOTH_SCO`; API 26–30: `isSpeakerphoneOn`, `startBluetoothSco()/stopBluetoothSco()`.
  3. Подписка `AudioDeviceCallback` — авто-переключение при подключении/отключении гарнитуры; кнопка выбора маршрута в UI.
  4. Манифест: `MODIFY_AUDIO_SETTINGS`; runtime `BLUETOOTH_CONNECT` (API 31+), `BLUETOOTH` с `maxSdkVersion="30"`.
  5. Обработка потери аудиофокуса (входящий звонок): пауза или mute микрофона, восстановление после `AUDIOFOCUS_GAIN`.
- **Критерии готовности:**
  - [ ] При подключённой гарнитуре звук идёт в неё; кнопка «Динамик» переключает; Bluetooth-гарнитура работает (или задокументировано ограничение); при входящем звонке поведение предсказуемо.
- **Оценка:** 1,5 д.
- **Зависимости:** C-36
- **Риски/примечания:** Bluetooth SCO нестабилен на части прошивок — фоллбек на динамик; WebRTC `WebRtcAudioManager` сам управляет частью состояния — не конфликтовать (проверять после инициализации `PeerConnectionFactory`).

#### C-38 — Foreground service: связь в фоне и на заблокированном экране
- **Цель:** разговор не прерывается при сворачивании приложения и выключении экрана.
- **Шаги:**
  1. `voice/VoiceService : Service` (или `LifecycleService`), `android:foregroundServiceType="microphone"`, `android:exported="false"`; `VoiceEngine` — синглтон, привязанный к сервису, чтобы сессия жила вне Activity.
  2. Манифест: `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MICROPHONE`, `RECORD_AUDIO`, `POST_NOTIFICATIONS` (runtime, API 33+), `WAKE_LOCK`. `startForeground(id, notification)` с `NotificationChannel` важности LOW: «Вы в голосовом канале», действия «Mute» и «Отключиться» (`PendingIntent`).
  3. Запуск сервиса только из foreground-Activity (ограничение Android 12+), остановка при выходе из канала и в `onDestroy`.
  4. `PARTIAL_WAKE_LOCK` (и опционально `WifiLock`) на время звонка; снятие при выходе.
  5. `onTaskRemoved`: опция «оставаться в канале» (по умолчанию true, пока сервис запущен).
  6. Проверка на Android 13/14/15: 5 минут экран выключен — связь есть; уведомление отображается; действия работают.
- **Критерии готовности:**
  - [ ] Свёрнутое приложение / погашенный экран — разговор не прерывается ≥ 5 мин; кнопки уведомления работают; без разрешений приложение не падает, а показывает объяснение.
- **Оценка:** 1,5 д.
- **Зависимости:** C-36
- **Риски/примечания:** агрессивное энергосбережение OEM (Xiaomi/Huawei/Samsung) убивает сервис — задокументировать в FAQ (C-53) и добавить запрос игнорирования оптимизации батареи. Требования Play Store не важны (self-hosted APK), но политику разрешений соблюдать.

#### C-39 — UI голосового канала: участники, PTT, mute/deaf, чат, настройки
- **Цель:** полноценный экран разговора на Compose.
- **Шаги:**
  1. `ui/voice/VoiceScreen.kt`: список участников (инициалы-аватары, индикация speaking/mute/deaf), счётчик, длительность звонка, качество (из `RTCStats`).
  2. Нижняя панель: `mute`, `deaf`, «Отключиться», переключатель маршрута; отправка `state_update`.
  3. PTT: большая кнопка (или область) с `pointerInput` + `detectTapGestures(onPress = { micOn(); tryAwaitRelease(); micOff() })` — также обрабатывать отмену жеста и сворачивание; режим PTT/VAD/«открыт» в настройках. VAD на Android: для MVP — «открыт» и PTT; VAD — по `audioLevel` из WebRTC stats (порог + гистерезис) как опция.
  4. Чат канала: `LazyColumn` сообщений, поле ввода, история по REST; отправка `chat` по WS.
  5. Настройки: адрес сервера, режим микрофона, устройство вывода, «оставаться в фоне»; сохранение в DataStore.
  6. Поворот экрана/смена конфигурации не рвёт звонок (состояние в сервисе/ViewModel).
- **Критерии готовности:**
  - [ ] Сценарий «вход → канал → PTT → чат → выход» проходит на устройстве; собеседник слышит только при удержании PTT; поворот экрана не рвёт звонок.
- **Оценка:** 2,0 д.
- **Зависимости:** C-35, C-36, C-37, C-38
- **Риски/примечания:** не дублировать логику в UI — всё состояние в `VoiceEngine`/`VoiceService`; Compose-превью без сервиса делать через интерфейсы.

#### C-40 — Сборка, подпись и релиз APK
- **Цель:** воспроизводимый release-артефакт, готовый к установке.
- **Шаги:**
  1. Сгенерировать keystore: `keytool -genkeypair -v -keystore golos-release.jks -alias golos -keyalg RSA -keysize 2048 -validity 10000`; хранить вне репозитория, для CI — base64 в GitHub Secrets (`ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`).
  2. `app/build.gradle.kts`: `signingConfigs { create("release") { … из keystore.properties или переменных среды } }`, `buildTypes.release { isMinifyEnabled = true; isShrinkResources = true; proguardFiles(...) }`.
  3. ProGuard-правила: сохранить `org.webrtc.**`, `kotlinx.serialization` (`@Serializable`-классы), Retrofit-интерфейсы, DTO.
  4. `versionCode`/`versionName` — из `gradle.properties`/каталога версий (общий скрипт C-52).
  5. `./gradlew.bat assembleRelease bundleRelease`; `apksigner verify --print-certs app-release.apk`; установка на чистое устройство и прогон сценария голоса.
- **Критерии готовности:**
  - [ ] Подписанный `app-release.apk` устанавливается на чистое устройство и проходит сценарий голоса; R8 не ломает WebRTC/сериализацию; ключ и пароли не в git; размер APK зафиксирован.
- **Оценка:** 1,0 д.
- **Зависимости:** C-39
- **Риски/примечания:** после R8 частые ошибки — `NoSuchFieldError`/`ClassNotFoundException`; проверять на release-сборке после каждого изменения proguard. `assembleDebug` для CI — в C-51.

#### C-41 — Приёмка Android
- **Цель:** подтвердить качество на реальных устройствах и зафиксировать ограничения.
- **Шаги:**
  1. Устройства: минимум два физических (разные вендоры/версии, одно Android 14+) + эмулятор.
  2. Сценарии: вход/канал; голос Android↔Android и Android↔веб; mute/deaf/PTT; фон 5 мин и экран блокировки; гарнитура/Bluetooth; переключение Wi‑Fi↔LTE; потеря сети 10 с → восстановление; ошибка сервера/бан; чат.
  3. Замеры: RTT из stats, субъективная задержка, расход батареи за 15 мин.
  4. Оформить `docs/android-acceptance.md`: таблица устройство×сценарий, результат, дефекты; завести issues на дефекты.
- **Критерии готовности:**
  - [ ] Документ с результатами по каждому сценарию и устройству; блокирующих дефектов нет; известные ограничения перечислены.
- **Оценка:** 1,5 д.
- **Зависимости:** C-40 (и C-33 для сравнения WebView-стенда)
- **Риски/примечания:** нет второго устройства — использовать Android↔веб и эмулятор как второй собеседник; Bluetooth-тесты — при наличии гарнитуры.

### Фаза 3 — ПК-приложение (C-42 … C-50, 11,25 д.)

#### C-42 — ADR-003: архитектура ПК-приложения
- **Цель:** зафиксировать PyQt6 + QWebEngineView как основной вариант.
- **Шаги:**
  1. Сравнить: (A) **PyQt6 + QWebEngineView** — обёртка над `web/dist`: Python уже есть, Node в рантайме не нужен, внутри полноценный Chromium (WebRTC, getUserMedia) — проверено; минусы: размер дистрибутива (~200–400 МБ), свои Chromium-флаги, горячие клавиши и трей — на Python. (B) **Tauri** — меньше размер, но нужны Node/Rust и системный WebView2 (Edge) на Windows; (C) **Electron** — большой и требует Node; (D) **нативный PyQt6 (QML) + aiortc** в Python — полный контроль, но свой медиастек/микшер и дорого (от 10+ д.), рассматривать позже.
  2. Рекомендовать (A); (B) — как перспектива после MVP; (D) — только если понадобится нативный захват.
  3. Указать ограничения: загрузка UI либо с сервера (URL), либо локально через защищённую схему `app://` (см. C-43); Python для сборки — 3.12 (не 3.14: проверить поддержку PyQt6/PyInstaller, при отсутствии колёс — 3.12).
  4. Записать `docs/adr/ADR-003-desktop.md`.
- **Критерии готовности:**
  - [ ] ADR-003 с решением и последствиями.
- **Оценка:** 0,25 д.
- **Зависимости:** C-16, C-30
- **Риски/примечания:** если PyQt6-WebEngine не ставится на Python 3.14 — использовать venv с Python 3.12 (`py -3.12 -m venv desktop/.venv`).

#### C-43 — Каркас PyQt6 + QWebEngineView: окно, загрузка UI, разрешение микрофона
- **Цель:** нативное окно, в котором веб-клиент работает полностью, включая микрофон и сохранение сессии.
- **Шаги:**
  1. `py -3.12 -m venv desktop/.venv`; `pip install PyQt6==6.* PyQt6-WebEngine==6.*`; зафиксировать точные версии в `desktop/requirements.txt`.
  2. `golos_desktop/app.py`: `QApplication` (`setApplicationName("Golos")`, `setOrganizationName("Golos")`), `QMainWindow` + `QWebEngineView`, `QWebEngineProfile` persistent (cookies/localStorage в `%APPDATA%/Golos/webprofile`), `setPersistentStoragePath`/`setCachePath`.
  3. **Загрузка UI:** вариант 1 (рекомендуемый, если веб раздаётся сервером) — `view.load(QUrl(server_url))`; вариант 2 (офлайн/локальный `web/dist`) — зарегистрировать до `QApplication` схему `app` как безопасную (`QWebEngineUrlScheme`: `setSyntax(HostAndPort)`, `setFlags(SecureScheme | LocalAccessAllowed | CorsEnabled)`), обработчик `QWebEngineUrlSchemeHandler` отдаёт файлы из `web/dist` с MIME-типами (html/js/css/svg/png/woff2); `file://` **не** использовать — не secure context, `getUserMedia` не работает.
  4. Разрешение микрофона: `QWebEnginePage.featurePermissionRequested(origin, feature)` → для `WebEnginePage.Feature.MediaAudioCapture` вызвать `setFeaturePermission(origin, feature, PermissionGrantedByUser)` (в Qt ≥ 6.8 — сигнал `permissionRequested(QWebEnginePermission)`; проверить API своей версии); отдельная страница-настройка/пункт меню «Проверить микрофон».
  5. `QWebEngineSettings`: `JavascriptEnabled`, `LocalStorageEnabled`, `PlaybackRequiresUserGesture = false` (если атрибут доступен в версии Qt; иначе — пользовательский жест в UI).
  6. `bridge.py`: `QWebChannel` с объектом `golosBridge` (методы `getAppVersion()`, `notifyState(...)`, `onPtt(bool)`), JS-обёртка `window.golosBridge` в веб-клиенте (C-30/C-43) — для трея и хоткеев.
- **Критерии готовности:**
  - [ ] Окно открывает веб-клиент; логин сохраняется между запусками; `getUserMedia` возвращает поток, звонок ПК↔браузер слышен; на чистой машине без Python (после C-47) работает так же.
- **Оценка:** 2,0 д.
- **Зависимости:** C-30, C-42, C-06
- **Риски/примечания:** Qt WebEngine требует MSVC runtime (обычно уже установлен); если микрофон «молчит» — проверить `featurePermissionRequested`, затем Параметры Windows → Конфиденциальность → Микрофон → «Разрешить классическим приложениям»; `QTWEBENGINE_CHROMIUM_FLAGS=--autoplay-policy=no-user-gesture-required` при необходимости.

#### C-44 — Системный трей и сворачивание
- **Цель:** приложение живёт в трее, разговор продолжается при скрытом окне.
- **Шаги:**
  1. `tray.py`: `QSystemTrayIcon` с `assets/icon.ico`; меню: «Открыть», «Mute» (checkable), «Deafen» (checkable), «Покинуть канал», «Выход».
  2. `closeEvent`: если включено «сворачивать в трей» (и/или идёт разговор) — `event.ignore(); self.hide()`; при первом сворачивании — `showMessage("Golos работает в трее", …)`; `app.setQuitOnLastWindowClosed(False)`.
  3. Двойной клик по иконке — показать/скрыть окно; клик по уведомлению — показать окно.
  4. Синхронизация состояния: JS → Python — `golosBridge.notifyState({muted, deafened, inChannel, speaking, pttEnabled})`; Python → JS — пункты трея вызывают `page.runJavaScript("window.golosTray && window.golosTray.toggleMute()")`.
  5. Корректный выход: `leave`, `view.page().deleteLater()`, `QApplication.quit()`, убедиться, что `QtWebEngineProcess.exe` не остаётся.
- **Критерии готовности:**
  - [ ] Окно сворачивается в трей, звонок продолжается; меню трея управляет mute/deaf; выход из меню завершает процесс полностью.
- **Оценка:** 1,0 д.
- **Зависимости:** C-43
- **Риски/примечания:** иконка должна быть в формате ICO с несколькими размерами (16/32/48); на Linux трей зависит от DE (AppIndicator) — задокументировать.

#### C-45 — Глобальные горячие клавиши PTT
- **Цель:** удержание клавиши в любом приложении (в свёрнутом окне) включает микрофон; отпускание — выключает.
- **Шаги:**
  1. Оценить варианты: `QShortcut` — только при фокусе окна; `pynput.keyboard.Listener` — глобальный хук (Windows — без прав администратора; Linux X11 — ок, Wayland — нет; macOS — нужно разрешение Accessibility); `keyboard` — на Linux требует root, не рекомендовать; `RegisterHotKey` (ctypes) — не даёт key-up, для PTT не подходит.
  2. Выбрать `pynput` (`pip install pynput`): `Listener(on_press, on_release)`, дедупликация по `vk`/`key` (игнорировать автоповтор), отслеживать **физическую клавишу** (`vk`), а не символ — чтобы не зависеть от раскладки; `suppress=False`.
  3. Поток pynput → Qt: `QObject` с `pyqtSignal(bool)`, `Qt.ConnectionType.QueuedConnection`; в слоте — `page.runJavaScript("window.golosTray && window.golosTray.ptt(true/false)")`.
  4. Управление: хук активен только когда включён режим PTT (состояние из JS) и (опционально) «работать в фоне»; настройка клавиши (по умолчанию, например, `Alt+Q` — не конфликтует с браузером и играми; конкретное значение настраивается) — запись следующего нажатия в UI, сохранение в `%APPDATA%/Golos/settings.json`.
  5. Фоллбек: если pynput не запустился (Wayland, нет прав) — `QShortcut` в пределах окна + предупреждение в UI.
- **Критерии готовности:**
  - [ ] В свёрнутом окне удержание клавиши включает микрофон (проверяется вторым клиентом), отпускание выключает; отпускание при переключении окна (Alt+Tab во время удержания) не «залипает» (обрабатывать потерю фокуса/`keyup` вне окна; при сомнении — сброс по таймауту 10 с); настройка сохраняется.
- **Оценка:** 1,5 д.
- **Зависимости:** C-43
- **Риски/примечания:** антивирусы/игры могут блокировать хук; в macOS — Accessibility; в Wayland глобальный хук невозможен — честно документировать. Один `Listener` на всё время жизни процесса (не создавать на каждое нажатие).

#### C-46 — Единственный экземпляр, автозапуск, настройки приложения
- **Цель:** приложение ведёт себя как обычная десктоп-программа.
- **Шаги:**
  1. `single_instance.py`: `QLockFile` (`%LOCALAPPDATA%/Golos/app.lock`) + `QLocalServer`/`QLocalSocket` — второй экземпляр пересылает «show» первому и выходит.
  2. Автозапуск Windows: `winreg` — `HKCU\Software\Microsoft\Windows\CurrentVersion\Run`, значение `Golos` = `"<путь>\Golos.exe" --minimized`; переключатель в меню трея/настройках; при обновлении пути (новая версия) — перезаписать.
  3. CLI-флаги: `--minimized` (старт в трей), `--server <url>` (предустановленный сервер), `--no-tray` (отладка).
  4. Настройки приложения `QSettings` INI (`%APPDATA%/Golos/settings.ini`): `autostart`, `closeToTray`, `pttEnabled`, `pttKey`, `serverUrl`.
  5. Linux: `~/.config/autostart/golos.desktop`; macOS: LaunchAgent — опционально (C-49).
- **Критерии готовности:**
  - [ ] Второй запуск не открывает второе окно, а показывает первое; автозапуск включается/выключается и проверяется после перезагрузки; `--minimized` стартует в трей.
- **Оценка:** 1,0 д.
- **Зависимости:** C-43
- **Риски/примечания:** `QLockFile` может остаться «залипшим» после аварийного завершения — `setStaleLockTime(0)` и корректная обработка `tryLock`.

#### C-47 — Сборка Windows: PyInstaller + установщик Inno Setup
- **Цель:** установщик, работающий на чистой Windows без Python и Node.
- **Шаги:**
  1. `packaging/golos.spec`: `Analysis(['golos_desktop/__main__.py'], datas=[('webdist','webdist'), ('assets','assets')], hiddenimports=['PyQt6.QtWebEngineCore','PyQt6.QtWebEngineWidgets','PyQt6.QtWebChannel', …])`, `collect_all('PyQt6')` при необходимости; `EXE(..., console=False, icon='assets/icon.ico', version='packaging/version_info.txt')`; `COLLECT(...)` — режим `onedir` (не `onefile`: QtWebEngine долго распаковывается).
  2. Собрать `web/dist` → `desktop/webdist/` (копирование скриптом перед сборкой; если UI грузится с сервера — можно не включать, но офлайн-старт лучше иметь).
  3. `pip install pyinstaller==6.*`; `pyinstaller packaging/golos.spec --noconfirm --distpath dist --workpath build`; проверить в `dist/Golos/`: `QtWebEngineProcess.exe`, `resources/*.pak`, `icudtl.dat`, `locales/`, `Qt6WebEngineCore.dll`.
  4. Тест на «чистой» ВМ/другом профиле Windows 10/11 x64 без Python: установка, запуск, логин, звонок ПК↔браузер.
  5. Inno Setup (`winget install JRSoftware.InnoSetup`): `packaging/installer.iss` — `AppName=Golos`, `DefaultDirName={autopf}\Golos`, `PrivilegesRequired=lowest` (per-user) или `admin` (по решению), `[Icons]` (меню «Пуск», рабочий стол — опционально), `[Run]` с `--minimized`, `[UninstallDelete]`, `OutputBaseFilename=Golos-Setup-{#Version}`, `ArchitecturesInstallIn64BitMode=x64compatible`; `scripts/build-desktop.ps1` (сборка web → pyinstaller → iscc).
  6. Подпись кода — опционально (сертификат); без неё SmartScreen покажет «Неизвестный издатель» — предупредить в документации.
- **Критерии готовности:**
  - [ ] `Golos-Setup-x.y.z.exe` устанавливается и запускается на чистой Windows без Python/Node; звонок работает; удаление чистое; размер и время установки зафиксированы.
- **Оценка:** 2,0 д.
- **Зависимости:** C-43, C-44, C-45, C-46
- **Риски/примечания:** размер 250–400 МБ — норма; ложные срабатывания антивирусов на неподписанный PyInstaller-exe — документировать; Python 3.14 может не поддерживаться PyInstaller/PyQt6 — использовать 3.12; `version_info.txt` должен соответствовать версии из C-52.

#### C-48 — Логи, диагностика и автообновление (опционально)
- **Цель:** можно понять, почему «не работает звук», и обновлять приложение без ручной переустановки.
- **Шаги:**
  1. `logging_setup.py`: `logging` в `%LOCALAPPDATA%/Golos/logs/app.log` (RotatingFileHandler 5×2 МБ), перехват `qInstallMessageHandler` (сообщения Qt → лог), уровень INFO; не писать аудиоданные.
  2. Меню трея → «Открыть папку логов», «Скопировать диагностику» (версия приложения, версия Qt, URL сервера, состояние).
  3. Автообновление: `GET <server>/downloads/desktop/latest.json` `{version, url, sha256, notes}` при старте (не чаще раза в сутки) → сравнение SemVer → скачивание в `%TEMP%` → проверка `sha256` → запуск `Golos-Setup-x.y.z.exe /SILENT /CLOSEAPPLICATIONS` → выход из приложения; Inno Setup — `/VERYSILENT` для полной тишины. Настройка `autoUpdate` (по умолчанию выкл. в MVP).
  4. Ручной пункт «Проверить обновления» (открывает страницу релизов, если автообновление не реализовано).
- **Критерии готовности:**
  - [ ] Лог пишется и ротируется; при сбое микрофона в логе есть запись с причиной; «Проверить обновления» работает; если автообновление не реализовано — явно отключено и отмечено в ADR/README.
- **Оценка:** 1,0 д.
- **Зависимости:** C-47
- **Риски/примечания:** автообновление без подписи — риск подмены; проверка sha256 обязательна, скачивание только по https; при неудаче — не запускать установщик.

#### C-49 — Сборки Linux/macOS (опционально, вне MVP-критерия)
- **Цель:** показать, что код переносим, и заложить CI-артефакты.
- **Шаги:**
  1. Linux: PyInstaller на Ubuntu 22.04/24.04; зафиксировать системные зависимости QtWebEngine (`libxkbcommon-x11-0`, `libnss3`, `libasound2t64`, `libgbm1`, `libxcb-cursor0` и др.); артефакт — `.tar.gz`/AppImage (по желанию); автозапуск — `~/.config/autostart` (уже в C-46).
  2. macOS: PyInstaller `--windowed` + `.app`; `Info.plist` с `NSMicrophoneUsageDescription`; ad-hoc подпись (`codesign --deep --force --sign -`), нотаризация невозможна без Apple Developer — документировать; pynput требует Accessibility.
  3. GitHub Actions матрица (C-51): сборка на `ubuntu-latest` и `macos-latest`, загрузка артефактов.
  4. Smoke: приложение стартует, окно открывается, (если есть GUI) вход выполняется.
- **Критерии готовности:**
  - [ ] Артефакты собираются в CI; хотя бы на одной Linux-машине/ВМ приложение запускается и проходит вход; ограничения (Wayland-хук, нотаризация) записаны в `docs/user-guide-desktop.md`.
- **Оценка:** 1,5 д.
- **Зависимости:** C-47
- **Риски/примечания:** без тестовой машины macOS сборка может быть только «собралась»; не тратить больше 1,5 д. — приоритет Windows.

#### C-50 — Приёмка ПК-приложения
- **Цель:** подтвердить сценарии на Windows 10 и 11.
- **Шаги:**
  1. Установка с нуля (чистый профиль), первый запуск, вход, голос ПК↔веб, PTT в свёрнутом окне, отпускание при Alt+Tab, трей, автозапуск, смена микрофона/устройства вывода, чат, выход.
  2. Проверка разрешения микрофона Windows и Qt WebEngine на чистой машине (первый запрос — системный диалог/наш grant).
  3. Замер RTT/задержки, размер установки, время старта.
  4. Оформить `docs/desktop-acceptance.md` с результатами и известными ограничениями.
- **Критерии готовности:**
  - [ ] Документ с результатами по Windows 10 и 11; блокирующих дефектов нет; ограничения (Wayland, неподписанный exe, SmartScreen) перечислены.
- **Оценка:** 1,0 д.
- **Зависимости:** C-47, C-48
- **Риски/примечания:** тестировать на машине без установленного Python — иначе не поймать ошибки зависимостей.

### Фаза 4 — Полировка и поставка (C-51 … C-56, 7,5 д.)

#### C-51 — GitHub Actions CI: web, android, desktop
- **Цель:** каждый PR автоматически проверяется, артефакты собираются.
- **Шаги:**
  1. `.github/workflows/ci-web.yml`: `on: [pull_request, push]` с `paths: ['web/**', '.github/workflows/ci-web.yml']`; шаги: `actions/checkout@v4`, `actions/setup-node@v4` (`node-version-file: web/.nvmrc`, `cache: npm`, `cache-dependency-path: web/package-lock.json`), `npm ci`, `npm run lint`, `npm run typecheck`, `npm test -- --run --coverage`, `npm run build`, `actions/upload-artifact@v4` (`web-dist`).
  2. `.github/workflows/ci-android.yml`: `paths: ['android/**', 'web/**']`; `actions/setup-java@v4` (`distribution: temurin`, `java-version: '17'`), `gradle/actions/setup-gradle@v4`, `chmod +x gradlew` (bash), `./gradlew testDebugUnitTest assembleDebug lintDebug`; артефакт `app-debug.apk` (только для PR — без ключей release; release-сборка — в `release.yml` с секретами).
  3. `.github/workflows/ci-desktop.yml`: `paths: ['desktop/**', 'web/**']`; `actions/setup-python@v5` (`python-version: '3.12'`), `pip install -r desktop/requirements-dev.txt`, `pytest desktop/tests`, сборка PyInstaller на `windows-latest`, артефакт `Golos-win.zip`.
  4. Кэши: npm и Gradle; ограничить время (timeout 20 мин).
  5. `release.yml` (on push тега `v*`): собрать web/APK/установщик, приложить `sha256sums.txt`, создать GitHub Release (`gh release create` или `softprops/action-gh-release@v2`).
  6. Защита ветки/обязательные проверки — по возможности; секреты — только в GitHub Secrets.
- **Критерии готовности:**
  - [ ] Все три workflow зелёные на тестовом PR; артефакты скачиваются; повторный запуск не падает из-за кэша; время каждого job зафиксировано.
- **Оценка:** 1,5 д.
- **Зависимости:** C-30, C-32, C-43
- **Риски/примечания:** лимит минут для приватных репозиториев; Android-сборка ~5–8 мин; при отсутствии `package-lock.json` `npm ci` упадёт — коммитить lock-файл; не запускать release по каждому коммиту.

#### C-52 — Версионирование и релизы
- **Цель:** единая версия проекта и предсказуемые релизы.
- **Шаги:**
  1. Файл `VERSION` в корне (SemVer, например `0.1.0-mvp`); скрипт `scripts/bump-version.ps1` обновляет: `web/package.json`, `android/gradle.properties`/каталог версий (`versionName`, `versionCode`), `desktop/golos_desktop/__init__.py` (`__version__`), `desktop/packaging/version_info.txt`, `CHANGELOG.md`.
  2. Теги: `v0.1.0-mvp` и далее; правило: изменение контракта (WS/REST) → минимум minor + запись в `docs/agent-2-contract-clarifications.md`; несовместимость → major.
  3. `CHANGELOG.md` в формате Keep a Changelog (Added/Changed/Fixed).
  4. `docs/releasing.md`: порядок выпуска (bump → тест → тег → CI → артефакты → GitHub Release с `sha256sums.txt`).
  5. Проверка: релизные артефакты содержат согласованную версию (в About/логах/`latest.json`).
- **Критерии готовности:**
  - [ ] Релиз `v0.1.0-mvp` оформлен: тег, артефакты (`web-dist.zip`, `app-debug.apk`/`app-release.apk`, `Golos-Setup-0.1.0.exe`), `sha256sums.txt`, CHANGELOG; версии во всех компонентах совпадают.
- **Оценка:** 1,0 д.
- **Зависимости:** C-40, C-47, C-51
- **Риски/примечания:** `versionCode` Android — строго возрастающее целое (схема: `major*10000 + minor*100 + patch`); не переиспользовать тег.

#### C-53 — Документация пользователя
- **Цель:** человек без помощи разработчика подключается к голосу.
- **Шаги:**
  1. Корневой `README.md`: обзор проекта, скриншоты, быстрый старт (сервер → веб → Android → ПК), карта документов.
  2. `docs/user-guide-web.md`: адрес сервера, регистрация, вход по инвайту, выбор канала, кнопки/горячие клавиши (`M`, `D`, PTT), настройка микрофона, режим VAD, чат, админка.
  3. `docs/user-guide-android.md`: установка APK (разрешить «неизвестные источники»), разрешения (микрофон, уведомления, Bluetooth), работа в фоне и оптимизация батареи, PTT.
  4. `docs/user-guide-desktop.md`: установка, трей, PTT в фоне, автозапуск, выбор устройств, почему SmartScreen предупреждает.
  5. `docs/faq.md` (troubleshooting): нет звука; браузер не даёт микрофон (нужен https/localhost; C-06); сертификат; порты (443/80 TCP, 3478 UDP/TCP, 5349 TLS, UDP-диапазон медиа SFU — уточнить у Агента 1); Android не слышит в фоне; Bluetooth; «два браузера не слышат друг друга» — чек-лист диагностики (какой канал, есть ли `inbound-rtp` в C-23, ICE-кандидаты).
  6. Проверка «слепым» пользователем: дать инструкцию человеку, не участвовавшему в разработке; исправить непонятные места.
- **Критерии готовности:**
  - [ ] По инструкциям человек подключается к голосу; FAQ содержит все известные ограничения; скриншоты актуальны.
- **Оценка:** 1,5 д.
- **Зависимости:** C-30, C-41, C-50
- **Риски/примечания:** писать после стабилизации UI; скриншоты — из финальной версии; не обещать функций, которых нет (видео, screen-share, iOS).

#### C-54 — Матрица тестирования и ручные сценарии приёмки
- **Цель:** систематически проверять совместимость клиентов и сервера.
- **Шаги:**
  1. `docs/testing-matrix.md`: строки — платформы (Windows 10/11, Linux, macOS, Android 10–15, 2+ физических устройства), браузеры (Chrome, Edge, Firefox — последние 2 версии), сети (LAN, Wi‑Fi 2,4/5 ГГц, LTE, интернет за NAT через TURN); столбцы — сценарии.
  2. Сценарии: `S-01` регистрация/вход, `S-02` сервер/канал/инвайт, `S-03` голос 1-на-1, `S-04` 4–6 участников (LAN), `S-05` mute/deaf/PTT/VAD, `S-06` чат, `S-07` права и админка, `S-08` потеря сети 10 с и перезапуск сервера, `S-09` Android в фоне, `S-10` трей и глобальный PTT ПК, `S-11` Android↔веб, Android↔ПК.
  3. `docs/mvp-acceptance.md` — чек-лист MVP: «два браузера (разные профили или Chrome+Firefox) в одной комнате одного сервера слышат друг друга; задержка < 500 мс в локальной сети; протокол замера». Форма прогона: дата, версии клиентов/сервера, ОС, сеть, результат, кто проверял.
  4. Прогнать матрицу по доступным платформам; недоступные — отметить «не проверено» с причиной и планом проверки.
- **Критерии готовности:**
  - [ ] Матрица и чек-лист заполнены; прогон MVP выполнен и запротоколирован с цифрами; открытые дефекты заведены.
- **Оценка:** 1,0 д.
- **Зависимости:** C-29, C-41, C-50
- **Риски/примечания:** совместимость с сервером: проверять клиент против конкретной версии сервера Агента 1 и фиксировать её в протоколе; при изменении контракта — повторный прогон.

#### C-55 — Производительность и нагрузка
- **Цель:** клиент не перегружает CPU/память/батарею и работает при 6 участниках.
- **Шаги:**
  1. Замеры веб: CPU/память вкладки при 2 и 6 участниках (Chrome Task Manager), частота ре-рендеров (React DevTools Profiler), размер бандла (gzip).
  2. Оптимизации: обновление индикаторов уровня через `requestAnimationFrame`/ref без setState на 60 Гц; селекторы Zustand; `React.memo` для списков; `AnalyserNode` только на нужные потоки (или `audioLevel` из stats); ленивая загрузка админки (`React.lazy`); VAD-фреймы 20 мс, transferable.
  3. Android: `adb shell dumpsys meminfo com.golos.client`, расход батареи за 15 мин (`adb shell dumpsys batterystats`), нагрев; `minify`/ABI-split (C-40).
  4. Desktop: время старта, память (`QtWebEngineProcess`), размер установки; при необходимости — `--disable-gpu`/`--enable-low-end-device-mode` флаги Chromium (проверять эффект).
  5. `docs/performance.md`: цифры до/после, принятые меры, цели (вкладка в простое ≤ 10–15 % CPU, разговор ≤ 10 % CPU одного ядра; Android — без заметного нагрева за 15 мин).
- **Критерии готовности:**
  - [ ] Отчёт с цифрами; цели достигнуты или отклонения объяснены; 6 участников в LAN без деградации звука.
- **Оценка:** 1,5 д.
- **Зависимости:** C-30, C-40, C-47
- **Риски/примечания:** > 6–10 участников — вне возможностей простого SFU (`architecture.md` §3) — не оптимизировать клиент под это.

#### C-56 — Финальная приёмка MVP и демо-поставка
- **Цель:** документально подтвердить выполнение критерия MVP и передать результат.
- **Шаги:**
  1. Чистый стенд: сервер Агента 1 поднят по его инструкции (docker-compose или локально), свежие профили браузеров, свежая установка APK и ПК-приложения из релизных артефактов.
  2. Пройти `docs/mvp-acceptance.md` полностью: два браузера в одной комнате слышат друг друга, задержка < 500 мс (RTT + jitter buffer + субъективно), mute/deaf/PTT, чат, участники.
  3. Снять демо: короткое видео/скриншоты (два окна, индикация «говорит», переключение mute, чат, админка).
  4. Проверить контрольные суммы релизных артефактов (`sha256sums.txt`), совпадение версий.
  5. Оформить `docs/mvp-acceptance-report.md`: дата, версии, окружение, результаты, известные ограничения, что дальше (Android-нативный, Tauri/Electron, видео и т.д.).
  6. Обновить README, CHANGELOG, `agent-2-progress.md` (все C-ID → done); сообщить лиду.
- **Критерии готовности:**
  - [ ] Критерий MVP подтверждён документально; отчёт и демо приложены; все задачи C-01…C-55 в статусе done или явно отмечены как отложенные с причиной.
- **Оценка:** 1,0 д.
- **Зависимости:** C-51, C-52, C-53, C-54, C-55
- **Риски/примечания:** не считать MVP выполненным без реального звука между двумя браузерами (Playwright-тест — подтверждение, но не замена ручной проверке).

## 5. Сводная таблица задач

| ID | Название | Дни | Зависимости |
|---|---|---|---|
| C-01 | Аудит рабочего окружения и отчёт | 0,5 | — |
| C-02 | Установка и фиксация Node.js LTS | 0,5 | C-01 |
| C-03 | Проверка и настройка JDK 17 | 0,25 | C-01 |
| C-04 | Android Studio, SDK, эмулятор/устройство | 1,0 | C-01, C-03 |
| C-05 | Каркас репозитория и соглашения | 0,5 | C-01 |
| C-06 | Локальный стенд, TLS для LAN, доступ с Android | 1,0 | C-04, C-05 |
| C-07 | Согласование уточнений контракта с Агентом 1 | 0,5 | C-05 |
| C-08 | ADR-001: выбор стека веб-клиента | 0,25 | C-06, C-07 |
| C-09 | Каркас `web/` (Vite, ESLint, Vitest, env) | 0,5 | C-02, C-05, C-08 |
| C-10 | Типы контракта и API-клиент | 1,0 | C-07, C-09 |
| C-11 | Аутентификация: вход/регистрация/выход | 1,0 | C-10 |
| C-12 | Экран серверов: список, создание, инвайт | 1,0 | C-11 |
| C-13 | Оболочка сервера: дерево каналов, участники | 1,5 | C-12 |
| C-14 | Аудиоустройства и захват микрофона | 1,5 | C-09 |
| C-15 | Транспорт сигналинга (типизированный WS) | 1,5 | C-10, C-14 |
| C-16 | **Голосовое ядро MVP: два браузера слышат друг друга** | 2,5 | C-13, C-14, C-15 (+ SFU Агента 1) |
| C-17 | Mute/Deafen и синхронизация состояния | 1,0 | C-16 |
| C-18 | Push-to-talk и голосовая активация (VAD) | 1,5 | C-14, C-16 |
| C-19 | Индикация «говорит» и уровни громкости | 1,5 | C-16 |
| C-20 | Список участников и статусы | 1,0 | C-13, C-16 |
| C-21 | Текстовый чат канала | 1,0 | C-13, C-15 |
| C-22 | Настройки аудио: устройства, громкость, режим | 1,5 | C-14, C-16 |
| C-23 | Сеть и качество связи (`getStats`) | 1,0 | C-16 |
| C-24 | Переподключение и отказоустойчивость | 1,5 | C-15, C-16 |
| C-25 | Обработка ошибок и UX-состояния | 1,0 | C-11, C-16 |
| C-26 | Админ-панель: каналы, пользователи, баны, права | 2,5 | C-10, C-13 |
| C-27 | Адаптивная вёрстка, шорткаты, доступность | 1,0 | C-16, C-21 |
| C-28 | Юнит-тесты логики веб-клиента | 1,5 | C-16, C-18, C-24 |
| C-29 | Автотест приёмки MVP двумя браузерами | 1,5 | C-16, C-23 |
| C-30 | Сборка и поставка веб-клиента | 1,0 | C-16, C-25 |
| C-31 | ADR-002: подход к Android-клиенту | 0,25 | C-04, C-16 |
| C-32 | Каркас Android-проекта | 1,0 | C-04, C-31 |
| C-33 | WebView-обёртка (быстрый стенд) | 1,5 | C-30, C-32 |
| C-34 | Нативный клиент: сеть, токены, экраны | 2,0 | C-32, C-07 |
| C-35 | Нативный сигналинг (OkHttp WebSocket) | 1,5 | C-34 |
| C-36 | Нативный WebRTC: приём и передача аудио | 2,5 | C-32, C-35 |
| C-37 | Аудиорежим, фокус, маршрутизация | 1,5 | C-36 |
| C-38 | Foreground service: фон и заблокированный экран | 1,5 | C-36 |
| C-39 | UI канала: участники, PTT, mute/deaf, чат | 2,0 | C-35, C-36, C-37, C-38 |
| C-40 | Сборка, подпись и релиз APK | 1,0 | C-39 |
| C-41 | Приёмка Android | 1,5 | C-40 |
| C-42 | ADR-003: архитектура ПК-приложения | 0,25 | C-16, C-30 |
| C-43 | Каркас PyQt6 + QWebEngineView, микрофон | 2,0 | C-30, C-42, C-06 |
| C-44 | Системный трей и сворачивание | 1,0 | C-43 |
| C-45 | Глобальные горячие клавиши PTT | 1,5 | C-43 |
| C-46 | Единственный экземпляр, автозапуск, настройки | 1,0 | C-43 |
| C-47 | Сборка Windows: PyInstaller + Inno Setup | 2,0 | C-43, C-44, C-45, C-46 |
| C-48 | Логи, диагностика, автообновление (опц.) | 1,0 | C-47 |
| C-49 | Сборки Linux/macOS (опц.) | 1,5 | C-47 |
| C-50 | Приёмка ПК-приложения | 1,0 | C-47, C-48 |
| C-51 | GitHub Actions CI: web, android, desktop | 1,5 | C-30, C-32, C-43 |
| C-52 | Версионирование и релизы | 1,0 | C-40, C-47, C-51 |
| C-53 | Документация пользователя | 1,5 | C-30, C-41, C-50 |
| C-54 | Матрица тестирования и ручные сценарии приёмки | 1,0 | C-29, C-41, C-50 |
| C-55 | Производительность и нагрузка | 1,5 | C-30, C-40, C-47 |
| C-56 | Финальная приёмка MVP и демо-поставка | 1,0 | C-51, C-52, C-53, C-54, C-55 |

### 5.1. Суммарная оценка по фазам

| Фаза | Задачи | Кол-во | Дни |
|---|---|---|---|
| Фаза 0 — подготовка окружения | C-01 … C-07 | 7 | 4,25 |
| Фаза 1 — MVP, веб-клиент | C-08 … C-30 | 23 | 29,25 |
| Фаза 2 — Android | C-31 … C-41 | 11 | 16,25 |
| Фаза 3 — ПК | C-42 … C-50 | 9 | 11,25 |
| Фаза 4 — полировка и поставка | C-51 … C-56 | 6 | 7,50 |
| **Итого** | **C-01 … C-56** | **56** | **68,50** |

Календарный ориентир: одним исполнителем — ≈ 14 недель (68,5 д. / 5 д. в неделю). При параллельных треках (веб заканчивается до C-16, затем одновременно Android-нативный и ПК-обёртка после C-30) — ориентировочно 9–10 недель. Критический путь MVP: C-01 → C-02 → C-05 → C-06 → C-07 → C-08 → C-09 → C-10 → C-14/C-15 → C-13 → **C-16** → C-29 → C-56 (≈ 13–15 рабочих дней до первого «слышно»).

## 6. Ключевые риски и способы снижения

| № | Риск | Влияние | Снижение |
|---|---|---|---|
| 1 | **Node.js не установлен / нет LTS-версии** | Не собрать веб | C-02 сразу; `.nvmrc`; при недоступности winget — MSI/MSI-ZIP вручную; Node не нужен в рантайме (ПК/Android получают `web/dist`) |
| 2 | **Несовместимость Android WebRTC SDK** (устаревший `org.webrtc:google-webrtc`, ABI, 16 КБ page size, NDK) | Сборка/краш Android | Проверить актуальные координаты в Maven Central на старте C-36, зафиксировать в ADR; рассмотреть `io.github.webrtc-sdk:android`; `abiFilters`; тест на реальном устройстве до полировки; WebView-стенд (C-33) как запасной путь демонстрации |
| 3 | **`getUserMedia` недоступен по HTTP на LAN** | «Микрофон не работает» с телефона | C-06: mkcert/HTTPS для LAN, `network_security_config` в debug; клиент показывает явное объяснение при `isSecureContext === false` |
| 4 | **PyQt WebEngine и микрофон** (нет разрешения, `file://` — не secure context, QtWebEngineProcess не поставлен) | ПК-клиент без звука | `QWebEngineUrlScheme` с `SecureScheme` (или загрузка URL сервера), `featurePermissionRequested` → grant, проверка `QtWebEngineProcess.exe` в `dist`; документировать разрешение Windows |
| 5 | **Python 3.14 без колёс PyQt6/PyInstaller** | Не поставить зависимости | venv на Python 3.12 (`py -3.12 -m venv`); зафиксировать версии в `requirements.txt` |
| 6 | **Глобальный хук PTT**: Wayland, игры/антивирусы, раскладка, «залипание» | PTT не работает или мешает | Отслеживание по `vk`, один `Listener`, сброс при `blur`/таймауте, настраиваемая клавиша, фоллбек `QShortcut`, честная документация ограничений |
| 7 | **Контракт/SFU Агента 1 не готов или меняется** | Переписывание транспорта | C-07 до старта C-16; типы в одном месте (`messages.ts`, `Messages.kt`); mock-сигналинг (C-15) и loopback-заглушка; контрактные тесты на фикстурах |
| 8 | **Renegotiation/glare в SFU (offer от обеих сторон)** | «Звук пропал» у части участников | Схема polite/impolite (perfect negotiation), сравнение `peer_id`; буфер ICE до `remoteDescription`; тест «третий участник входит в комнату с двумя» в C-29/C-54 |
| 9 | **Эхо и автовоспроизведение** при тесте на одном ПК | Ложное «не работает» | Тест в наушниках/на двух устройствах; `echoCancellation: true`; оверлей «Нажмите, чтобы включить звук»; `PlaybackRequiresUserGesture=false` где возможно |
| 10 | **Эмулятор Android с микрофоном ненадёжен** | Не проверить голос | Два физических устройства (или Android↔веб); эмулятор — только для UI; заложить в план закупку/поиск устройств |
| 11 | **Задержка > 500 мс** | Критерий MVP не выполнен | LAN-стенд без TURN; `bundlePolicy: 'max-bundle'`; один аудиотрек; контроль `jitterBufferDelay`, `candidate-pair` RTT; не использовать лишние перекодирования; замер по протоколу C-29 |
| 12 | **Ограничения фоновой работы Android (OEM)** | Обрыв в фоне | Foreground service типа `microphone`, `WAKE_LOCK`, инструкция по отключению оптимизации батареи в FAQ; тест на 2+ вендорах |
| 13 | **Большие артефакты и медленный CI** (Qt WebEngine ~300 МБ, Gradle ~1 ГБ) | Долгие сборки, лимиты | Кэши npm/Gradle; `onedir` вместо `onefile`; артефакты только для тегов/PR по путям; лимит времени job |
| 14 | **Неподписанный exe и SmartScreen/антивирус** | Пользователь не запускает | Документировать в user-guide; опционально — сертификат подписи; `sha256sums.txt` в релизе |
| 15 | **Нет прав администратора / закрытая сеть** | Не установить Android Studio, mkcert | Установка per-user (zip-дистрибутивы), альтернативный стенд — физическое устройство + `adb reverse`; согласовать с лидом |
| 16 | **Изменение контракта после MVP** | Ломка клиентов | `CONTRACT_VERSION`, SemVer (C-52), запись изменений в `docs/agent-2-contract-clarifications.md`, повторный прогон матрицы (C-54) |

## 7. Приложения

### 7.1. Чек-лист приёмки MVP (кратко; полный — `docs/mvp-acceptance.md`, C-54)

1. Сервер Агента 1 запущен, веб-клиент открыт по HTTPS (или `localhost`), вход выполнен двумя разными пользователями.
2. Оба пользователя видят один и тот же сервер и один и тот же голосовой канал.
3. Пользователь A нажимает «Подключиться», затем B — оба видят друг друга в списке участников.
4. A говорит — у B появляется индикация «говорит» и слышен звук; наоборот — так же.
5. Задержка в локальной сети < 500 мс: RTT из `candidate-pair` < 20 мс, средняя `jitterBufferDelay` < 60 мс, субъективно — без заметной задержки (замер по протоколу C-29).
6. Mute у A: B перестаёт слышать, видит иконку mute; снятие mute возвращает звук.
7. Deafen у B: B не слышит A, у A статус B не меняется как mute (deafen — локальный).
8. PTT: A удерживает клавишу — B слышит; отпускает — тишина.
9. Выход A из канала: у B участник исчезает, звук не «зависает».
10. Перезапуск сервера/обрыв сети на 10 с: клиенты возвращаются в канал автоматически (≤ 15 с), звук восстанавливается.
11. Чат: сообщение A видно у B; история подгружается после перезагрузки страницы.
12. `getStats` у обоих: `outbound-rtp` `bytesSent > 0`, `inbound-rtp` `bytesReceived > 0`.

### 7.2. Что дальше (после MVP)

- Нативный Android — продуктовая сборка с foreground service и Bluetooth-маршрутизацией (C-36…C-41).
- ПК-приложение с треем и глобальным PTT (C-43…C-47), затем Linux/macOS (C-49).
- За рамками плана: видео/демонстрация экрана, сквозное шифрование, iOS, оверлей, запись, боты; масштабирование SFU > 6–10 участников (зона Агента 1).

### 7.3. Команды быстрого старта (шпаргалка)

```powershell
# после C-02/C-04/C-06 и сборки web
cd web; npm ci; npm run dev            # http://localhost:5173 (или https из C-06)
npm run lint; npm run typecheck; npm test -- --run; npm run build

# Android (после C-32)
cd android; .\gradlew.bat assembleDebug; .\gradlew.bat installDebug
.\gradlew.bat testDebugUnitTest lintDebug

# Desktop (после C-43/C-47)
py -3.12 -m venv desktop\.venv; desktop\.venv\Scripts\pip install -r desktop\requirements-dev.txt
desktop\.venv\Scripts\python -m golos_desktop
powershell -File scripts\build-desktop.ps1
```

---

## Статус выполнения (обновлено 2026-12-24, Агент 2)

> Итерация 1: Фаза 0 + каркас веб-клиента. Подробности — `docs/agent-2-progress.md`, `docs/environment-report.md`, `docs/agent-2-contract-clarifications.md`, `docs/adr/ADR-001-web-stack.md`. Заголовки задач выше не изменялись.

| Задача | Статус | Результат |
|---|---|---|
| C-01 | done | `scripts/check-env.ps1` (только чтение, идемпотентен); `docs/environment-report.md` — вывод и таблица пробелов; порты: 8000 занят python(pid 21516), 5173/8443/443 свободны |

| C-02 | done | Node.js LTS v26.15.1, npm 11.21.3 (winget `OpenJS.NodeJS.LTS`); `web/.nvmrc` = `26`, `engines.node >= 22`; `npm.ps1` блокируется ExecutionPolicy — использовать `npm.cmd` |
| C-03 | done | JDK 17.0.21.1 (Microsoft OpenJDK) уже установлен: `javac`, `keytool`, `JAVA_HOME` в порядке; установка не потребовалась |
| C-04 | blocked (отложено) | Установка не выполнялась по решению лида. Аудит: Android Studio и SDK обнаружены (`android-34`, build-tools 34.0.0, emulator 37.3.10, AVD API 37), устройство `7113f357` online; не хватает platform 35/build-tools 35; `adb`/`sdkmanager` не в PATH; WHPX выключен (нужен админ). План — `docs/environment-report.md` §3 |
| C-05 | done | Каталоги `web/`, `android/`, `desktop/`, `docs/adr/`, `scripts/`; `.editorconfig`, `CHANGELOG.md`, `docs/adr/ADR-000-template.md`, `docs/agent-2-progress.md` (C-01…C-56). Корневые `README.md` и `.gitignore` не редактировались — нужные дополнения переданы лиду (`docs/environment-report.md` §5–6) |
| C-06 | blocked (отложено) | mkcert не установлен; `mkcert -install` меняет хранилище CA (UAC/согласование). План и LAN-IP `192.168.31.176` — `docs/environment-report.md` §4; поддержка `VITE_DEV_HTTPS` и `certs/` заложена в `web/vite.config.ts` |
| C-07 | done | `docs/api-contract.md` v1 получен; `docs/agent-2-contract-clarifications.md` — все 9 пунктов §3.2 со статусом `agreed`, открытых нет |
| C-08 | done | `docs/adr/ADR-001-web-stack.md`: Vite 8 + React 18 + TS 6 strict + Zustand 5 + React Router 6 + CSS Modules; точные версии зафиксированы |
| C-09 | done | `web/`: Vite + React + TS strict (`noUncheckedIndexedAccess`, alias `@/`), ESLint 10 flat config, Prettier, Vitest 5 + jsdom + Testing Library (smoke-тест), `.env.example`, proxy `/api` и `/ws` → `localhost:8000`; `package-lock.json` создан; `npm run build`, `typecheck`, `lint`, `test` — зелёные |
| C-10…C-56 | todo | следующая итерация (C-10+ — после согласования контракта, контракт v1 заморожен) |

Блокеры/замечания: C-04 (Android SDK 35, PATH, WHPX) и C-06 (mkcert, UAC) — отложены с планом; порт 8000 занят процессом python (вероятно, сервер Агента 1); в PowerShell на этой машине `npm` доступен как `npm.cmd` из-за ExecutionPolicy.

> Дозапись (доустановка для Фазы 1–2, 2026-12-24, Агент 2): без администратора доустановлены `platforms;android-35` и `build-tools;35.0.0`, `adb`/`sdkmanager` добавлены в пользовательский PATH (`adb devices` → `7113f357 device`); mkcert v1.4.4 установлен, CA в пользовательском хранилище, выпущен dev-сертификат для LAN `192.168.31.176` (`certs/`, не коммитится); Chromium для Playwright (Chrome for Testing 161.0.8219.4, `chromium-1260`); создан `desktop/.venv` (Python 3.12) с PyQt6 6.12.2 и PyQt6-WebEngine 6.140.1 (импорт и offscreen-проверка пройдены). **C-04 и C-06 переведены в `done`.** Подробности и выводы команд — `docs/environment-report.md` §7, статусы — `docs/agent-2-progress.md`. Заголовки задач выше не изменялись; `server/`, `web/package*.json`, `README.md`, `.gitignore` не затрагивались.
