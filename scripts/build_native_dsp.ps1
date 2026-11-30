$ErrorActionPreference = "Stop"

# Script de compilacion automatizada para tunner_dsp.dll en Windows
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RootDir = Split-Path -Parent $ScriptDir
$SourceDir = Join-Path $RootDir "native\dsp"
$BuildDir = Join-Path $RootDir "build\native"

Write-Host "[tunner_dsp] Configurando compilacion en: $BuildDir"
New-Item -ItemType Directory -Force -Path $BuildDir | Out-Null

cmake -S $SourceDir -B $BuildDir -DCMAKE_BUILD_TYPE=Release
if ($LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
}

cmake --build $BuildDir --config Release
if ($LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
}

$ReleaseDll = Join-Path $BuildDir "Release\tunner_dsp.dll"
$RootDll = Join-Path $BuildDir "tunner_dsp.dll"
if (Test-Path $ReleaseDll) {
    Copy-Item -Path $ReleaseDll -Destination $RootDll -Force
}

Write-Host "[tunner_dsp] Compilacion finalizada exitosamente. Salida en: $BuildDir"
