[CmdletBinding()]
param()

. (Join-Path $PSScriptRoot 'Common.ps1')

$root = Get-RepoRoot
$offline = Join-Path $root 'third_party\offline'
$manifestPath = Join-Path $offline 'manifest.json'
if (-not (Test-Path -LiteralPath $manifestPath)) {
    throw "Offline manifest is missing. Run scripts/Prepare-OfflineDependencies.ps1 first."
}
$manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
foreach ($item in $manifest.files) {
    Assert-Sha256 -Path (Join-Path $offline $item.name) -Expected $item.sha256
    Write-Host "verified $($item.name)"
}
Write-Host 'All offline inputs passed SHA-256 verification.'

