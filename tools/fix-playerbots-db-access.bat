<# : batch launcher - cmd runs the next lines, PowerShell runs everything after the comment end
@echo off
setlocal
title FTA - give acore access to acore_playerbots
powershell -NoProfile -ExecutionPolicy Bypass -Command "$BatDir = '%~dp0'; iex ([IO.File]::ReadAllText('%~f0'))"
set "RC=%ERRORLEVEL%"
echo.
pause
exit /b %RC%
#>

# ---------------------------------------------------------------------------
#  For server packs with a bundled (portable) MySQL whose root password is unknown.
#
#  Starts the pack's own mysqld once with --init-file. MySQL runs that file with
#  full rights before anyone can log in, so no root password is needed. The file
#  only:
#    - creates the acore_playerbots database (if missing), and
#    - grants the acore user all rights on that one database,
#  then shuts MySQL down again. Nothing else is changed; root keeps its password.
#
#  Close the launcher / stop MySQL first. Put this file in the server pack folder
#  (the one that contains the "mysql" folder), or paste that folder when asked.
# ---------------------------------------------------------------------------

$Settings = [ordered]@{
    User         = 'acore'
    PlayerbotsDb = 'acore_playerbots'
    Port         = 3306
}
# Set by the CoA classes installer, from the server's own settings.
if ($env:FTA_DB_USER) { $Settings.User = $env:FTA_DB_USER }
if ($env:FTA_DB_PLAYERBOTS) { $Settings.PlayerbotsDb = $env:FTA_DB_PLAYERBOTS }
if ($env:FTA_DB_PORT) { $Settings.Port = [int]$env:FTA_DB_PORT }

$ErrorActionPreference = 'Stop'
function Say([string]$Text, [string]$Color = 'Gray') { Write-Host $Text -ForegroundColor $Color }
function Fail([string]$Text) { Say "ERROR: $Text" Red; exit 1 }

Say ''
Say '  FTA - give acore access to acore_playerbots' Cyan
Say '  ------------------------------------------' Cyan

# --- find the pack's MySQL ---------------------------------------------------
function Find-MySqlDir([string]$Start) {
    if (-not $Start) { return $null }
    foreach ($c in @($Start, (Join-Path $Start 'mysql'), (Join-Path $Start '..\mysql'), (Join-Path $Start '..'))) {
        $exe = Join-Path $c 'bin\mysqld.exe'
        if (Test-Path $exe) { return (Resolve-Path $c).Path }
    }
    return $null
}

$mysqlDir = Find-MySqlDir $BatDir
if ($env:FTA_MYSQL_DIR) { $mysqlDir = $env:FTA_MYSQL_DIR }
if (-not $mysqlDir) {
    $typed = (Read-Host '  Paste the server pack folder (the one that contains the "mysql" folder)').Trim('"')
    $mysqlDir = Find-MySqlDir $typed
    if (-not $mysqlDir) { Fail "No mysql\bin\mysqld.exe found under '$typed'." }
}
$mysqld = if ($env:FTA_MYSQLD_EXE) { $env:FTA_MYSQLD_EXE } else { Join-Path $mysqlDir 'bin\mysqld.exe' }
$ini = @('my.ini', 'my.cnf') | ForEach-Object { Join-Path $mysqlDir $_ } | Where-Object { Test-Path $_ } | Select-Object -First 1
if ($env:FTA_MYSQL_INI) { $ini = $env:FTA_MYSQL_INI }
if (-not $ini) { Fail "No my.ini in $mysqlDir." }
Say "  mysqld : $mysqld" DarkGray
Say "  config : $ini" DarkGray

# --- MySQL must be stopped ----------------------------------------------------
function Test-PortOpen([int]$Port) {
    $client = New-Object Net.Sockets.TcpClient
    try { $iar = $client.BeginConnect('127.0.0.1', $Port, $null, $null); return ($iar.AsyncWaitHandle.WaitOne(500) -and $client.Connected) }
    catch { return $false }
    finally { $client.Close() }
}
if (Test-PortOpen $Settings.Port) {
    Fail ("MySQL is running (port $($Settings.Port) is in use). Close the launcher / stop MySQL, then run this again.")
}

# --- init file: one statement per line, no comments (MySQL init-file rules) ----
$db = $Settings.PlayerbotsDb; $user = $Settings.User
$lines = @("CREATE DATABASE IF NOT EXISTS ``$db`` DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci;")
foreach ($h in 'localhost', '127.0.0.1', '%') {
    # Grant only to acore accounts that exist (GRANT would fail, and abort startup, for a missing one).
    $lines += "SET @s = IF((SELECT COUNT(*) FROM mysql.user WHERE User='$user' AND Host='$h') > 0, 'GRANT ALL PRIVILEGES ON ``$db``.* TO ''$user''@''$h''', 'DO 0');"
    $lines += 'PREPARE fta_stmt FROM @s;'
    $lines += 'EXECUTE fta_stmt;'
    $lines += 'DEALLOCATE PREPARE fta_stmt;'
}
$lines += 'SHUTDOWN;'

$work = Join-Path ([IO.Path]::GetTempPath()) ("fta-grant-" + [Guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path $work | Out-Null
$initFile = Join-Path $work 'grant.sql'
[IO.File]::WriteAllText($initFile, ($lines -join "`n") + "`n")
$logFile = Join-Path $work 'mysqld.log'
$errFile = Join-Path $work 'mysqld.err'

try {
    Say ''
    Say '  Starting MySQL once with the grant file (this takes a few seconds)...'
    $initArg = $initFile -replace '\\', '/'
    $argLine = ('"--defaults-file={0}" "--init-file={1}" --console' -f $ini, $initArg)
    $p = Start-Process -FilePath $mysqld -ArgumentList $argLine -WorkingDirectory $mysqlDir `
        -RedirectStandardOutput $logFile -RedirectStandardError $errFile -NoNewWindow -PassThru
    if (-not $p.WaitForExit(180000)) {
        Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue
        Fail 'MySQL did not shut down within 3 minutes; it was stopped. Nothing may have been changed.'
    }
    $log = @(Get-Content $errFile -ErrorAction SilentlyContinue) + @(Get-Content $logFile -ErrorAction SilentlyContinue)
    $errors = @($log | Where-Object { $_ -match '\[ERROR\]' })
    if ($errors.Count -gt 0) {
        Say '  MySQL reported:' Red
        $errors | Select-Object -Last 8 | ForEach-Object { Say "    $_" Red }
        Fail 'The grant did not complete. Your databases were not changed beyond what is listed above.'
    }
    Say "  Done: $db exists and '$user' has full rights on it." Green
    if (-not $env:FTA_SQL_DIR) { Say '  Start the launcher again, then run apply-playerbots-sql.bat.' Green }
}
finally {
    Remove-Item -Recurse -Force -Path $work -ErrorAction SilentlyContinue
}
