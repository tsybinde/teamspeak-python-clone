# Отчёт о состоянии рабочего окружения Golos (C-01)

> Дата аудита: **2026-12-24** (12:36, UTC+03:00), пользователь `tsybi`, ПК `FREM_PC`.
> Скрипт: `scripts/check-env.ps1` (только чтение, без административных прав, идемпотентен).
> Запуск: `powershell -NoProfile -ExecutionPolicy Bypass -File scripts\check-env.ps1`
> Обновлено после выполнения C-02/C-03/C-04/C-06 (см. раздел «Итоги Фазы 0»).

## 1. Итоговая таблица: инструмент / требуется / обнаружено / действие / задача

| Инструмент | Требуется | Обнаружено (2026-12-24) | Действие | Задача | Статус |
|---|---|---|---|---|---|
| ОС | Windows 10/11 x64 | Windows 11 Pro, 10.0.26300, PowerShell 5.1.26100.10248 | — | — | OK |
| Python | 3.12 | 3.12.10 (`C:\Users\tsybi\AppData\Local\Programs\Python\Python312\python.exe`); также 3.14 (`py -0p`: 3.14 — default `*`, 3.12 — явный `-3.12`) | Для сервера Агента 1 использовать `py -3.12` / venv на 3.12 (по умолчанию `py` даёт 3.14) | Агент 1 | OK (примечание) |
| JDK | 17 (для Gradle) | Microsoft OpenJDK 17.0.21.1 LTS, `C:\Program Files\Microsoft\jdk-17.0.21.103-hotspot\`; `javac` 17.0.21.1, `keytool` есть; `JAVA_HOME` задан; `bin` в системном `Path` | Ничего не требуется | C-03 | **OK** |
| Node.js | LTS (сборка веба) | v26.15.1 (`C:\Program Files\nodejs\node.exe`), установлен через winget `OpenJS.NodeJS.LTS` (2026-12-24) | Зафиксировано в `web/.nvmrc` = `26`, `engines.node >= 22` | C-02 | **OK** |
| npm | ≥ 10 | 11.21.3; registry `https://registry.npmjs.org/` | — | C-02 | **OK** |
| PowerShell ExecutionPolicy | запуск `npm` | `npm.ps1` блокируется политикой (`PSSecurityException`), npm доступен как `npm.cmd` | В текущей сессии: `Set-ExecutionPolicy -Scope Process Bypass` или вызывать `npm.cmd` / `cmd /c npm …` | — | Примечание |
| Git | ≥ 2.40 | 2.56.1.windows.2 | — | — | OK |
| winget | доступен для установки | v1.30.320; установка `OpenJS.NodeJS.LTS` прошла успешно без ручного UAC | — | — | OK |
| Android Studio | для Android-клиента | **Обнаружена**: `C:\Program Files\Android\Android Studio` (`studio64.exe` есть) | Установка не требуется; запустить Studio для принятия лицензий/SDK | C-04 | **ЕСТЬ** |
| Android SDK | platform 35, build-tools, platform-tools, emulator | `%LOCALAPPDATA%\Android\Sdk`: `platforms;android-34`, `build-tools;34.0.0`, `platform-tools` 37.0.3, `emulator` 37.3.10, `cmdline-tools;latest`, system-image `android-37.0;google_apis_playstore;x86_64`. **platforms;android-35 и build-tools;35.x НЕ установлены** | Докачать через `sdkmanager "platforms;android-35" "build-tools;35.0.0"` (не выполнялось — фаза Android отложена) | C-04 | Частично |
| adb / sdkmanager в PATH | доступны из терминала | Лежат в `%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe` и `...\cmdline-tools\latest\bin\sdkmanager.bat`, но **не в PATH** (`where adb` → пусто) | Добавить в пользовательский `Path`: `%LOCALAPPDATA%\Android\Sdk\platform-tools`, `%LOCALAPPDATA%\Android\Sdk\cmdline-tools\latest\bin` | C-04 | Требуется действие |
| Физическое устройство | для приёмки Android | `adb devices` → `7113f357	device` (авторизовано) | Использовать как основной стенд (эмулятор медленный, см. виртуализацию) | C-04/C-41 | OK |
| AVD | Pixel 6 API 35 x86_64 | Есть `Medium_Phone_API_37.0` (API 37, google_apis_playstore x86_64) | Для приёмки MVP достаточно физического устройства; новый AVD API 35 — позже | C-04 | Частично |
| Виртуализация (WHPX/Hyper-V) | ускоряет эмулятор | `VMMonitorModeExtensions=True`, `SLAT=True`, но `HypervisorPresent=False`; `Get-WindowsOptionalFeature` без прав администратора → «requires elevation» | Включение WHPX требует администратора и перезагрузки; отложено, основной стенд — «железо» | C-04 | Не проверено (нужен админ) |
| Свободное место | ≥ 12 ГБ на диск | `C:` свободно 1516,1 ГБ из 1862,4 ГБ; `D:` — 41,4 ГБ из 476,9 ГБ | Достаточно | C-04 | OK |
| Права администратора | для некоторых установок | `IsAdmin: False` | winget-установка Node прошла; Android SDK докачивается в пользовательский каталог без админа | — | Примечание |
| mkcert (C-06) | dev-TLS для LAN | Не установлен (`where mkcert` → пусто) | Установка через winget (см. §4) | C-06 | См. §4 |
| Порты 8000 | свободен для Django | **ЗАНЯТ** — `python(pid=21516)`, `C:\Users\tsybi\AppData\Local\Programs\Python\Python312\python.exe` (вероятно, сервер Агента 1 / dev-запуск) | Учесть при запуске dev-сервера: либо остановить процесс, либо прокси Vite на нужный порт | C-09/C-16 | Занят (Агент 1) |
| Порты 5173 (Vite), 8443 (HTTPS dev), 443 | свободны | СВОБОДНЫ | — | — | OK |
| LAN IPv4 | для C-06 | `192.168.31.176` (интерфейс «Беспроводная сеть») | Использовать при выпуске dev-сертификата (IP динамический) | C-06 | Зафиксировано |

## 2. Сырой вывод `scripts/check-env.ps1` (первый прогон, до установки Node)

```text
Golos environment check — 2026-12-24 12:36:49 +03:00
User: tsybi; Computer: FREM_PC
IsAdmin: False
PowerShell: 5.1.26100.10248

=== ОС ===
Windows: Caption     : Майкрософт Windows 11 Pro
Version     : 10.0.26300
BuildNumber : 26300

=== Python ===
python --version: Python 3.12.10
where python: C:\Users\tsybi\AppData\Local\Programs\Python\Python312\python.exe
C:\Users\tsybi\AppData\Local\Programs\Python\Python314\python.exe
C:\Users\tsybi\AppData\Local\Microsoft\WindowsApps\python.exe
py -0p: -V:3.14 *        C:\Users\tsybi\AppData\Local\Programs\Python\Python314\python.exe
 -V:3.12          C:\Users\tsybi\AppData\Local\Programs\Python\Python312\python.exe

=== JDK ===
java -version: openjdk version "17.0.21.1" 2026-11-17 LTS
OpenJDK Runtime Environment Microsoft-16142590 (build 17.0.21.1+2-LTS)
OpenJDK 64-Bit Server VM Microsoft-16142590 (build 17.0.21.1+2-LTS, mixed mode, sharing)
where java: C:\Program Files\Microsoft\jdk-17.0.21.103-hotspot\bin\java.exe
javac -version: javac 17.0.21.1
where javac: C:\Program Files\Microsoft\jdk-17.0.21.103-hotspot\bin\javac.exe
where keytool: C:\Program Files\Microsoft\jdk-17.0.21.103-hotspot\bin\keytool.exe
JAVA_HOME: C:\Program Files\Microsoft\jdk-17.0.21.103-hotspot\

=== Node.js ===
node -v: (пусто)
where node: (пусто)
npm -v: (пусто)
npm registry: (пусто)

=== Git ===
git --version: git version 2.56.1.windows.2
where git: C:\Program Files\Git\cmd\git.exe

=== Android ===
where adb: (пусто)
where sdkmanager: (пусто)
Android Studio (C:\Program Files\Android\Android Studio): True
Android SDK (%LOCALAPPDATA%\Android\Sdk): True
adb в SDK: True
sdkmanager в SDK: True
Установленные платформы SDK: android-34
Build-tools: 34.0.0
AVD: Medium_Phone_API_37.0
adb devices: List of devices attached
7113f357	device
Виртуализация (VMMonitorModeExtensions / SLAT): VMMonitorModeExtensions                 : True
SecondLevelAddressTranslationExtensions : True
HypervisorPresent: False
HypervisorPlatform (WHPX): (ошибка: The requested operation requires elevation.)

=== Прочее ===
winget --version: v1.30.320
where mkcert: (пусто)
LAN IPv4: Бесплатная сеть=192.168.31.176

=== Диск ===
Тома: C: free 1516.1 GB / total 1862.4 GB; D: free 41.4 GB / total 476.9 GB

=== Порты (Listen) ===
port 8000: ЗАНЯТ — python(pid=21516)
port 5173: СВОБОДЕН
port 8443: СВОБОДЕН
port 443: СВОБОДЕН
```

> Примечание: в первом прогоне строки `node -v`/`npm -v`/`where node` были пусты — Node.js на момент аудита не был установлен (задача C-02). После установки повторный прогон даёт `node v26.15.1`, `npm 11.21.3` (см. таблицу выше).

## 3. Итоги Фазы 0

- **C-01** — выполнен: скрипт и отчёт созданы; все команды проверены. Изначально: Node.js **не установлен** → C-02; Android Studio/SDK фактически **обнаружены** (вопреки исходной гипотезе), но `adb`/`sdkmanager` не в PATH и отсутствуют platform 35 → C-04 частично; Java 17 подтверждён выводом `javac 17.0.21.1` → C-03 закрыт без действий.
- **C-02** — выполнен: `winget install --id OpenJS.NodeJS.LTS -e --accept-package-agreements --accept-source-agreements --disable-interactivity` → `Successfully installed`, Node **v26.15.1**, npm **11.21.3**, установлен в `C:\Program Files\nodejs\` и уже добавлен в системный `Path` (новые терминалы видят `node`/`npm` без ручной правки). Особенность: PowerShell-обёртка `npm.ps1` блокируется ExecutionPolicy — в PowerShell вызывать `npm.cmd` либо `Set-ExecutionPolicy -Scope Process Bypass`. В `.nvmrc` зафиксировано `26`.
- **C-03** — выполнен (проверка без установки): `java 17.0.21.1`, `javac 17.0.21.1`, `keytool` доступен, `JAVA_HOME=C:\Program Files\Microsoft\jdk-17.0.21.103-hotspot\` (задан, в системном PATH есть `...\bin`). Устанавливать Temurin не потребовалось.
- **C-04** — аудит выполнен, установка **не проводилась** (по решению лида, фаза Android отложена):
  - обнаружены Android Studio (`C:\Program Files\Android\Android Studio`), SDK (`%LOCALAPPDATA%\Android\Sdk`) с `platforms;android-34`, `build-tools;34.0.0`, `platform-tools` 37.0.3, `emulator` 37.3.10, `cmdline-tools;latest`, system-image `android-37.0;google_apis_playstore;x86_64`, AVD `Medium_Phone_API_37.0`;
  - подключено физическое устройство `7113f357` (`adb devices` → `device`);
  - **пробелы**: `adb`/`sdkmanager` не в PATH; нет `platforms;android-35` и `build-tools;35.x`; WHPX/Hyper-V (`HypervisorPresent=False`) — включение требует администратора и перезагрузки, `Get-WindowsOptionalFeature` без админа падает с «requires elevation»;
  - свободно на `C:` 1516 ГБ — достаточно.
  - **Конкретный план установки (когда дойдём до C-31+):**
    1. Добавить в пользовательский `Path`: `%LOCALAPPDATA%\Android\Sdk\platform-tools`, `%LOCALAPPDATA%\Android\Sdk\cmdline-tools\latest\bin`.
    2. `sdkmanager "platforms;android-35" "build-tools;35.0.0"` (и `platforms;android-34` уже есть) — без админа.
    3. При необходимости эмулятора: `sdkmanager "system-images;android-35;google_apis;x86_64"`, `avdmanager create avd -n Golos_Pixel6_API35 -k "system-images;android-35;google_apis;x86_64" -d pixel_6`; включить WHPX (админ + перезагрузка) или работать на физическом устройстве `7113f357`.
    4. Для WebView-стенда (C-33) и нативного клиента (C-34+): `adb reverse tcp:8000 tcp:8000` для доступа к локальному серверу с устройства.

## 4. C-06 (mkcert / dev-TLS) — статус

mkcert не установлен. Попытка установки в данной итерации не выполнялась, чтобы не запрашивать UAC и не менять хранилище доверенных корневых сертификатов Windows без явного согласования (mkcert `-install` добавляет CA в хранилище пользователя, что является изменением системы). Статус: **отложено**.

План:
1. `winget install FiloSottile.mkcert -e --accept-package-agreements --accept-source-agreements --disable-interactivity` (может потребовать UAC; альтернатива — официальный бинарник с GitHub в `%LOCALAPPDATA%\mkcert`).
2. `mkcert -install`; `mkcert -cert-file certs/dev-cert.pem -key-file certs/dev-key.pem 192.168.31.176 localhost 127.0.0.1 ::1` (LAN-IP зафиксирован, динамический — при смене перевыпускать).
3. `certs/` в `.gitignore` (уже в списке дополнений к корневому `.gitignore`, см. `docs/agent-2-progress.md`); сертификаты не коммитить.
4. В `web/vite.config.ts` поддержка HTTPS уже заложена: `VITE_DEV_HTTPS=true` + `certs/dev-cert.pem`/`certs/dev-key.pem` (см. C-09).
5. Android debug: `res/xml/network_security_config.xml` с `<certificates src="user"/>` только в debug-сборке (C-34+).

## 5. Что нужно добавить в корневой `.gitignore` (делает лид, зона корня)

Текущий `.gitignore` уже содержит `node_modules/`, `web/dist/`, `web/.vite/`, `android/.gradle/`, `android/local.properties`, `*.keystore`, `*.jks`. Не хватает:

```gitignore
# Web (C-05/C-09/C-29)
web/coverage/
web/playwright-report/
web/test-results/
web/.env.local
web/.env.*.local

# Android
android/.idea/
android/*.aab
keystore.properties

# Desktop
desktop/.venv/
desktop/logs/

# Dev-сертификаты (C-06) — не коммитить
certs/
*.pem
*.key
```

## 6. Что нужно добавить в корневой `README.md` (делает лид)

- Описание Golos и карта репозитория (`server/`, `web/`, `android/`, `desktop/`, `docs/`, `scripts/`, `.github/workflows/`).
- Быстрый старт: сервер (Агент 1, `py -3.12`), веб-клиент (`cd web; npm ci; npm run dev`), ссылки на `docs/architecture.md`, `docs/agent-1-server.md`, `docs/agent-2-clients.md`, `docs/environment-report.md`, `docs/agent-2-progress.md`, `docs/adr/ADR-001-web-stack.md`.
- Требования к окружению: Node.js 26 LTS (сборка веба; `.nvmrc`), JDK 17 (Gradle), Python 3.12.
- Упоминание `CHANGELOG.md` и соглашение о ветках/PR.
