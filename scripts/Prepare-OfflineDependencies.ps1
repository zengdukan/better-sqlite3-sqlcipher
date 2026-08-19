[CmdletBinding()]
param([switch]$Force)

. (Join-Path $PSScriptRoot 'Common.ps1')

$root = Get-RepoRoot
$versions = Get-Versions
$lock = Get-Content -LiteralPath (Join-Path $root 'config\offline-inputs.json') -Raw | ConvertFrom-Json
$offline = Join-Path $root 'third_party\offline'
$ProgressPreference = 'SilentlyContinue'
New-Item -ItemType Directory -Force -Path $offline | Out-Null

# Clean interrupted downloads and obsolete files from older dependency layouts.
foreach ($obsolete in @(
    'Locale-Maketext-Guts.pm',
    'Locale-Maketext-GutsLoader.pm',
    'Locale-Maketext-Simple.pm',
    'Locale-Maketext.pm'
)) {
    Remove-Item -LiteralPath (Join-Path $offline $obsolete) -Force -ErrorAction SilentlyContinue
}

foreach ($item in $lock.files) {
    $destination = Join-Path $offline $item.name
    $valid = $false
    if ((Test-Path -LiteralPath $destination) -and -not $Force) {
        try {
            Assert-Sha256 -Path $destination -Expected $item.sha256
            $valid = $true
        }
        catch { Write-Warning $_ }
    }
    if (-not $valid) {
        Write-Host "Downloading $($item.url)"
        $partial = "$destination.partial"
        Remove-Item -LiteralPath $partial -Force -ErrorAction SilentlyContinue
        Invoke-WebRequest -UseBasicParsing -Uri $item.url -OutFile $partial
        Assert-Sha256 -Path $partial -Expected $item.sha256
        Move-Item -LiteralPath $partial -Destination $destination -Force
    }
    Remove-Item -LiteralPath "$destination.partial" -Force -ErrorAction SilentlyContinue
}

$toolsArchive = Join-Path $offline "npm-tools-node-gyp-$($versions.nodeGypVersion).zip"
if ($Force -or -not (Test-Path -LiteralPath $toolsArchive)) {
    $work = Join-Path $offline 'npm-tools-work'
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Force -Path $work | Out-Null

    $nodeArchive = Join-Path $offline "node-v$($versions.nodeVersion)-win-x64.zip"
    Expand-Archive -LiteralPath $nodeArchive -DestinationPath $work -Force
    $nodeHome = Join-Path $work "node-v$($versions.nodeVersion)-win-x64"
    $npm = Join-Path $nodeHome 'npm.cmd'
    $tools = Join-Path $work 'npm-tools'
    New-Item -ItemType Directory -Force -Path $tools | Out-Null
    Push-Location $tools
    try {
        & $npm init --yes | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'npm init failed.' }
        & $npm install --ignore-scripts --no-audit --no-fund --save-exact "node-gyp@$($versions.nodeGypVersion)" "node-addon-api@$($versions.nodeAddonApiVersion)"
        if ($LASTEXITCODE -ne 0) { throw 'Preparing the offline npm tool tree failed.' }
    }
    finally { Pop-Location }

    Compress-Archive -Path (Join-Path $tools '*') -DestinationPath $toolsArchive -CompressionLevel Optimal -Force
    Remove-Item -LiteralPath $work -Recurse -Force
}

$manifestFiles = @()
foreach ($item in $lock.files) {
    $manifestFiles += [ordered]@{ name = $item.name; sha256 = $item.sha256 }
}
$manifestFiles += [ordered]@{
    name = [IO.Path]::GetFileName($toolsArchive)
    sha256 = (Get-FileHash -LiteralPath $toolsArchive -Algorithm SHA256).Hash.ToLowerInvariant()
}
$manifest = [ordered]@{
    schemaVersion = 1
    generatedAtUtc = [DateTime]::UtcNow.ToString('o')
    electronVersion = $versions.electronVersion
    nodeVersion = $versions.nodeVersion
    files = $manifestFiles
}
$manifest | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $offline 'manifest.json') -Encoding utf8

& (Join-Path $PSScriptRoot 'Verify-OfflineDependencies.ps1')
Write-Host "Offline inputs are ready in $offline"
