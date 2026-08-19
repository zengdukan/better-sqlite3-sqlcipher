[CmdletBinding()]
param(
    [ValidateSet('win32-x64', 'darwin-x64', 'darwin-arm64', 'linux-x64', 'linux-arm64')]
    [string]$Target,
    [switch]$All
)

. (Join-Path $PSScriptRoot 'Common.ps1')

$root = Get-RepoRoot
$offline = Join-Path $root 'third_party/offline'
$lockPath = Join-Path $root 'config/offline-inputs.json'
$manifestPath = Join-Path $offline 'manifest.json'
if (-not (Test-Path -LiteralPath $manifestPath)) {
    throw "Offline manifest is missing. Run scripts/Prepare-OfflineDependencies.ps1 first."
}

$lock = Get-Content -LiteralPath $lockPath -Raw | ConvertFrom-Json
$manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
if ($lock.schemaVersion -ne 2 -or $manifest.schemaVersion -ne 2) {
    throw 'Offline lock and manifest must both use schemaVersion 2.'
}

$selectedTargets = if ($All -or -not $Target) { @('common') + @(Get-Versions).targets } else { @('common', $Target) }
$expected = @($lock.files) + @($lock.generatedFiles)
$expected = @($expected | Where-Object {
    $itemTargets = @($_.targets)
    @($itemTargets | Where-Object { $selectedTargets -contains $_ }).Count -gt 0
})

foreach ($item in $expected) {
    $manifestItem = @($manifest.files | Where-Object { $_.name -eq $item.name })
    if ($manifestItem.Count -ne 1) { throw "Offline manifest must contain exactly one entry for $($item.name)." }
    if ($manifestItem[0].sha256.ToLowerInvariant() -ne $item.sha256.ToLowerInvariant()) {
        throw "Offline manifest hash does not match config for $($item.name)."
    }
    Assert-Sha256 -Path (Join-Path $offline $item.name) -Expected $item.sha256
    Write-Host "verified $($item.name)"
}

$label = if ($All -or -not $Target) { 'all targets' } else { $Target }
Write-Host "Offline inputs for $label passed SHA-256 verification."
