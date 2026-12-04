#requires -Version 7.2
<#
.SYNOPSIS
  Resolve foreign Rocq kernel references by extracting checked declarations.
.DESCRIPTION
  Bounded, fail-closed when an extractor fails. This utility only builds a
  translated dependency closure; it does not assert Lean kernel elaboration
  or cross-system semantic equivalence.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$ExtractorPath,
    [Parameter(Mandatory)][string]$TranslatorPath,
    [Parameter(Mandatory)][string]$SourcePath,
    [Parameter(Mandatory)][string[]]$InputJsonPaths,
    [Parameter(Mandatory)][string]$OutputDirectory,
    [ValidateRange(1, 10)][int]$MaxRounds = 3,
    [ValidateRange(1, 4096)][int]$MaxRootCount = 256
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false

$ExtractorPath = (Resolve-Path -LiteralPath $ExtractorPath).Path
$TranslatorPath = (Resolve-Path -LiteralPath $TranslatorPath).Path
$SourcePath = (Resolve-Path -LiteralPath $SourcePath).Path
$allInputs = [System.Collections.Generic.List[string]]::new()
foreach ($item in $InputJsonPaths) {
    $allInputs.Add((Resolve-Path -LiteralPath $item).Path)
}
if ($allInputs.Count -eq 0) { throw 'At least one JSON input is required.' }
$null = New-Item -Path $OutputDirectory -ItemType Directory -Force
$OutputDirectory = (Resolve-Path -LiteralPath $OutputDirectory).Path
$attempted = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)

function Invoke-NativeLog {
    param(
        [Parameter(Mandatory)][string]$Executable,
        [Parameter(Mandatory)][string[]]$Argv,
        [Parameter(Mandatory)][string]$WorkingDirectory,
        [Parameter(Mandatory)][string]$LogPath
    )
    Push-Location -LiteralPath $WorkingDirectory
    try {
        & $Executable @Argv 2>&1 | Tee-Object -FilePath $LogPath | Out-Host
        if ($LASTEXITCODE -ne 0) {
            throw "$Executable exited $LASTEXITCODE; see $LogPath"
        }
    }
    finally { Pop-Location }
}

$finalLean = Join-Path $OutputDirectory 'translate-final.lean'
$finalLog = Join-Path $OutputDirectory 'translate-final.log'
$baseDir = Split-Path -Parent $SourcePath
$translatorDir = Split-Path -Parent $TranslatorPath
$unresolved = @()

for ($round = 0; $round -le $MaxRounds; $round++) {
    $arguments = @('--join', $finalLean) + $allInputs.ToArray()
    Invoke-NativeLog -Executable $TranslatorPath -Argv $arguments -WorkingDirectory $translatorDir -LogPath $finalLog
    $log = Get-Content -LiteralPath $finalLog -Raw
    $log = [regex]::Replace($log, '\x1b\[[0-9;]*m', '')
    $unresolved = @(
        [regex]::Matches($log, '(?m)^[ \t]*unresolved:[ \t]*(\S+)') |
            ForEach-Object { $_.Groups[1].Value } |
            Sort-Object -Unique
    )
    Write-Host "Dependency pass $($round): $($unresolved.Count) unresolved references"

    if ($unresolved.Count -eq 0) { break }
    if ($round -ge $MaxRounds) { break }

    # Multiple constructor references share one Rocq mutual inductive block.
    $newRoots = [System.Collections.Generic.List[string]]::new()
    foreach ($name in $unresolved) {
        $base = ($name -split '#', 2)[0]
        if ($attempted.Add($base)) { $newRoots.Add($base) }
    }
    if ($newRoots.Count -eq 0) { break }
    if ($attempted.Count -gt $MaxRootCount) {
        throw "Exceeded imported-dependency limit ($MaxRootCount). Import nothing unchecked."
    }

    $next = $round + 1
    $manifest = Join-Path $OutputDirectory "roots-$next.txt"
    $imported = Join-Path $OutputDirectory "imported-$next.json"
    $extractLog = Join-Path $OutputDirectory "extract-$next.log"
    Set-Content -LiteralPath $manifest -Value $newRoots.ToArray() -Encoding utf8
    Invoke-NativeLog -Executable $ExtractorPath -Argv @('--', $SourcePath, $imported, '--dependency-roots', $manifest) -WorkingDirectory $baseDir -LogPath $extractLog
    $json = Get-Content -LiteralPath $imported -Raw | ConvertFrom-Json
    if (@($json.declarations).Count -ne $newRoots.Count) {
        throw "Dependency extractor returned $(@($json.declarations).Count) declarations for $($newRoots.Count) distinct roots."
    }
    foreach ($decl in $json.declarations) {
        if ($decl.kind -eq 'error' -or $decl.kind -eq 'absorbed') {
            throw "Dependency $($decl.name) failed to export: $($decl.why)"
        }
    }
    $allInputs.Add($imported)
}

$summary = [ordered]@{
    source = $SourcePath
    inputs = $allInputs.ToArray()
    imported_roots = $attempted.Count
    unresolved = $unresolved
    elaborated = $false
    equivalent = $false
}
$summary | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $OutputDirectory 'closure-status.json') -Encoding utf8
if ($unresolved.Count -gt 0) {
    Write-Warning "Closure incomplete ($($unresolved.Count) unresolved). Generated Lean must not be certified."
} else {
    Write-Host 'No unresolved globals in the generated IR; Lean elaboration is still required.'
}
