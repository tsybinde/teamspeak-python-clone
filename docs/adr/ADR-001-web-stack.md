# ADR-001 — Стек веб-клиента Golos

- **Статус:** принято
- **Дата:** 2026-12-24
- **Автор:** Агент 2 (клиентские приложения)
- **Связанные задачи:** C-08, C-09 (зависит от C-02, C-07)
- **Связанные документы:** `docs/agent-2-clients.md` §1.3, §4 (C-08/C-09), `docs/api-contract.md` v1, `docs/environment-report.md`

## Контекст

Веб-клиент Golos (`web/`) — эталонный клиент: вход/регистрация, список серверов, дерево каналов, голос через WebRTC (один исходящий аудиотрек в SFU, N−1 входящих), mute/deafen/PTT/VAD, индикация «говорит», чат, настройки аудио, переподключение, метрики `getStats`, админ-панель. Клиент должен:

- строго типизировать WS-контракт (`docs/api-contract.md` v1, `CONTRACT_VERSION = 1`) и REST `/api/v1/`;
- собираться в статику (`web/dist`), пригодную для раздачи Django/nginx и встройки в PyQt `QWebEngineView` (ПК) и Android `WebView` — без Node.js в рантайме;
- тестироваться (Vitest + Testing Library; Playwright в C-29);
- давать быстрый цикл разработки и предсказуемое поведение в Chrome/Edge/Firefox (WebRTC, `getUserMedia`, `AudioWorklet`).

Окружение (C-01/C-02): Node.js v26.15.1 LTS, npm 11.21.3, Windows 11; Node используется только на этапе сборки.

## Решение

Стек **A**:

- **Vite** `8.x` (установлено 8.4.6) + `@vitejs/plugin-react` 6.x — сборка и dev-сервер (порт 5173, прокси `/api` → `http://localhost:8000`, `/ws` → `ws://localhost:8000`, опциональный HTTPS из `certs/` при `VITE_DEV_HTTPS=true`).
- **React** 18.3.1 + **TypeScript** 6.0.3 (`strict`, `noUncheckedIndexedAccess`, `noFallthroughCasesInSwitch`, alias `@/ → src/`).
- **Zustand** 5.1.1 — состояние клиента (auth, server, voice, chat, settings).
- **React Router** (`react-router-dom` 6.30.6) — маршрутизация: `/login`, `/register`, `/servers`, `/servers/:id`, админка.
- **CSS Modules** + CSS-переменные (`src/styles/global.css`) — без тяжёлых UI-библиотек.
- **ESLint** 10.17.0 (flat config `eslint.config.js`: `@eslint/js`, `typescript-eslint` 8.77.0, `eslint-plugin-react-hooks` 7.1.1, `eslint-plugin-react-refresh` 0.5.8, `eslint-config-prettier` 10.2.0) + **Prettier** 3.10.3.
- **Vitest** 5.1.2 + **jsdom** 31.3.0 + **@testing-library/react** 16.3.3 + **@testing-library/jest-dom** 8.0.0.
- Node: `web/.nvmrc` = `26`, `engines.node >= 22`; в CI — `npm ci` по `package-lock.json` (коммитится).

> Точные версии на дату установки (2026-12-24): `react 18.3.1`, `react-dom 18.3.1`, `react-router-dom 6.30.6`, `zustand 5.1.1`, `vite 8.4.6`, `@vitejs/plugin-react 6.4.0`, `typescript 6.0.3`, `eslint 10.17.0`, `@eslint/js 10.0.1`, `typescript-eslint 8.77.0`, `eslint-plugin-react-hooks 7.1.1`, `eslint-plugin-react-refresh 0.5.8`, `eslint-config-prettier 10.2.0`, `prettier 3.10.3`, `vitest 5.1.2`, `jsdom 31.3.0`, `@testing-library/react 16.3.3`, `@testing-library/jest-dom 8.0.0`, `@types/react 18.3.33`, `@types/react-dom 18.3.7`, `@types/node 26.6.12`, `globals 17.15.1`. Файл фиксации: `web/package-lock.json`.
>
> Примечание к плану: в C-09 указан «ESLint 9 flat config» — на момент установки актуальна мажорная версия 10; формат flat config совместим с планом (единый `eslint.config.js`, без `.eslintrc`). Если лид потребует строго 9.x — достаточно `npm i -D eslint@^9 @eslint/js@^9` (правила и плагины совместимы).

## Рассмотренные альтернативы

| Вариант | Плюсы | Минусы | Почему отвергнут |
|---|---|---|---|
| **A. Vite + React 18 + TS strict + Zustand + React Router + CSS Modules** | Компонентная модель упрощает админку и голосовое состояние; typed discriminated union для WS-сообщений; Vitest/Testing Library «из коробки»; лёгкий рантайм (~50 КБ gzip без UI-библиотек); статическая сборка `web/dist` встраивается в QWebEngineView/WebView | Нужен Node на этапе сборки (решается: `npm ci` в CI/локально); React 18 — не новейшая версия (19 доступна, но 18 стабильнее с текущими type-пакетами и устраивает план) | **Выбрано** |
| **B. Vanilla TypeScript + ES-модули без фреймворка** | Минимальный бандл, нет зависимостей от React | Без компонентной модели хуже тестируется UI и голосовое состояние; ручной DOM-рендер для дерева каналов, участников, чата и админки замедляет разработку C-13/C-26; риск утечек слушателей | Отвергнут: админка и голосовое состояние плохо тестируются без компонентной модели |
| **C. Next.js / Nuxt (SSR)** | SSR, файловый роутинг, экосистема | Серверный рендер не нужен для SPA в LAN; лишний Node-рантайм на сервере (противоречит «Node только для сборки»); сложнее встроить в WebView/QWebEngine и раздавать из Django | Отвергнут: серверный рендер не нужен |

## Последствия

- **Положительные:** типизированный контракт (`src/api`, `src/signaling` — без `any`), быстрые проверки (`npm run typecheck`, `lint`, `test`, `build` — все зелёные в C-09), простая встройка статики `web/dist` в ПК-обёртку и Android WebView, отсутствие тяжёлых UI-библиотек.
- **Отрицательные / риски:** React 18 и React Router 6 — зафиксированные мажорные версии; при обновлении до React 19 / Router 7 потребуется правка типов и флагов future. Node нужен на этапе сборки (в CI — `actions/setup-node` с `node-version-file: web/.nvmrc`). `npm.ps1` блокируется ExecutionPolicy на этой машине — в PowerShell использовать `npm.cmd` или `Set-ExecutionPolicy -Scope Process Bypass`.
- **Что потребуется поменять при пересмотре:** выбор стека — только через новый ADR; структура каталогов `src/{api,signaling,voice,store,pages,components,hooks,styles}` зафиксирована планом C-09…C-30 и меняется вместе с задачами.
