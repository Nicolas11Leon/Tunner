<#
.SYNOPSIS
Compiles bin/tunner_mcp_server.dart into a native Windows AOT CLI bundle.

.DESCRIPTION
Dart SDK 3.11.5 note:
  `dart compile exe` rejects packages with build hooks in pubspec.lock.
  `dart build cli` is the supported AOT CLI command and emits:
    <OutputDir>\bundle\bin\tunner_mcp_server.exe
  Because `dart build cli` in 3.11.5 does not accept `-D` flags, this script
  temporarily stamps `McpBuildInfo.defaultBuildHash` and restores the original
  source file in a `finally` block.
#>
param(
  [string]$OutputDir = ""
)

$ErrorActionPreference = "Stop"

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RootDir = (Resolve-Path (Join-Path $ScriptDir "..")).Path
if ([string]::IsNullOrWhiteSpace($OutputDir)) {
  $OutputDir = Join-Path $RootDir "build\mcp_cli"
}
$BuildInfoFile = Join-Path $RootDir "packages\tunner_mcp\lib\src\protocol\mcp_build_info.dart"

$DartCmd = $env:DART_BIN
if ([string]::IsNullOrWhiteSpace($DartCmd)) {
  $dartLookup = Get-Command dart -ErrorAction SilentlyContinue
  if ($null -ne $dartLookup) {
    $DartCmd = $dartLookup.Source
  } else {
    $flutterLookup = Get-Command flutter -ErrorAction SilentlyContinue
    if ($null -ne $flutterLookup) {
      $DartCmd = Join-Path (Split-Path -Parent $flutterLookup.Source) "dart.bat"
    }
  }
}

if ([string]::IsNullOrWhiteSpace($DartCmd)) {
  throw "[ERROR][build_mcp_cli] Could not locate 'dart' executable."
}

$RawHash = $env:TUNNER_BUILD_HASH
if ([string]::IsNullOrWhiteSpace($RawHash)) {
  try {
    $RawHash = (& git -C $RootDir rev-parse --short HEAD 2>$null)
  } catch {
    $RawHash = "dev-local"
  }
}
$BuildHash = ($RawHash -replace '[^A-Za-z0-9._-]', '')
if ([string]::IsNullOrWhiteSpace($BuildHash)) {
  $BuildHash = "dev-local"
}

$OriginalContent = [System.IO.File]::ReadAllText($BuildInfoFile, [System.Text.UTF8Encoding]::new($false))

try {
  $StampedContent = [System.Text.RegularExpressions.Regex]::Replace(
    $OriginalContent,
    "static const String defaultBuildHash = '[^']*';",
    "static const String defaultBuildHash = '$BuildHash';"
  )
  [System.IO.File]::WriteAllText(
    $BuildInfoFile,
    $StampedContent,
    [System.Text.UTF8Encoding]::new($false)
  )

  New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null
  Write-Host "[tunner_mcp_cli] Building AOT binary with dart build cli (buildHash=$BuildHash)..."

  Push-Location $RootDir
  try {
    & $DartCmd build cli --target=bin/tunner_mcp_server.dart -o $OutputDir
    if ($LASTEXITCODE -ne 0) {
      throw "dart build cli exited with code $LASTEXITCODE"
    }
  } finally {
    Pop-Location
  }

  $BinaryPath = Join-Path $OutputDir "bundle\bin\tunner_mcp_server.exe"
  if (-not (Test-Path $BinaryPath)) {
    throw "[ERROR][build_mcp_cli] Expected AOT binary not found at: $BinaryPath"
  }

  [System.IO.File]::WriteAllText(
    (Join-Path $OutputDir "BUILD_HASH"),
    "$BuildHash`n",
    [System.Text.UTF8Encoding]::new($false)
  )
  Write-Host "[tunner_mcp_cli] Build succeeded: $BinaryPath (buildHash=$BuildHash)"
} finally {
  [System.IO.File]::WriteAllText(
    $BuildInfoFile,
    $OriginalContent,
    [System.Text.UTF8Encoding]::new($false)
  )
}
