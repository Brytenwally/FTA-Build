# Installs Boost 1.87 (msvc-14.3) and the MySQL 8.4 client on a GitHub Windows runner,
# and exports OPENSSL_ROOT_DIR from the OpenSSL already on the image.
# Same recipe as the core's own windows_build.yml.
$ErrorActionPreference = 'Stop'

if (-not (Test-Path 'C:\local\boost_1_87_0\boost')) {
    $exe = Join-Path $env:RUNNER_TEMP 'boost.exe'
    Invoke-WebRequest -Uri 'https://master.dl.sourceforge.net/project/boost/boost-binaries/1.87.0/boost_1_87_0-msvc-14.3-64.exe?viasf=1' -OutFile $exe
    if ((Get-Item $exe).Length -lt 50MB) { throw 'Boost download looks wrong (an HTML page?).' }
    $p = Start-Process -FilePath $exe -ArgumentList '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/DIR=C:\local\boost_1_87_0' -Wait -PassThru
    if ($p.ExitCode -ne 0) { throw "Boost installer failed ($($p.ExitCode))." }
    if (-not (Test-Path 'C:\local\boost_1_87_0\lib64-msvc-14.3')) { throw 'Boost libraries missing after install.' }
}

if (-not (Test-Path 'C:\tools\mysql\current\lib\mysqlclient.lib')) {
    $zip = Join-Path $env:RUNNER_TEMP 'mysql.zip'
    Invoke-WebRequest -Uri 'https://cdn.mysql.com/archives/mysql-8.4/mysql-8.4.9-winx64.zip' -OutFile $zip -UserAgent 'Mozilla/5.0'
    if ((Get-Item $zip).Length -lt 50MB) { throw 'MySQL download looks wrong.' }
    New-Item -ItemType Directory -Force -Path 'C:\tools\mysql' | Out-Null
    Expand-Archive -Path $zip -DestinationPath 'C:\tools\mysql' -Force
    if (Test-Path 'C:\tools\mysql\current') { Remove-Item -Recurse -Force 'C:\tools\mysql\current' }
    Rename-Item 'C:\tools\mysql\mysql-8.4.9-winx64' 'C:\tools\mysql\current'
    if (-not (Test-Path 'C:\tools\mysql\current\lib\mysqlclient.lib')) { throw 'mysqlclient.lib missing.' }
}

$ssl = @($env:OPENSSL_ROOT_DIR, 'C:\Program Files\OpenSSL', 'C:\Program Files\OpenSSL-Win64') |
    Where-Object { $_ -and (Test-Path (Join-Path $_ 'include\openssl\opensslv.h')) } | Select-Object -First 1
if (-not $ssl) { throw 'No OpenSSL development install on the runner image.' }
"OPENSSL_ROOT_DIR=$ssl" | Out-File -FilePath $env:GITHUB_ENV -Append -Encoding utf8
Write-Host "OpenSSL: $ssl"
