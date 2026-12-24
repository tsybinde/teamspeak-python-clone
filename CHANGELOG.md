# Changelog

Все значимые изменения проекта Golos документируются в этом файле.

Формат основан на [Keep a Changelog](https://keepachangelog.com/ru/1.1.0/),
проект придерживается [Semantic Versioning](https://semver.org/lang/ru/).

## [Unreleased]

### Added
- Фаза 0 клиентской части (C-01…C-09):
  - `scripts/check-env.ps1` и `docs/environment-report.md` — аудит окружения;
  - Node.js LTS зафиксирован в `web/.nvmrc`, `web/package.json` (`engines.node`);
  - каркас репозитория: `web/`, `android/`, `desktop/`, `docs/adr/`, `scripts/`, `.editorconfig`;
  - `docs/adr/ADR-000-template.md`, `docs/adr/ADR-001-web-stack.md`, `docs/agent-2-progress.md`;
  - каркас веб-клиента `web/` (Vite + React 18 + TypeScript strict, ESLint 9 flat config, Prettier, Vitest + jsdom);
  - `docs/agent-2-contract-clarifications.md` — уточнения контракта с Агентом 1 (C-07).

### Changed

### Fixed
