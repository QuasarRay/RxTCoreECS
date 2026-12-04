#requires -Version 7.2
<#
.SYNOPSIS
  Build and translate a Rocq development using the pinned vendored rocq2lean.
.DESCRIPTION
  Run inside the vendored Nix development shell. Fails closed for unverified
  declarations and preserves diagnostics under migration/logs.
#>
[CmdletBinding()]
param(
    [string]$SourceDirectory = 'upstream/source/artifact',
    [string]$SourceFiles = 'RxTCoreECSfull.v;RxTCoreECSdeep.v',
    [switch]$SkipSourceValidation,
    [switch]$AllowPartial
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false

$Workspace = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$Translator = Join-Path $Workspace 'vendor/rocq2lean'
$Out = Join-Path $Workspace 'migration'
$JsonDir = Join-Path $Out 'json'
$LogDir = Join-Path $Out 'logs'
foreach ($directory in @($Out, $JsonDir, $LogDir)) {
    $null = New-Item -ItemType Directory -Force -Path $directory
}

if ([IO.Path]::IsPathRooted($SourceDirectory)) {
    $ArtifactDir = $SourceDirectory
} else {
    $ArtifactDir = Join-Path $Workspace $SourceDirectory
}
$ArtifactDir = (Resolve-Path -LiteralPath $ArtifactDir).Path

function Invoke-Logged {
    param(
        [Parameter(Mandatory)][string]$Exe,
        [Parameter(Mandatory)][string[]]$Arguments,
        [Parameter(Mandatory)][string]$Directory,
        [Parameter(Mandatory)][string]$Log
    )
    $before = (Get-Location).Path
    try {
        Set-Location -LiteralPath $Directory
        Write-Host ">>> $Exe $($Arguments -join ' ')"
        & $Exe @Arguments 2>&1 | Tee-Object -FilePath $Log | Out-Host
        if ($LASTEXITCODE -ne 0) {
            throw "$Exe failed with exit code $LASTEXITCODE; see $Log"
        }
    } finally {
        Set-Location -LiteralPath $before
    }
}

if (-not (Test-Path -LiteralPath (Join-Path $Translator 'flake.lock'))) {
    throw 'Vendored rocq2lean is missing. Fetching latest upstream is not allowed.'
}
Invoke-Logged 'dune' @('build', '--root', 'extractor') $Translator (Join-Path $LogDir 'extractor-build.log')
Invoke-Logged 'lake' @('build', 'rocq2lean') $Translator (Join-Path $LogDir 'translator-build.log')

$Extractor = Join-Path $Translator 'extractor/_build/default/bin/main.exe'
$Rocq2Lean = Join-Path $Translator '.lake/build/bin/rocq2lean'
foreach ($binary in @($Extractor, $Rocq2Lean)) {
    if (-not (Test-Path -LiteralPath $binary)) { throw "Missing built tool: $binary" }
}

if (-not $SkipSourceValidation) {
    if (-not (Test-Path -LiteralPath (Join-Path $ArtifactDir 'Makefile'))) {
        throw 'Source Makefile missing. Supply -SkipSourceValidation for other source layouts.'
    }
    Invoke-Logged 'make' @('-C', $ArtifactDir, 'check-no-holes') $Workspace (Join-Path $LogDir 'rocq-no-holes.log')
    Invoke-Logged 'make' @('-C', $ArtifactDir, 'all') $Workspace (Join-Path $LogDir 'rocq-build.log')
    Invoke-Logged 'make' @('-C', $ArtifactDir, 'validate') $Workspace (Join-Path $LogDir 'rocq-kernel.log')
}

$SourcePaths = @($SourceFiles.Split(';', [StringSplitOptions]::RemoveEmptyEntries) | ForEach-Object {
    $name = $_.Trim()
    if ([IO.Path]::IsPathRooted($name)) { $name } else { Join-Path $ArtifactDir $name }
})
if ($SourcePaths.Count -eq 0) { throw 'At least one Rocq source is required.' }
$Inputs = @()
foreach ($source in $SourcePaths) {
    if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
        throw "Missing Rocq source: $source"
    }
    $name = [IO.Path]::GetFileNameWithoutExtension($source)
    $output = Join-Path $JsonDir "$name.json"
    # Run inside the source directory so compiled .vo imports resolve.
    Invoke-Logged $Extractor @('--', $source, $output) $ArtifactDir (Join-Path $LogDir "$name.extract.log")
    $Inputs += $output
}
$SourcePaths | Set-Content -LiteralPath (Join-Path $Out 'sources.txt') -Encoding utf8

# Resolve imported Rocq globals through the checked kernel environment, not
# unchecked handwritten axioms. The resolver is bounded and retains every
# unresolved name for Lean elaboration and the fail-closed coverage gate.
$DependencyDir = Join-Path $Out 'dependencies'
$Resolver = Join-Path $Workspace 'tools/resolve-dependencies.ps1'
& $Resolver -ExtractorPath $Extractor -TranslatorPath $Rocq2Lean -SourcePath $SourcePaths[-1] -InputJsonPaths $Inputs -OutputDirectory $DependencyDir -MaxRounds 3 -MaxRootCount 256
if (-not $?) { throw 'Kernel dependency resolution failed.' }

$ResolvedLean = Join-Path $DependencyDir 'translate-final.lean'
$TranslateLog = Join-Path $DependencyDir 'translate-final.log'
if (-not (Test-Path -LiteralPath $ResolvedLean)) {
    throw 'Dependency resolver exited without creating translated Lean.'
}
$LeanOutput = Join-Path $Out 'All.lean'
Copy-Item -LiteralPath $ResolvedLean -Destination $LeanOutput -Force

# The compiler is the first correctness gate; increasing maxErrors exposes
# independent translation failures rather than hiding all but the first 100.
Invoke-Logged 'lake' @('env', 'lean', '-DmaxErrors=500', $LeanOutput) $Translator (Join-Path $LogDir 'lean.log')

$log = Get-Content -LiteralPath $TranslateLog -Raw
if ($log -notmatch 'rocq2lean:\s+\d+ declaration\(s\).*?;\s+(\d+) untranslated;\s+(\d+) unresolved reference\(s\)') {
    throw 'Translator did not produce the expected declaration/coverage summary.'
}
$untranslated = [int]$Matches[1]
$unresolved = [int]$Matches[2]
$generatedLines = Get-Content -LiteralPath $LeanOutput
$bad = @($generatedLines | Select-String -Pattern 'ROCQ2LEAN-UNTRANSLATED \(', 'ROCQ2LEAN-ASSUMED', '^\s*axiom\s+', '(^|\s)sorry(\s|$)')
$bad | ForEach-Object { Write-Warning $_.Line }
if (-not $AllowPartial -and ($untranslated -ne 0 -or $unresolved -ne 0 -or $bad.Count -ne 0)) {
    throw "Translation incomplete: $untranslated omitted, $unresolved unresolved, $($bad.Count) marked/assumed."
}
@(
    "Translation elaboration succeeded."
    "Untranslated declarations: $untranslated"
    "Unresolved references: $unresolved"
    "Marked/assumed lines: $($bad.Count)"
    'This result alone does NOT prove Rocq-Lean semantic equivalence.'
) | Set-Content -LiteralPath (Join-Path $Out 'translation-status.txt') -Encoding utf8
