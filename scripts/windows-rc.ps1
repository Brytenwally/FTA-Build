# The include folders of every module reach worldserver's resource file (icon, version), and rc.exe takes them on its
# command line: over 32,000 characters it can't start, at the very end of the build (MSB6003, build 47). worldserver.rc
# needs two folders only, so give it those. Then compile it, to see any error now and not after two hours.
param([Parameter(Mandatory)][string]$Core, [Parameter(Mandatory)][string]$Build)
$ErrorActionPreference = 'Stop'

$project = Join-Path $Build 'src\server\apps\worldserver.vcxproj'
$app = (Resolve-Path (Join-Path $Core 'src\server\apps\worldserver')).Path

[xml]$xml = Get-Content -LiteralPath $project -Raw
$nodes = $xml.SelectNodes("//*[local-name()='ItemDefinitionGroup']/*[local-name()='ResourceCompile']/*[local-name()='AdditionalIncludeDirectories']")
if ($nodes.Count -eq 0) { throw "No resource include folders in $project" }
Write-Host "Resource include folders: $($nodes.Count) lists, $($nodes[0].InnerText.Length) characters before."
foreach ($node in $nodes) { $node.InnerText = "$Build;$app;%(AdditionalIncludeDirectories)" }
$xml.Save($project)

cmake --build $Build --config Release --target revision.h -- /nologo /v:minimal
if ($LASTEXITCODE) { throw 'revision.h was not made.' }

$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
$msbuild = & $vswhere -latest -requires Microsoft.Component.MSBuild -find 'MSBuild\**\Bin\MSBuild.exe' | Select-Object -First 1
& $msbuild $project '/t:SetBuildDefaultEnvironmentVariables;PrepareForBuild;ResourceCompile' /p:Configuration=Release /p:Platform=x64 /p:BuildProjectReferences=false /nologo /v:minimal
if ($LASTEXITCODE) { throw 'worldserver.rc does not compile.' }

if (-not (Get-Content -LiteralPath $project -Raw).Contains("$app;%(AdditionalIncludeDirectories)")) {
    throw 'CMake wrote the project again and undid the change.'
}
$made = Get-ChildItem -Path (Join-Path $Build 'src\server\apps') -Recurse -Filter worldserver.res
if (-not $made) { throw 'worldserver.res was not made.' }
Write-Host "Made $($made[0].FullName)"
