<# : batch launcher - cmd runs the next lines, PowerShell runs everything after the comment end
@echo off
setlocal
title FTA - apply playerbots SQL
powershell -NoProfile -ExecutionPolicy Bypass -Command "iex ([IO.File]::ReadAllText('%~f0'))"
set "RC=%ERRORLEVEL%"
echo.
pause
exit /b %RC%
#>

# ---------------------------------------------------------------------------
#  Downloads the playerbots SQL from GitHub and applies it to your databases.
#
#  - acore_playerbots : created if missing, filled from the base files when
#                       empty, then brought up to date with the update files
#                       and the custom files (CoA class rotations, chat lines).
#  - acore_world      : playerbots world tables and updates.
#  - acore_characters : bot name, guild name and arena team name tables.
#
#  Safe to run again: every applied file is recorded in the database's
#  `updates` table (same name and SHA1 the worldserver uses), so it is only
#  applied once. Base files that would DROP an existing table are skipped and
#  recorded instead, so existing bot names are never wiped.
#
#  Edit the settings below if your MySQL user or database names differ.
#  The password is asked when the script runs; it is not stored anywhere.
# ---------------------------------------------------------------------------

$Settings = [ordered]@{
    Repo        = 'Brytenwally/mod-playerbots-COAFTA'
    Branch      = 'coa'
    Host        = '127.0.0.1'
    Port        = 3306
    User        = 'acore'
    WorldDb     = 'acore_world'
    CharactersDb= 'acore_characters'
    PlayerbotsDb= 'acore_playerbots'
    MySqlExe    = ''   # leave empty to search PATH and C:\Program Files\MySQL
}
# The CoA classes installer runs this script with the server's own settings and the SQL of its package.
foreach ($o in @(@('Host', 'FTA_DB_HOST'), @('Port', 'FTA_DB_PORT'), @('User', 'FTA_DB_USER'), @('WorldDb', 'FTA_DB_WORLD'),
                 @('CharactersDb', 'FTA_DB_CHARACTERS'), @('PlayerbotsDb', 'FTA_DB_PLAYERBOTS'))) {
    $value = [Environment]::GetEnvironmentVariable($o[1])
    if ($value) { $Settings[$o[0]] = $value }
}

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'   # makes Invoke-WebRequest much faster
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

function Say([string]$Text, [string]$Color = 'Gray') { Write-Host $Text -ForegroundColor $Color }
function Fail([string]$Text) { Say "ERROR: $Text" Red; exit 1 }

function Find-MySql {
    if ($Settings.MySqlExe) { return $Settings.MySqlExe }
    if ($env:FTA_MYSQL_EXE) { return $env:FTA_MYSQL_EXE }
    foreach ($name in 'mysql.exe', 'mysql', 'mariadb.exe', 'mariadb') {
        $cmd = Get-Command $name -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($cmd) { return $cmd.Source }
    }
    foreach ($root in "$env:ProgramFiles\MySQL", "${env:ProgramFiles(x86)}\MySQL", "$env:ProgramFiles\MariaDB*") {
        if (-not $root -or -not (Test-Path $root)) { continue }
        $exe = Get-ChildItem -Path $root -Recurse -Filter 'mysql.exe' -ErrorAction SilentlyContinue |
            Sort-Object FullName -Descending | Select-Object -First 1
        if ($exe) { return $exe.FullName }
    }
    $typed = Read-Host 'mysql.exe was not found. Paste its full path (e.g. C:\Program Files\MySQL\MySQL Server 8.4\bin\mysql.exe)'
    if ($typed -and (Test-Path $typed.Trim('"'))) { return $typed.Trim('"') }
    Fail 'mysql.exe is needed to apply the SQL.'
}

# --- mysql helpers ----------------------------------------------------------
# The password goes into a temporary option file (deleted at the end) rather than the command line.
$script:OptionFile = $null

function Invoke-MySql {
    param([string]$Database, [string]$Query, [switch]$Raw, [string]$OptionFile = $script:OptionFile)
    $cliArgs = @("--defaults-extra-file=$OptionFile", '--default-character-set=utf8mb4', '--batch', '--skip-column-names')
    if ($Database) { $cliArgs += "--database=$Database" }
    $cliArgs += @('-e', $Query)
    # Windows PowerShell 5.1 turns native stderr into errors; keep going and judge by the exit code.
    $ErrorActionPreference = 'Continue'
    $out = & $script:MySql @cliArgs 2>&1
    $ok = ($LASTEXITCODE -eq 0)
    $lines = @($out | ForEach-Object { "$_" })
    if ($Raw) { return [pscustomobject]@{ Ok = $ok; Lines = $lines } }
    if (-not $ok) { throw ($lines -join "`n") }
    return $lines
}

function Get-Count([string]$Query) { $first = @(Invoke-MySql -Query $Query)[0]; return [int]$first }

# Runs a .sql file through mysql's stdin (like the worldserver does): stops at the first error
# and returns a non-zero exit code. `source` would carry on past errors and still exit 0.
function Invoke-MySqlFile([string]$Database, [string]$Path) {
    $outFile = Join-Path $work 'mysql-out.txt'
    $errFile = Join-Path $work 'mysql-err.txt'
    $argLine = ('"--defaults-extra-file={0}" --default-character-set=utf8mb4 --batch "--database={1}"' -f $script:OptionFile, $Database)
    $p = Start-Process -FilePath $script:MySql -ArgumentList $argLine -RedirectStandardInput $Path `
        -RedirectStandardOutput $outFile -RedirectStandardError $errFile -NoNewWindow -Wait -PassThru
    $lines = @(Get-Content -Path $errFile -ErrorAction SilentlyContinue) + @(Get-Content -Path $outFile -ErrorAction SilentlyContinue)
    return [pscustomobject]@{ Ok = ($p.ExitCode -eq 0); Lines = @($lines | Where-Object { $_ }) }
}

function New-OptionFile([string]$Path, [string]$User, [string]$Password) {
    $escaped = $Password -replace '\\', '\\' -replace '"', '\"'
    [IO.File]::WriteAllText($Path, "[client]`nhost=$($Settings.Host)`nport=$($Settings.Port)`nuser=$User`npassword=`"$escaped`"`n")
}

function Read-Password([string]$Prompt) {
    $secure = Read-Host $Prompt -AsSecureString
    return [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure))
}

# Creates the playerbots database and gives the configured user access to it, using an admin
# login (asked once, not stored) when that user lacks the CREATE/GRANT rights.
function Initialize-PlayerbotsDb([string]$Db) {
    $create = "CREATE DATABASE IF NOT EXISTS ``$Db`` DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci"
    $r = Invoke-MySql -Query "$create; USE ``$Db``;" -Raw
    if ($r.Ok) { return }
    if (($r.Lines -join ' ') -notmatch 'ERROR (1044|1142|1227)') { Fail ("Cannot create or open ${Db}: " + ($r.Lines -join ' ')) }

    $account = @(Invoke-MySql -Query 'SELECT CURRENT_USER()')[0]
    $at = $account.LastIndexOf('@')
    $grantUser = $account.Substring(0, $at); $grantHost = $account.Substring($at + 1)
    Say "  MySQL user '$grantUser'@'$grantHost' may not create or use $Db." Yellow
    Say '  An admin login (usually root) can create it and grant access. This is done once.' Yellow

    Say '  No admin password (portable MySQL)? Close this, stop MySQL and run fix-playerbots-db-access.bat instead.' DarkGray
    $adminUser = if ($env:FTA_ADMIN_USER) { $env:FTA_ADMIN_USER } else { Read-Host '  Admin user [root]' }
    if (-not $adminUser) { $adminUser = 'root' }
    $adminPassword = if ($env:FTA_ADMIN_PASSWORD -ne $null) { $env:FTA_ADMIN_PASSWORD } else { Read-Password "  Password for MySQL user '$adminUser'" }
    $adminFile = Join-Path $work 'admin.cnf'
    New-OptionFile $adminFile $adminUser $adminPassword
    try {
        $g = Invoke-MySql -OptionFile $adminFile -Raw -Query "$create; GRANT ALL PRIVILEGES ON ``$Db``.* TO '$grantUser'@'$grantHost';"
    }
    finally { Remove-Item -Force $adminFile -ErrorAction SilentlyContinue }
    if (-not $g.Ok) {
        Say ("  " + ($g.Lines -join ' ')) Red
        Fail ("Could not create $Db as '$adminUser'. Without an admin password, stop MySQL and run`n" +
              "fix-playerbots-db-access.bat (next to this file). Or run this as a MySQL admin, then start this script again:`n" +
              "    $create;`n    GRANT ALL PRIVILEGES ON ``$Db``.* TO '$grantUser'@'$grantHost';")
    }
    Say "  Created $Db and granted '$grantUser'@'$grantHost' access." Green
    $r = Invoke-MySql -Query "USE ``$Db``;" -Raw
    if (-not $r.Ok) { Fail ("Still no access to ${Db}: " + ($r.Lines -join ' ')) }
}

function Test-Table([string]$Database, [string]$Table) {
    return ((Get-Count "SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA='$Database' AND TABLE_NAME='$Table'") -gt 0)
}

function Get-Sha1([string]$Path) { (Get-FileHash -Path $Path -Algorithm SHA1).Hash.ToUpperInvariant() }

function Add-Record([string]$Database, [string]$Name, [string]$Hash, [string]$State, [int]$Ms) {
    Invoke-MySql -Database $Database -Query ("REPLACE INTO ``updates`` (``name``, ``hash``, ``state``, ``speed``) " +
        "VALUES ('$Name', '$Hash', '$State', $Ms)") | Out-Null
}

# Applies one file. Returns $true when applied or recorded, stops the script on an error the user does not skip.
function Apply-File([string]$Database, [System.IO.FileInfo]$File, [string]$State, [hashtable]$Applied, [switch]$Track, [switch]$IsBase) {
    $name = $File.Name
    $hash = Get-Sha1 $File.FullName
    if ($Track -and $Applied.ContainsKey($name)) {
        if ($Applied[$name] -ne $hash) { Say "  = $name (already applied; file changed since, not re-applied)" DarkYellow }
        return
    }

    if ($IsBase) {
        # Base files DROP and re-create their table. Keep an existing table (it may hold data in use).
        $m = [regex]::Match([IO.File]::ReadAllText($File.FullName), 'CREATE\s+TABLE\s+(?:IF\s+NOT\s+EXISTS\s+)?`?(\w+)`?', 'IgnoreCase')
        if ($m.Success -and (Test-Table $Database $m.Groups[1].Value)) {
            Say "  = $name (table $($m.Groups[1].Value) exists, kept)" DarkGray
            if ($Track) { Add-Record $Database $name $hash $State 0 }
            return
        }
    }

    $sw = [Diagnostics.Stopwatch]::StartNew()
    $r = Invoke-MySqlFile $Database $File.FullName
    $sw.Stop()
    if ($r.Ok) {
        Say "  + $name" Green
        if ($Track) { Add-Record $Database $name $hash $State ([int]$sw.ElapsedMilliseconds) }
        return
    }

    Say "  ! $name failed:" Red
    $r.Lines | Select-Object -Last 5 | ForEach-Object { Say "      $_" Red }
    if ($Track -and -not $env:FTA_NONINTERACTIVE) {
        $answer = Read-Host '    If this change is already in your database, type Y to mark it applied and continue; anything else stops'
        if ($answer -match '^[Yy]') { Add-Record $Database $name $hash $State 0; return }
    }
    Fail "Stopped at $name in $Database. Nothing after it was applied."
}

function Get-SqlFiles([string]$Dir) {
    if (-not (Test-Path $Dir)) { return @() }
    # Ordinal (byte-wise) order, the same order the worldserver applies them in.
    $files = [System.IO.FileInfo[]]@(Get-ChildItem -Path $Dir -Filter '*.sql' -File)
    [Array]::Sort($files, [Comparison[System.IO.FileInfo]] { param($a, $b) [string]::CompareOrdinal($a.Name, $b.Name) })
    return $files
}

function Get-Applied([string]$Database) {
    $map = @{}
    foreach ($line in (Invoke-MySql -Database $Database -Query 'SELECT `name`, `hash` FROM `updates`')) {
        $parts = $line -split "`t"
        if ($parts[0]) { $map[$parts[0]] = if ($parts.Count -gt 1) { $parts[1] } else { '' } }
    }
    return $map
}

# --- start ------------------------------------------------------------------
Say ''
Say '  FTA - apply playerbots SQL' Cyan
Say '  --------------------------' Cyan
$Settings.GetEnumerator() | Where-Object { $_.Key -ne 'MySqlExe' } | ForEach-Object { Say ("  {0,-13} {1}" -f $_.Key, $_.Value) }
Say ''
if (-not $env:FTA_SQL_DIR) {
    Say '  (Edit the $Settings block at the top of this file to change these.)' DarkGray
    Say '  Make a backup of your databases first if they hold anything you care about.' Yellow
}
Say ''

$script:MySql = Find-MySql
Say "  mysql: $script:MySql" DarkGray

if ($env:FTA_DB_PASSWORD -ne $null) { $password = $env:FTA_DB_PASSWORD }
else { $password = Read-Password "  Password for MySQL user '$($Settings.User)'" }

$work = Join-Path ([IO.Path]::GetTempPath()) ("fta-playerbots-sql-" + [Guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path $work | Out-Null
$script:OptionFile = Join-Path $work 'client.cnf'
New-OptionFile $script:OptionFile $Settings.User $password

try {
    # Connection check
    $r = Invoke-MySql -Query 'SELECT VERSION()' -Raw
    if (-not $r.Ok) { Fail ("Cannot connect to MySQL: " + ($r.Lines -join ' ')) }
    Say "  Connected (server $($r.Lines[0]))." Green
    foreach ($db in $Settings.WorldDb, $Settings.CharactersDb) {
        if ((Get-Count "SELECT COUNT(*) FROM information_schema.SCHEMATA WHERE SCHEMA_NAME='$db'") -eq 0) { Fail "Database '$db' does not exist. Set up the core databases first, or fix the name in `$Settings." }
    }

    if ($env:FTA_SQL_DIR) { $sql = $env:FTA_SQL_DIR }  # SQL that is already here (the data/sql folder of the module)
    else {
        # Download
        $zipUrl = "https://github.com/$($Settings.Repo)/archive/refs/heads/$($Settings.Branch).zip"
        $zip = Join-Path $work 'module.zip'
        Say ''
        Say "  Downloading $zipUrl ..."
        Invoke-WebRequest -Uri $zipUrl -OutFile $zip -UseBasicParsing
        Expand-Archive -Path $zip -DestinationPath $work -Force
        $sql = Get-ChildItem -Path $work -Directory | ForEach-Object { Join-Path $_.FullName 'data/sql' } |
            Where-Object { Test-Path $_ } | Select-Object -First 1
    }
    if (-not $sql -or -not (Test-Path -LiteralPath $sql)) { Fail 'No data/sql folder of the playerbots module found.' }

    # --- acore_playerbots -----------------------------------------------------
    $pb = $Settings.PlayerbotsDb
    Say ''
    Say "  [$pb]" Cyan
    Initialize-PlayerbotsDb $pb
    $tableCount = Get-Count "SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA='$pb'"
    if ($tableCount -eq 0) {
        Say '  Empty database: applying base files.'
        foreach ($f in (Get-SqlFiles (Join-Path $sql 'playerbots/base'))) { Apply-File $pb $f 'RELEASED' @{} }
    }
    else {
        # Filled by another playerbots version: add the tables that one did not have. Existing tables are kept.
        foreach ($f in (Get-SqlFiles (Join-Path $sql 'playerbots/base'))) {
            if (-not (Test-Table $pb $f.BaseName)) { Apply-File $pb $f 'RELEASED' @{} -IsBase }
        }
    }
    $applied = Get-Applied $pb
    foreach ($f in (Get-SqlFiles (Join-Path $sql 'playerbots/updates'))) { Apply-File $pb $f 'RELEASED' $applied -Track }
    # Rotations, chat lines and other data of the CoA classes. They come after the updates, as in the worldserver.
    foreach ($f in (Get-SqlFiles (Join-Path $sql 'playerbots/custom'))) { Apply-File $pb $f 'CUSTOM' $applied -Track }

    # --- world and characters -------------------------------------------------
    foreach ($pair in @(@($Settings.WorldDb, 'world'), @($Settings.CharactersDb, 'characters'))) {
        $db = $pair[0]; $dir = $pair[1]
        Say ''
        Say "  [$db]" Cyan
        if (-not (Test-Table $db 'updates')) {
            Say "  No ``updates`` table in $db; creating one to track playerbots files." DarkYellow
            Invoke-MySql -Database $db -Query ("CREATE TABLE ``updates`` (``name`` varchar(200) NOT NULL, ``hash`` char(40) DEFAULT '', " +
                "``state`` enum('RELEASED','CUSTOM','MODULE','ARCHIVED','PENDING') NOT NULL DEFAULT 'RELEASED', " +
                "``timestamp`` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP, ``speed`` int unsigned NOT NULL DEFAULT 0, " +
                "PRIMARY KEY (``name``)) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4") | Out-Null
        }
        $applied = Get-Applied $db
        foreach ($f in (Get-SqlFiles (Join-Path $sql "$dir/base"))) { Apply-File $db $f 'MODULE' $applied -Track -IsBase }
        foreach ($f in (Get-SqlFiles (Join-Path $sql "$dir/updates"))) { Apply-File $db $f 'MODULE' $applied -Track }
    }

    Say ''
    Say '  Done. Playerbots SQL is up to date.' Green
}
catch {
    Fail $_.Exception.Message
}
finally {
    Remove-Item -Recurse -Force -Path $work -ErrorAction SilentlyContinue
}
