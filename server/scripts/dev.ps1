$ErrorActionPreference = "Stop"

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$ServerDir = Split-Path -Parent $ScriptDir
$Python = Join-Path $ServerDir ".venv\Scripts\python.exe"

Push-Location $ServerDir
try {
    & $Python manage.py migrate
    & $Python manage.py bootstrap
    & $Python manage.py runserver
} finally {
    Pop-Location
}
