# Adds to the installed server what worldserver.exe needs beside it on Windows:
# the MySQL and OpenSSL DLLs, and the SQL the database updater applies.
param([Parameter(Mandatory)] [string]$Server, [Parameter(Mandatory)] [string]$Core)
$ErrorActionPreference = 'Stop'

Copy-Item 'C:\tools\mysql\current\lib\libmysql.dll' $Server
$sslBin = Join-Path $env:OPENSSL_ROOT_DIR 'bin'
Get-ChildItem $sslBin -Filter 'lib*-3-x64.dll' | Copy-Item -Destination $Server
$legacy = Get-ChildItem (Join-Path $env:OPENSSL_ROOT_DIR 'lib') -Recurse -Filter 'legacy.dll' -ErrorAction SilentlyContinue |
    Select-Object -First 1
if ($legacy) { Copy-Item $legacy.FullName $Server }

& bash ./fta-build/scripts/package-extras.sh ($Core -replace '\\', '/') ($Server -replace '\\', '/')
if ($LASTEXITCODE -ne 0) { throw 'Copying the SQL failed.' }
Get-ChildItem $Server | Format-Table Name, Length
