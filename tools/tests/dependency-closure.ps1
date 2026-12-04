#requires -Version 7.2
[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$vendored = Join-Path $root 'vendor/rocq2lean'
$extractor = Join-Path $vendored 'extractor/_build/default/bin/main.exe'
$translator = Join-Path $vendored '.lake/build/bin/rocq2lean'
$source = Join-Path $vendored 'tests/dependencies/nodup.v'
$json = Join-Path $vendored 'build/dependency-source.json'
$outputDir = Join-Path $root 'migration/closure-regression'
New-Item -ItemType Directory -Force -Path $outputDir | Out-Null
if (-not (Test-Path -LiteralPath $json)) {
    throw 'The vendored extractor test must run first.'
}
$resolver = Join-Path $root 'tools/resolve-dependencies.ps1'
if (-not (Test-Path -LiteralPath $resolver)) {
    throw 'Missing automatic kernel dependency resolver.'
}
& $resolver -ExtractorPath $extractor -TranslatorPath $translator -SourcePath $source -InputJsonPaths @($json) -OutputDirectory $outputDir -MaxRounds 3
if ($LASTEXITCODE -ne 0) { throw "Resolver failed with exit code $LASTEXITCODE" }
$manifest = Join-Path $outputDir 'roots-1.txt'
$imported = Join-Path $outputDir 'imported-1.json'
$report = Join-Path $outputDir 'translate-final.log'
foreach ($file in @($manifest, $imported, $report)) {
    if (-not (Test-Path -LiteralPath $file)) { throw "Resolver did not write $file" }
}
$roots = Get-Content -LiteralPath $manifest -Raw
if ($roots -notmatch 'Stdlib\.Lists\.List\.NoDup') {
    throw 'Resolver never requested imported NoDup.'
}
$decls = Get-Content -Raw -LiteralPath $imported | ConvertFrom-Json
if (-not @($decls.declarations | Where-Object { $_.name -eq 'Stdlib.Lists.List.NoDup' }).Count) {
    throw 'Resolver failed to extract NoDup from Rocq.'
}
$logs = Get-Content -Raw -LiteralPath $report
if ($logs -match 'unresolved:\s+Stdlib.Lists.List.NoDup') {
    throw 'NoDup remains unresolved after dependency extraction.'
}
Write-Host 'PASS: dependency closure extracted the Rocq NoDup kernel declaration'
