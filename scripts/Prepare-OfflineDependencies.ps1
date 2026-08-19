[CmdletBinding()]
param([switch]$Force)

. (Join-Path $PSScriptRoot 'Common.ps1')

$root = Get-RepoRoot
$versions = Get-Versions
$lock = Get-Content -LiteralPath (Join-Path $root 'config/offline-inputs.json') -Raw | ConvertFrom-Json
if ($lock.schemaVersion -ne 2) { throw 'config/offline-inputs.json must use schemaVersion 2.' }
$offline = Join-Path $root 'third_party/offline'
$ProgressPreference = 'SilentlyContinue'
New-Item -ItemType Directory -Force -Path $offline | Out-Null

function Receive-LockedFile {
    param(
        [Parameter(Mandatory = $true)][string]$Uri,
        [Parameter(Mandatory = $true)][string]$Destination,
        [Parameter(Mandatory = $true)][string]$Sha256
    )
    $partial = "$Destination.partial"
    for ($attempt = 1; $attempt -le 5; $attempt++) {
        try {
            Remove-Item -LiteralPath $partial -Force -ErrorAction SilentlyContinue
            Invoke-WebRequest -UseBasicParsing -Uri $Uri -OutFile $partial -TimeoutSec 600
            Assert-Sha256 -Path $partial -Expected $Sha256
            Move-Item -LiteralPath $partial -Destination $Destination -Force
            return
        }
        catch {
            Remove-Item -LiteralPath $partial -Force -ErrorAction SilentlyContinue
            if ($attempt -eq 5) { throw }
            Write-Warning "Download attempt $attempt failed for $Uri. Retrying in 5 seconds. $($_.Exception.Message)"
            Start-Sleep -Seconds 5
        }
    }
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
        Receive-LockedFile -Uri $item.url -Destination $destination -Sha256 $item.sha256
    }
    Remove-Item -LiteralPath "$destination.partial" -Force -ErrorAction SilentlyContinue
}

$toolsItem = @($lock.generatedFiles | Where-Object { $_.name -eq "npm-tools-node-gyp-$($versions.nodeGypVersion).zip" })
if ($toolsItem.Count -ne 1) { throw 'The generated npm tools lock entry is missing.' }
$toolsArchive = Join-Path $offline $toolsItem[0].name
$toolsValid = $false
if (Test-Path -LiteralPath $toolsArchive) {
    try {
        Assert-Sha256 -Path $toolsArchive -Expected $toolsItem[0].sha256
        $toolsValid = $true
    }
    catch { Write-Warning $_ }
}
if (-not $toolsValid) {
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
    Assert-Sha256 -Path $toolsArchive -Expected $toolsItem[0].sha256
}

$manifestFiles = @()
foreach ($item in @($lock.files) + @($lock.generatedFiles)) {
    $manifestFiles += [ordered]@{
        name = $item.name
        sha256 = $item.sha256
        targets = @($item.targets)
    }
}
$manifest = [ordered]@{
    schemaVersion = 2
    generatedAtUtc = [DateTime]::UtcNow.ToString('o')
    electronVersion = $versions.electronVersion
    nodeVersion = $versions.nodeVersion
    files = $manifestFiles
}
$manifest | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $offline 'manifest.json') -Encoding utf8

& (Join-Path $PSScriptRoot 'Verify-OfflineDependencies.ps1') -All
Write-Host "Offline inputs are ready in $offline"
