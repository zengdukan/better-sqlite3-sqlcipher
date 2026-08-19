[CmdletBinding()]
param([switch]$Rebuild)

$ErrorActionPreference = 'Stop'
& (Join-Path $PSScriptRoot 'Verify-OfflineDependencies.ps1') -Target 'win32-x64'
& (Join-Path $PSScriptRoot 'Prepare-Sources.ps1') -Clean
& (Join-Path $PSScriptRoot 'Build-Windows.ps1') -Rebuild:$Rebuild
& (Join-Path $PSScriptRoot 'Package-Windows.ps1')
& (Join-Path $PSScriptRoot 'Test-Electron.ps1')
Write-Host 'win32-x64 @notera/sqlcipher package completed successfully.'
