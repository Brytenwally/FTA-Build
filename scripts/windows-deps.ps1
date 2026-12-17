# Builds Boost 1.87 (msvc-14.3) and installs the MySQL 8.4 client on a GitHub Windows runner,
# and exports OPENSSL_ROOT_DIR from the OpenSSL already on the image.
# Same recipe as the core's own windows_build.yml.
$ErrorActionPreference = 'Stop'

# curl.exe follows SourceForge's https -> http mirror redirect, which Invoke-WebRequest refuses.
function Get-File([string]$Uri, [string]$OutFile) {
    & curl.exe -fsSL --retry 5 --retry-delay 10 --retry-all-errors -A 'Mozilla/5.0' -o $OutFile $Uri
    if ($LASTEXITCODE -ne 0) { throw "Download failed ($LASTEXITCODE): $Uri" }
}

# Boost 1.87 built from the official source archive. SourceForge (prebuilt installer)
# answers 403 to GitHub's Windows runners. Only the compiled libraries the core needs
# are built; the result is cached by the workflow.
$boostRoot = 'C:\local\boost_1_87_0'
if (-not (Test-Path "$boostRoot\lib\cmake\Boost-1.87.0")) {
    $tgz = Join-Path $env:RUNNER_TEMP 'boost.tar.gz'
    Get-File 'https://archives.boost.io/release/1.87.0/source/boost_1_87_0.tar.gz' $tgz
    if ((Get-Item $tgz).Length -lt 100MB) { throw 'Boost download looks wrong.' }
    & "$env:SystemRoot\System32\tar.exe" -xzf $tgz -C $env:RUNNER_TEMP
    if ($LASTEXITCODE -ne 0) { throw 'Extracting Boost failed.' }
    # bootstrap/b2 need cl.exe on PATH: enter the VS x64 developer shell for this step.
    $vs = & "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe" -latest -products * `
        -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if (-not $vs) { throw 'Visual Studio with C++ tools not found.' }
    Import-Module (Join-Path $vs 'Common7\Tools\Microsoft.VisualStudio.DevShell.dll')
    Enter-VsDevShell -VsInstallPath $vs -SkipAutomaticLocation -DevCmdArguments '-arch=x64 -host_arch=x64'
    Push-Location (Join-Path $env:RUNNER_TEMP 'boost_1_87_0')
    try {
        & .\bootstrap.bat msvc
        if ($LASTEXITCODE -ne 0) { throw 'Boost bootstrap failed.' }
        & .\b2.exe install "--prefix=$boostRoot" --with-filesystem --with-program_options --with-iostreams --with-regex `
            toolset=msvc-14.3 address-model=64 link=static runtime-link=shared threading=multi variant=release -j4 -d0
        if ($LASTEXITCODE -ne 0) { throw "Boost build failed ($LASTEXITCODE)." }
    }
    finally { Pop-Location }
    if (-not (Test-Path "$boostRoot\lib\cmake\Boost-1.87.0")) { throw 'Boost CMake config missing after install.' }
}

if (-not (Test-Path 'C:\tools\mysql\current\lib\mysqlclient.lib')) {
    $zip = Join-Path $env:RUNNER_TEMP 'mysql.zip'
    Get-File 'https://cdn.mysql.com/archives/mysql-8.4/mysql-8.4.9-winx64.zip' $zip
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
