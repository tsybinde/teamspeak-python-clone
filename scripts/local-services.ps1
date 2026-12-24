<#
.SYNOPSIS
    Управление локальными сервисами Golos (PostgreSQL + Redis) без прав администратора.
.DESCRIPTION
    Запускает, останавливает и показывает статус портативных Redis и PostgreSQL,
    установленных per-user:
        Redis:    C:\Users\tsybi\redis   (redis-server.exe redis.windows.conf), порт 6379
        Postgres: C:\Users\tsybi\pgsql   (кластер C:\Users\tsybi\pgdata), порт 5432
    Службы Windows не регистрируются и UAC не требуется: сервисы работают как обычные
    процессы текущего пользователя. Пароль роли/БД golos для локального dev-стенда — golos.

    Команды:
        local-services.ps1 status                  — статус обоих сервисов (по умолчанию)
        local-services.ps1 start                   — запустить оба сервиса
        local-services.ps1 stop                    — остановить оба сервиса
        local-services.ps1 start -Service redis    — только Redis
        local-services.ps1 start -Service postgres — только PostgreSQL

    Код возврата:
        0 — команда выполнена (для status: оба/выбранный сервис запущены и отвечают)
        1 — ошибка (не найден бинарник, порт занят чужим процессом, сервис не поднялся и т.п.)
.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File scripts\local-services.ps1 start
.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File scripts\local-services.ps1 status
.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File scripts\local-services.ps1 stop -Service postgres
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateSet('start', 'stop', 'status')]
    [string]$Action = 'status',

    [Parameter(Position = 1)]
    [ValidateSet('all', 'redis', 'postgres')]
    [string]$Service = 'all',

    [string]$RedisHome = 'C:\Users\tsybi\redis',
    [string]$PgHome = 'C:\Users\tsybi\pgsql',
    [string]$PgData = 'C:\Users\tsybi\pgdata',
    [int]$RedisPort = 6379,
    [int]$PgPort = 5432,
    [int]$TimeoutSeconds = 30
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$script:RedisServer = Join-Path $RedisHome 'redis-server.exe'
$script:RedisCli = Join-Path $RedisHome 'redis-cli.exe'
$script:RedisConf = Join-Path $RedisHome 'redis.windows.conf'
$script:PgCtl = Join-Path $PgHome 'bin\pg_ctl.exe'
$script:PgIsReady = Join-Path $PgHome 'bin\pg_isready.exe'
$script:PgPostgres = Join-Path $PgHome 'bin\postgres.exe'
$script:PgLog = Join-Path $PgData 'postgres.log'

function Write-Line([string]$text = '') { Write-Output $text }

function New-Result([bool]$Ok, [string[]]$Lines) {
    return [pscustomobject]@{ Ok = $Ok; Lines = $Lines }
}

function Get-PortOwners([int]$Port) {
    $conns = @(Get-NetTCPConnection -State Listen -LocalPort $Port -ErrorAction SilentlyContinue)
    $result = @()
    foreach ($pidValue in ($conns | Select-Object -ExpandProperty OwningProcess -Unique)) {
        if ($pidValue -le 4) {
            $result += [pscustomobject]@{ Pid = $pidValue; Name = '(system)' }
            continue
        }
        $proc = Get-Process -Id $pidValue -ErrorAction SilentlyContinue
        $name = if ($proc) { $proc.ProcessName } else { '(unknown)' }
        $result += [pscustomobject]@{ Pid = $pidValue; Name = $name }
    }
    return $result
}

function Format-Owners($Owners) {
    $arr = @($Owners | Where-Object { $_ })
    if ($arr.Count -eq 0) { return '(нет)' }
    return (($arr | ForEach-Object { "$($_.Name)(pid=$($_.Pid))" }) -join ', ')
}

function Test-PortListening([int]$Port) {
    return (@(Get-PortOwners -Port $Port).Count -gt 0)
}

function Wait-PortState([int]$Port, [bool]$Listening, [int]$Seconds) {
    $deadline = (Get-Date).AddSeconds($Seconds)
    do {
        if ((Test-PortListening -Port $Port) -eq $Listening) { return $true }
        Start-Sleep -Milliseconds 300
    } while ((Get-Date) -lt $deadline)
    return ((Test-PortListening -Port $Port) -eq $Listening)
}

function Invoke-RedisCli([string[]]$Arguments) {
    $prevEap = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        $output = & $script:RedisCli -h 127.0.0.1 -p $RedisPort @Arguments 2>&1 | Out-String
        $code = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $prevEap
    }
    return [pscustomobject]@{ ExitCode = $code; Text = ($output -replace "`r", '').Trim() }
}

function Invoke-PgCtl([string]$Arguments, [int]$WaitMs = 90000) {
    # pg_ctl запускается через cmd.exe оболочкой (ShellExecute, без наследования пайпов):
    # postgres, отвязанный от консоли pg_ctl, не удерживает stdout вызывающего процесса,
    # иначе вызов скрипта с перенаправленным выводом (например, из CI) зависал бы.
    $id = [guid]::NewGuid().ToString('N')
    $outFile = Join-Path $env:TEMP "golos-pgctl-$id.out"
    $errFile = Join-Path $env:TEMP "golos-pgctl-$id.err"
    try {
        $cmdLine = "/d /c `"`"$($script:PgCtl)`" $Arguments > `"$outFile`" 2> `"$errFile`"`""
        $proc = Start-Process -FilePath $env:ComSpec -ArgumentList $cmdLine -WindowStyle Hidden -PassThru
        $null = $proc.Handle
        if (-not $proc.WaitForExit($WaitMs)) {
            try { $proc.Kill() } catch { }
            return [pscustomobject]@{ ExitCode = -1; Text = "pg_ctl не завершился за $([math]::Round($WaitMs / 1000)) с" }
        }
        $exitCode = $null
        try { $exitCode = $proc.ExitCode } catch { $exitCode = $null }
        if ($null -eq $exitCode) { $exitCode = 0 }
        $outText = ''
        $errText = ''
        if (Test-Path $outFile) { $outText = (Get-Content -Raw -Path $outFile -ErrorAction SilentlyContinue) }
        if (Test-Path $errFile) { $errText = (Get-Content -Raw -Path $errFile -ErrorAction SilentlyContinue) }
        $text = (@($outText, $errText) | Where-Object { $_ } | ForEach-Object { $_.Trim() } | Where-Object { $_ }) -join ' '
        return [pscustomobject]@{ ExitCode = $exitCode; Text = $text }
    } finally {
        Remove-Item -LiteralPath $outFile, $errFile -Force -ErrorAction SilentlyContinue
    }
}

function Get-PostgresReady([int]$Port) {
    if (-not (Test-Path $script:PgIsReady)) {
        return [pscustomobject]@{ Ok = $false; Text = 'pg_isready не найден' }
    }
    $prevEap = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        $null = & $script:PgIsReady -h 127.0.0.1 -p $Port -t 3 2>&1 | Out-String
        $code = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $prevEap
    }
    $text = switch ($code) {
        0 { 'принимает подключения' }
        1 { 'отклоняет подключения (запускается)' }
        2 { 'нет ответа' }
        3 { 'неверные параметры' }
        default { "exit=$code" }
    }
    return [pscustomobject]@{ Ok = ($code -eq 0); Text = $text }
}

function Show-RedisStatus {
    $lines = @()
    $lines += "Redis (порт $RedisPort)"
    $lines += "  Каталог:  $RedisHome"
    if (-not (Test-Path $script:RedisServer)) {
        $lines += "  Статус:   НЕ УСТАНОВЛЕН ($script:RedisServer отсутствует)"
        return New-Result $false $lines
    }
    $prevEap = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        $ver = (& $script:RedisServer --version 2>&1 | Out-String).Trim()
    } finally {
        $ErrorActionPreference = $prevEap
    }
    $lines += "  Версия:   $ver"
    $owners = @(Get-PortOwners -Port $RedisPort)
    if ($owners.Count -gt 0) {
        $ping = '(n/a)'
        if (Test-Path $script:RedisCli) { $ping = (Invoke-RedisCli @('ping')).Text }
        $lines += "  Статус:   ЗАПУЩЕН — $(Format-Owners $owners), ping -> $ping"
        return New-Result ($ping -eq 'PONG') $lines
    }
    $lines += "  Статус:   ОСТАНОВЛЕН (порт $RedisPort свободен)"
    return New-Result $false $lines
}

function Show-PostgresStatus {
    $lines = @()
    $lines += "PostgreSQL (порт $PgPort)"
    $lines += "  Каталог:  $PgHome"
    $lines += "  Кластер:  $PgData"
    if (-not (Test-Path $script:PgCtl)) {
        $lines += "  Статус:   НЕ УСТАНОВЛЕН ($script:PgCtl отсутствует)"
        return New-Result $false $lines
    }
    $prevEap = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        $ver = (& $script:PgPostgres --version 2>&1 | Out-String).Trim()
    } finally {
        $ErrorActionPreference = $prevEap
    }
    $lines += "  Версия:   $ver"
    $owners = @(Get-PortOwners -Port $PgPort)
    if ($owners.Count -gt 0) {
        $ready = Get-PostgresReady -Port $PgPort
        $lines += "  Статус:   ЗАПУЩЕН — $(Format-Owners $owners), pg_isready -> $($ready.Text)"
        return New-Result $ready.Ok $lines
    }
    $lines += "  Статус:   ОСТАНОВЛЕН (порт $PgPort свободен)"
    return New-Result $false $lines
}

function Start-Redis {
    $lines = @("Redis (порт $RedisPort)")
    if (-not (Test-Path $script:RedisServer)) {
        $lines += "[ERROR] Не найден $script:RedisServer. Установите Redis в $RedisHome."
        return New-Result $false $lines
    }
    if (-not (Test-Path $script:RedisConf)) {
        $lines += "[ERROR] Не найден конфиг $script:RedisConf."
        return New-Result $false $lines
    }
    $owners = @(Get-PortOwners -Port $RedisPort)
    if ($owners.Count -gt 0) {
        $names = @($owners | Select-Object -ExpandProperty Name)
        if ($names -contains 'redis-server') {
            $ping = if (Test-Path $script:RedisCli) { (Invoke-RedisCli @('ping')).Text } else { '(n/a)' }
            $lines += "[OK] Redis уже запущен ($(Format-Owners $owners)), ping -> $ping"
            return New-Result $true $lines
        }
        $lines += "[ERROR] Порт $RedisPort занят другим процессом: $(Format-Owners $owners). Освободите порт."
        return New-Result $false $lines
    }
    $proc = Start-Process -FilePath $script:RedisServer -ArgumentList 'redis.windows.conf' `
        -WorkingDirectory $RedisHome -WindowStyle Hidden -PassThru
    if (-not (Wait-PortState -Port $RedisPort -Listening $true -Seconds $TimeoutSeconds)) {
        $lines += "[ERROR] Redis не начал слушать 127.0.0.1:$RedisPort за $TimeoutSeconds с (pid=$($proc.Id))."
        return New-Result $false $lines
    }
    $pingRes = Invoke-RedisCli @('ping')
    if ($pingRes.Text -ne 'PONG') {
        $lines += "[ERROR] Redis запущен (pid=$($proc.Id)), но ping вернул: $($pingRes.Text)"
        return New-Result $false $lines
    }
    $lines += "[OK] Redis запущен: 127.0.0.1:$RedisPort (pid=$($proc.Id), конфиг $script:RedisConf), ping -> PONG"
    return New-Result $true $lines
}

function Stop-Redis {
    $lines = @("Redis (порт $RedisPort)")
    $owners = @(Get-PortOwners -Port $RedisPort)
    if ($owners.Count -eq 0) {
        $lines += "[OK] Redis не запущен (порт $RedisPort свободен)."
        return New-Result $true $lines
    }
    $names = @($owners | Select-Object -ExpandProperty Name)
    if ($names -notcontains 'redis-server') {
        $lines += "[ERROR] Порт $RedisPort занят не Redis: $(Format-Owners $owners). Не трогаю чужой процесс."
        return New-Result $false $lines
    }
    if (Test-Path $script:RedisCli) {
        $null = Invoke-RedisCli @('shutdown')
    }
    $stopped = Wait-PortState -Port $RedisPort -Listening $false -Seconds 10
    if (-not $stopped) {
        foreach ($owner in $owners) {
            $proc = Get-Process -Id $owner.Pid -ErrorAction SilentlyContinue
            if ($proc -and $proc.ProcessName -eq 'redis-server') {
                Stop-Process -Id $owner.Pid -Force -ErrorAction SilentlyContinue
            }
        }
        $stopped = Wait-PortState -Port $RedisPort -Listening $false -Seconds 5
    }
    if ($stopped) {
        $lines += "[OK] Redis остановлен (порт $RedisPort свободен)."
        return New-Result $true $lines
    }
    $lines += "[ERROR] Не удалось остановить Redis (порт $RedisPort всё ещё занят: $(Format-Owners @(Get-PortOwners -Port $RedisPort)))."
    return New-Result $false $lines
}

function Start-Postgres {
    $lines = @("PostgreSQL (порт $PgPort)")
    if (-not (Test-Path $script:PgCtl)) {
        $lines += "[ERROR] Не найден $script:PgCtl. Установите PostgreSQL в $PgHome."
        return New-Result $false $lines
    }
    if (-not (Test-Path (Join-Path $PgData 'PG_VERSION'))) {
        $lines += "[ERROR] Кластер не инициализирован: нет $PgData\PG_VERSION. Выполните initdb -D `"$PgData`" -U golos."
        return New-Result $false $lines
    }
    $owners = @(Get-PortOwners -Port $PgPort)
    if ($owners.Count -gt 0) {
        $names = @($owners | Select-Object -ExpandProperty Name)
        if ($names -contains 'postgres') {
            $lines += "[OK] PostgreSQL уже запущен ($(Format-Owners $owners))."
            return New-Result $true $lines
        }
        $lines += "[ERROR] Порт $PgPort занят другим процессом: $(Format-Owners $owners). Освободите порт."
        return New-Result $false $lines
    }
    $pgArgs = "-D `"$PgData`" -l `"$script:PgLog`" -o `"-p $PgPort`" -w -t $TimeoutSeconds start"
    $res = Invoke-PgCtl -Arguments $pgArgs -WaitMs (($TimeoutSeconds + 30) * 1000)
    if ($res.ExitCode -ne 0) {
        $lines += "[ERROR] pg_ctl start завершился с кодом $($res.ExitCode). $($res.Text)"
        if (Test-Path $script:PgLog) {
            $lines += "Последние строки $script:PgLog :"
            $tail = @(Get-Content -Path $script:PgLog -Tail 8 -ErrorAction SilentlyContinue)
            foreach ($l in $tail) { $lines += "  $l" }
        }
        return New-Result $false $lines
    }
    if (-not (Wait-PortState -Port $PgPort -Listening $true -Seconds $TimeoutSeconds)) {
        $lines += "[ERROR] PostgreSQL не начал слушать 127.0.0.1:$PgPort за $TimeoutSeconds с."
        if (Test-Path $script:PgLog) {
            $lines += "Последние строки $script:PgLog :"
            $tail = @(Get-Content -Path $script:PgLog -Tail 8 -ErrorAction SilentlyContinue)
            foreach ($l in $tail) { $lines += "  $l" }
        }
        return New-Result $false $lines
    }
    $ready = Get-PostgresReady -Port $PgPort
    $owners = @(Get-PortOwners -Port $PgPort)
    $lines += "[OK] PostgreSQL запущен: 127.0.0.1:$PgPort ($(Format-Owners $owners)), pg_isready -> $($ready.Text), кластер $PgData, лог $script:PgLog"
    return New-Result $ready.Ok $lines
}

function Stop-Postgres {
    $lines = @("PostgreSQL (порт $PgPort)")
    $owners = @(Get-PortOwners -Port $PgPort)
    if ($owners.Count -eq 0) {
        $lines += "[OK] PostgreSQL не запущен (порт $PgPort свободен)."
        return New-Result $true $lines
    }
    $names = @($owners | Select-Object -ExpandProperty Name)
    if ($names -notcontains 'postgres') {
        $lines += "[ERROR] Порт $PgPort занят не PostgreSQL: $(Format-Owners $owners). Не трогаю чужой процесс."
        return New-Result $false $lines
    }
    $pgArgs = "-D `"$PgData`" -m fast -w -t 60 stop"
    $res = Invoke-PgCtl -Arguments $pgArgs -WaitMs 90000
    $stopped = Wait-PortState -Port $PgPort -Listening $false -Seconds 15
    if ($stopped) {
        $lines += "[OK] PostgreSQL остановлен (порт $PgPort свободен)."
        return New-Result $true $lines
    }
    $lines += "[ERROR] Не удалось остановить PostgreSQL (код pg_ctl=$($res.ExitCode)). $($res.Text)"
    return New-Result $false $lines
}

$targets = @()
if ($Service -eq 'all') { $targets = @('redis', 'postgres') } else { $targets = @($Service) }

$ok = $true
Write-Line "Golos local services — $Action ($Service) — $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
Write-Line ""

foreach ($t in $targets) {
    $res = $null
    if ($t -eq 'redis') {
        if ($Action -eq 'start') { $res = Start-Redis }
        elseif ($Action -eq 'stop') { $res = Stop-Redis }
        else { $res = Show-RedisStatus }
    }
    if ($t -eq 'postgres') {
        if ($Action -eq 'start') { $res = Start-Postgres }
        elseif ($Action -eq 'stop') { $res = Stop-Postgres }
        else { $res = Show-PostgresStatus }
    }
    foreach ($line in $res.Lines) { Write-Line $line }
    Write-Line ""
    if (-not $res.Ok) { $ok = $false }
}

if ($Action -eq 'status') {
    if ($ok) { Write-Line "Итог: все выбранные сервисы запущены." } else { Write-Line "Итог: не все выбранные сервисы запущены." }
} elseif ($ok) {
    Write-Line "Итог: $Action выполнено."
} else {
    Write-Line "Итог: $Action завершено с ошибками."
}

if ($ok) { exit 0 } else { exit 1 }
