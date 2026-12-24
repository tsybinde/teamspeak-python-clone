<#
.SYNOPSIS
    Аудит рабочего окружения Golos (задача C-01). Только чтение, без изменений системы.
.DESCRIPTION
    Скрипт идемпотентен и не требует прав администратора. Проверяет наличие и версии
    инструментов, свободное место, виртуализацию и занятость портов 8000/5173/8443/443.
    Вывод печатается в консоль; для сохранения в файл используйте:
        powershell -NoProfile -ExecutionPolicy Bypass -File scripts\check-env.ps1 | Tee-Object docs\environment-report.txt
#>

$ErrorActionPreference = 'SilentlyContinue'
$ProgressPreference = 'SilentlyContinue'

function Section([string]$title) {
    Write-Output ""
    Write-Output "=== $title ==="
}

function Try-Cmd([string]$label, [scriptblock]$block) {
    try {
        $out = & $block 2>&1 | Out-String
        $out = ($out -replace "`r", '').Trim()
        if ([string]::IsNullOrWhiteSpace($out)) { $out = '(пусто)' }
        Write-Output "${label}: $out"
    } catch {
        Write-Output "${label}: (ошибка: $($_.Exception.Message))"
    }
}

Write-Output "Golos environment check — $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz')"
Write-Output "User: $env:USERNAME; Computer: $env:COMPUTERNAME"
Write-Output "IsAdmin: $(([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator))"
Write-Output "PowerShell: $($PSVersionTable.PSVersion)"

Section "ОС"
Try-Cmd "Windows" { (Get-CimInstance Win32_OperatingSystem | Select-Object Caption, Version, BuildNumber | Format-List | Out-String) }

Section "Python"
Try-Cmd "python --version" { python --version }
Try-Cmd "where python" { where.exe python }
Try-Cmd "py -0p" { py -0p }

Section "JDK"
Try-Cmd "java -version" { cmd /c "java -version 2>&1" }
Try-Cmd "where java" { where.exe java }
Try-Cmd "javac -version" { javac -version }
Try-Cmd "where javac" { where.exe javac }
Try-Cmd "where keytool" { where.exe keytool }
Try-Cmd "JAVA_HOME" { $env:JAVA_HOME }

Section "Node.js"
Try-Cmd "node -v" { node -v }
Try-Cmd "where node" { where.exe node }
Try-Cmd "npm -v" { npm.cmd -v }
Try-Cmd "npm registry" { npm.cmd config get registry }

Section "Git"
Try-Cmd "git --version" { git --version }
Try-Cmd "where git" { where.exe git }

Section "Android"
Try-Cmd "where adb" { where.exe adb }
Try-Cmd "where sdkmanager" { where.exe sdkmanager }
Try-Cmd "Android Studio (C:\Program Files\Android\Android Studio)" { Test-Path 'C:\Program Files\Android\Android Studio' }
Try-Cmd "Android SDK (%LOCALAPPDATA%\Android\Sdk)" { Test-Path (Join-Path $env:LOCALAPPDATA 'Android\Sdk') }
$sdk = Join-Path $env:LOCALAPPDATA 'Android\Sdk'
Try-Cmd "adb в SDK" { Test-Path (Join-Path $sdk 'platform-tools\adb.exe') }
Try-Cmd "sdkmanager в SDK" { Test-Path (Join-Path $sdk 'cmdline-tools\latest\bin\sdkmanager.bat') }
Try-Cmd "Установленные платформы SDK" { (Get-ChildItem (Join-Path $sdk 'platforms') -Directory | Select-Object -ExpandProperty Name) -join ', ' }
Try-Cmd "Build-tools" { (Get-ChildItem (Join-Path $sdk 'build-tools') -Directory | Select-Object -ExpandProperty Name) -join ', ' }
Try-Cmd "AVD" { (Get-ChildItem (Join-Path $env:USERPROFILE '.android\avd') -Filter '*.ini' | Select-Object -ExpandProperty BaseName) -join ', ' }
Try-Cmd "adb devices" { & (Join-Path $sdk 'platform-tools\adb.exe') devices }
Try-Cmd "Виртуализация (VMMonitorModeExtensions / SLAT)" { (Get-CimInstance Win32_Processor | Select-Object -First 1 VMMonitorModeExtensions, SecondLevelAddressTranslationExtensions | Format-List | Out-String) }
Try-Cmd "HypervisorPresent" { (Get-CimInstance Win32_ComputerSystem).HypervisorPresent }
Try-Cmd "HypervisorPlatform (WHPX)" { (Get-WindowsOptionalFeature -Online -FeatureName HypervisorPlatform | Select-Object -ExpandProperty State) }

Section "Прочее"
Try-Cmd "winget --version" { winget --version }
Try-Cmd "where mkcert" { where.exe mkcert }
Try-Cmd "LAN IPv4" { (Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.IPAddress -notlike '127.*' -and $_.IPAddress -notlike '169.254.*' } | ForEach-Object { "$($_.InterfaceAlias)=$($_.IPAddress)" }) -join '; ' }

Section "Диск"
Try-Cmd "Тома" { (Get-PSDrive -PSProvider FileSystem | ForEach-Object { "$($_.Name): free $([math]::Round($_.Free / 1GB, 1)) GB / total $([math]::Round(($_.Used + $_.Free) / 1GB, 1)) GB" }) -join '; ' }

Section "Порты (Listen)"
foreach ($port in 8000, 5173, 8443, 443) {
    $conns = @(Get-NetTCPConnection -State Listen -LocalPort $port -ErrorAction SilentlyContinue)
    if ($conns.Count -gt 0) {
        $pids = ($conns | Select-Object -ExpandProperty OwningProcess -Unique)
        $names = ($pids | ForEach-Object { $p = Get-Process -Id $_ -ErrorAction SilentlyContinue; if ($p) { "$($p.ProcessName)(pid=$($p.Id))" } else { "pid=$_" } }) -join ', '
        Write-Output "port ${port}: ЗАНЯТ — $names"
    } else {
        Write-Output "port ${port}: СВОБОДЕН"
    }
}

Write-Output ""
Write-Output "=== Готово ==="
