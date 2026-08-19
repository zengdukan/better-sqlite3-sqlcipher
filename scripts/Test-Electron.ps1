[CmdletBinding()]
param()

. (Join-Path $PSScriptRoot 'Common.ps1')

$root = Get-RepoRoot
$versions = Get-Versions
$build = Join-Path $root 'build'
$dist = Join-Path $root 'dist'
$appDir = Join-Path $build 'electron-smoke-app'
$report = Join-Path $root 'artifacts\electron-smoke-report-win32-x64.json'
$tgz = Get-ChildItem -LiteralPath $dist -Filter '*.tgz' | Select-Object -First 1
if (-not $tgz) { throw 'Package tgz is missing. Run Package-Windows.ps1 first.' }

Remove-Item -LiteralPath $appDir -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force -Path $appDir | Out-Null
@{
    name = 'sqlcipher-electron-smoke'
    version = '1.0.0'
    private = $true
    main = 'main.js'
} | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $appDir 'package.json') -Encoding utf8
Copy-Item -LiteralPath (Join-Path $root 'test\electron-smoke\main.js') -Destination (Join-Path $appDir 'main.js')

$nodeHome = Join-Path $build "tools\node-v$($versions.nodeVersion)-win-x64"
$npm = Join-Path $nodeHome 'npm.cmd'
$env:Path = "$nodeHome;$env:Path"
Invoke-Checked -FilePath $npm -WorkingDirectory $appDir -ArgumentList @(
    'install', $tgz.FullName, '--offline', '--ignore-scripts', '--no-audit', '--no-fund', '--package-lock=false'
)

$electron = Join-Path $build "tools\electron-v$($versions.electronVersion)-win32-x64\electron.exe"
if (-not (Test-Path -LiteralPath $electron)) { throw 'Offline Electron runtime is missing.' }
$env:SQLCIPHER_TEST_REPORT = $report
$env:ELECTRON_DISABLE_SECURITY_WARNINGS = 'true'
Remove-Item -LiteralPath $report -Force -ErrorAction SilentlyContinue
$stdout = Join-Path $root 'artifacts\electron-stdout-win32-x64.log'
$stderr = Join-Path $root 'artifacts\electron-stderr-win32-x64.log'
Remove-Item -LiteralPath $stdout, $stderr -Force -ErrorAction SilentlyContinue
$previousRunAsNode = [Environment]::GetEnvironmentVariable('ELECTRON_RUN_AS_NODE', 'Process')
$previousTestRunAsNode = [Environment]::GetEnvironmentVariable('SQLCIPHER_TEST_RUN_AS_NODE', 'Process')
try {
    if ($env:GITHUB_ACTIONS -eq 'true') {
        # Electron 42.9.3 aborts in browser startup on the windows-2022 runner
        # before application code executes. Run the smoke script with the same
        # Electron binary's embedded Node instead; the addon does not use any
        # Electron browser APIs, and the report still verifies Electron, Node,
        # N-API, platform, architecture, and the complete SQLCipher behavior.
        [Environment]::SetEnvironmentVariable('ELECTRON_RUN_AS_NODE', '1', 'Process')
        [Environment]::SetEnvironmentVariable('SQLCIPHER_TEST_RUN_AS_NODE', 'true', 'Process')
        $entrypoint = Join-Path $appDir 'main.js'
    }
    else {
        [Environment]::SetEnvironmentVariable('ELECTRON_RUN_AS_NODE', $null, 'Process')
        [Environment]::SetEnvironmentVariable('SQLCIPHER_TEST_RUN_AS_NODE', $null, 'Process')
        $entrypoint = $appDir
    }
    Write-Host "> $electron $entrypoint"
    $process = Start-Process -FilePath $electron -ArgumentList @("`"$entrypoint`"") -WorkingDirectory $appDir -WindowStyle Hidden -RedirectStandardOutput $stdout -RedirectStandardError $stderr -Wait -PassThru
}
finally {
    [Environment]::SetEnvironmentVariable('ELECTRON_RUN_AS_NODE', $previousRunAsNode, 'Process')
    [Environment]::SetEnvironmentVariable('SQLCIPHER_TEST_RUN_AS_NODE', $previousTestRunAsNode, 'Process')
}
if ($process.ExitCode -ne 0) {
    $stdoutDetails = if (Test-Path -LiteralPath $stdout) { Get-Content -LiteralPath $stdout -Raw } else { '' }
    $stderrDetails = if (Test-Path -LiteralPath $stderr) { Get-Content -LiteralPath $stderr -Raw } else { '' }
    throw "Electron smoke test exited with code $($process.ExitCode).`nstdout:`n$stdoutDetails`nstderr:`n$stderrDetails"
}
if (-not (Test-Path -LiteralPath $report)) { throw 'Electron smoke test did not produce its report.' }
$result = Get-Content -LiteralPath $report -Raw | ConvertFrom-Json
if (
    -not $result.ok -or
    $result.electron -ne $versions.electronVersion -or
    $result.node -ne $versions.nodeVersion -or
    [int]$result.napi -ne [int]$versions.napiVersion -or
    $result.platform -ne 'win32' -or
    $result.arch -ne 'x64' -or
    $result.cipherProvider -ne 'openssl'
) {
    throw 'Electron smoke test report contains unexpected values.'
}
Write-Host (Get-Content -LiteralPath $report -Raw)
