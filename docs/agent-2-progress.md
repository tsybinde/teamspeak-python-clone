# Прогресс Агента 2 — клиентские приложения (C-01…C-56)

> Ведётся по `docs/agent-2-clients.md`. Статусы: `todo` / `in_progress` / `done` / `blocked` (отложено с причиной).
> Формат: ID · задача · статус · дата · примечание (коммит/PR проставляет лид).

## Фаза 0 — окружение (C-01…C-07)

| ID | Задача | Статус | Дата | Примечание |
|---|---|---|---|---|
| C-01 | Аудит окружения и отчёт | done | 2026-12-24 | `scripts/check-env.ps1`, `docs/environment-report.md`; Node отсутствовал → C-02; порт 8000 занят python(pid 21516) |
| C-02 | Node.js LTS | done | 2026-12-24 | winget `OpenJS.NodeJS.LTS` → Node v26.15.1, npm 11.21.3; `web/.nvmrc` = `26`; npm.ps1 блокируется ExecutionPolicy — использовать `npm.cmd` |
| C-03 | JDK 17 | done | 2026-12-24 | Уже установлен Microsoft OpenJDK 17.0.21.1; `javac`, `keytool`, `JAVA_HOME` в порядке — установка не потребовалась |
| C-04 | Android Studio, SDK, устройства | done | 2026-12-24 | Доустановлено (2026-12-24, без админа): `platforms;android-35` (rev 2) и `build-tools;35.0.0` через `sdkmanager.bat` (лицензии приняты); `adb`/`sdkmanager` добавлены в пользовательский `Path`; в новой сессии `adb devices` → `7113f357 device`. Android Studio уже была. WHPX по-прежнему выкл. (нужен админ + перезагрузка; стенд — физическое устройство). Детали — `docs/environment-report.md` §7.1 |
| C-05 | Каркас репозитория и соглашения | done | 2026-12-24 | Созданы `web/`, `android/`, `desktop/`, `docs/adr/`, `scripts/`, `.editorconfig`, `CHANGELOG.md`, шаблон ADR; дополнения для корневых `.gitignore`/`README.md` переданы лиду (см. `docs/environment-report.md` §5–6) |
| C-06 | Локальный стенд, TLS для LAN | done | 2026-12-24 | Доустановлено (2026-12-24): mkcert v1.4.4 (winget `FiloSottile.mkcert`, в пользовательском PATH); `mkcert -install` → диалог «Предупреждение системы безопасности» подтверждён, CA в `Cert:\CurrentUser\Root` (thumbprint `6B99560E…`, до 24.12.2036), CAROOT `C:\Users\tsybi\AppData\Local\mkcert`; LAN IP `192.168.31.176`; выпущены `certs/dev-cert.pem` + `certs/dev-key.pem` (SAN: 192.168.31.176, localhost, 127.0.0.1, ::1; до 24.03.2029), цепочка проверена, `certs/` в `.gitignore`. Примечание: CA не в Java trust store; `VITE_DEV_HTTPS` поддержан в `web/vite.config.ts`. Детали — `docs/environment-report.md` §7.2 |
| C-07 | Согласование уточнений контракта | done | 2026-12-24 | `docs/api-contract.md` v1 получен (заморожен 2026-12-24); `docs/agent-2-contract-clarifications.md` — все 9 пунктов §3.2 в статусе `agreed`, открытых нет |

## Фаза 1 — веб-клиент (C-08…C-30)

| ID | Задача | Статус | Дата | Примечание |
|---|---|---|---|---|
| C-08 | ADR-001: стек веб-клиента | done | 2026-12-24 | `docs/adr/ADR-001-web-stack.md`: Vite + React 18 + TS strict + Zustand + React Router + CSS Modules |
| C-09 | Каркас `web/` | done | 2026-12-24 | Vite + React + TS strict, ESLint 9 flat, Prettier, Vitest+jsdom smoke; `build/typecheck/lint/test` зелёные |
| C-10 | Типы контракта и API-клиент | todo | — | следующая итерация; зависит от C-07 |
| C-11 | Аутентификация | todo | — | |
| C-12 | Экран серверов | todo | — | |
| C-13 | Оболочка сервера, дерево каналов | todo | — | |
| C-14 | Аудиоустройства и захват микрофона | todo | — | |
| C-15 | Транспорт сигналинга (WS) | todo | — | |
| C-16 | Голосовое ядро MVP | todo | — | ключевая задача; внешняя зависимость — SFU Агента 1 |
| C-17 | Mute / Deafen | todo | — | |
| C-18 | PTT и VAD | todo | — | |
| C-19 | Индикация «говорит», уровни | todo | — | |
| C-20 | Список участников голосового канала | todo | — | |
| C-21 | Текстовый чат канала | todo | — | |
| C-22 | Настройки аудио | todo | — | |
| C-23 | Сеть и качество связи (getStats) | todo | — | |
| C-24 | Переподключение и отказоустойчивость | todo | — | |
| C-25 | Ошибки и UX-состояния | todo | — | |
| C-26 | Админ-панель | todo | — | |
| C-27 | Адаптивность, шорткаты, доступность | todo | — | |
| C-28 | Юнит-тесты логики веба | todo | — | |
| C-29 | Автотест приёмки MVP (Playwright) | todo | — | |
| C-30 | Сборка и поставка веб-клиента | todo | — | |

## Фаза 2 — Android (C-31…C-41)

| ID | Задача | Статус | Дата | Примечание |
|---|---|---|---|---|
| C-31 | ADR-002: подход к Android-клиенту | todo | — | после C-04 |
| C-32 | Каркас Android-проекта | todo | — | |
| C-33 | WebView-обёртка | todo | — | |
| C-34 | Нативный клиент: сеть, токены, экраны | todo | — | |
| C-35 | Нативный сигналинг (OkHttp WS) | todo | — | |
| C-36 | Нативный WebRTC | todo | — | |
| C-37 | Аудиорежим и маршрутизация | todo | — | |
| C-38 | Foreground service | todo | — | |
| C-39 | UI голосового канала | todo | — | |
| C-40 | Сборка, подпись, релиз APK | todo | — | нужен `keytool` (есть) |
| C-41 | Приёмка Android | todo | — | |

## Фаза 3 — ПК-приложение (C-42…C-50)

| ID | Задача | Статус | Дата | Примечание |
|---|---|---|---|---|
| C-42 | ADR-003: архитектура ПК-приложения | todo | — | |
| C-43 | Каркас PyQt6 + QWebEngineView | todo | — | |
| C-44 | Системный трей | todo | — | |
| C-45 | Глобальные горячие клавиши PTT | todo | — | |
| C-46 | Единственный экземпляр, автозапуск, настройки | todo | — | |
| C-47 | Сборка Windows (PyInstaller + Inno Setup) | todo | — | |
| C-48 | Логи, диагностика, автообновление | todo | — | |
| C-49 | Сборки Linux/macOS (опционально) | todo | — | вне MVP-критерия |
| C-50 | Приёмка ПК-приложения | todo | — | |

## Фаза 4 — обвязка, CI, релизы, приёмка (C-51…C-56)

| ID | Задача | Статус | Дата | Примечание |
|---|---|---|---|---|
| C-51 | GitHub Actions CI: web, android, desktop | todo | — | |
| C-52 | Версионирование и релизы | todo | — | |
| C-53 | Документация пользователя | todo | — | |
| C-54 | Матрица тестирования и ручные сценарии | todo | — | |
| C-55 | Производительность и нагрузка | todo | — | |
| C-56 | Финальная приёмка MVP и демо-поставка | todo | — | |
