[CmdletBinding()]
param()

. (Join-Path $PSScriptRoot 'Common.ps1')

$root = Get-RepoRoot
$versions = Get-Versions
$build = Join-Path $root 'build'
$better = Join-Path $build 'src\better-sqlite3'
$addon = Join-Path $better 'build\Release\better_sqlite3.node'
$dist = Join-Path $root 'dist'
$artifacts = Join-Path $root 'artifacts'
if (-not (Test-Path -LiteralPath $addon)) { throw 'Build output is missing. Run Build-Windows.ps1 first.' }

$vsPath = Import-VisualStudioEnvironment
$dumpbin = Get-CommandPath @('dumpbin.exe')
$nodeHome = Join-Path $build "tools\node-v$($versions.nodeVersion)-win-x64"
$env:Path = "$nodeHome;$env:Path"
$npm = Join-Path $nodeHome 'npm.cmd'

Remove-Item -LiteralPath $dist, $artifacts -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force -Path $dist, $artifacts, (Join-Path $better 'prebuilds'), (Join-Path $better 'licenses') | Out-Null
Copy-Item -LiteralPath $addon -Destination (Join-Path $better 'prebuilds\win32-x64.node') -Force
Copy-Item -LiteralPath (Join-Path $root 'overlays\better-sqlite3\THIRD_PARTY_NOTICES.md') -Destination (Join-Path $better 'THIRD_PARTY_NOTICES.md') -Force
Copy-Item -LiteralPath (Join-Path $better 'LICENSE') -Destination (Join-Path $better 'licenses\better-sqlite3-MIT.txt') -Force
Copy-Item -LiteralPath (Join-Path $build 'src\sqlcipher\LICENSE.txt') -Destination (Join-Path $better 'licenses\SQLCipher.txt') -Force
Copy-Item -LiteralPath (Join-Path $build 'src\sqlcipher\SQLITE_LICENSE.md') -Destination (Join-Path $better 'licenses\SQLite.md') -Force
Copy-Item -LiteralPath (Join-Path $build 'src\openssl\LICENSE.txt') -Destination (Join-Path $better 'licenses\OpenSSL-Apache-2.0.txt') -Force

$clPath = (Get-Command cl.exe).Source
$clVersion = (Get-Item -LiteralPath $clPath).VersionInfo.FileVersion
$buildManifest = [ordered]@{
    schemaVersion = 1
    package = "$($versions.packageName)@$($versions.packageVersion)"
    target = 'electron-v42.9.3-win32-x64'
    napi = $versions.napiVersion
    sources = [ordered]@{
        betterSqlite3 = $versions.betterSqlite3Version
        sqlcipher = $versions.sqlcipherVersion
        openssl = $versions.opensslVersion
    }
    toolchain = [ordered]@{
        visualStudio = $vsPath
        compiler = $clVersion
        node = $versions.nodeVersion
        nodeGyp = $versions.nodeGypVersion
        nodeAddonApi = $versions.nodeAddonApiVersion
    }
    crypto = [ordered]@{
        provider = 'OpenSSL'
        linkage = 'static'
        assembly = 'disabled'
        runtimeLibrary = '/MT'
    }
}
$manifestJson = $buildManifest | ConvertTo-Json -Depth 8
$manifestJson | Set-Content -LiteralPath (Join-Path $better 'BUILD-MANIFEST.json') -Encoding utf8
$manifestJson | Set-Content -LiteralPath (Join-Path $artifacts 'BUILD-MANIFEST.json') -Encoding utf8

$packagePath = Join-Path $better 'package.json'
$package = Get-Content -LiteralPath $packagePath -Raw | ConvertFrom-Json
$package.files = @('lib/**', 'prebuilds/win32-x64.node', 'BUILD-MANIFEST.json', 'THIRD_PARTY_NOTICES.md', 'licenses/**')
$package | Add-Member -MemberType NoteProperty -Name os -Value @('win32') -Force
$package | Add-Member -MemberType NoteProperty -Name cpu -Value @('x64') -Force
$package | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $packagePath -Encoding utf8

$dependencyOutput = & $dumpbin /dependents (Join-Path $better 'prebuilds\win32-x64.node') 2>&1
if ($LASTEXITCODE -ne 0) { throw 'dumpbin dependency inspection failed.' }
$dependencyOutput | Set-Content -LiteralPath (Join-Path $artifacts 'dumpbin-dependents.txt') -Encoding utf8
if (($dependencyOutput | Out-String) -match '(?i)(libcrypto|libssl)[^\s]*\.dll') {
    throw 'The native addon unexpectedly depends on an OpenSSL DLL.'
}

Invoke-Checked -FilePath $npm -WorkingDirectory $better -ArgumentList @('pack', '--ignore-scripts', '--offline', '--no-audit', '--pack-destination', $dist)
$tgz = Get-ChildItem -LiteralPath $dist -Filter '*.tgz' | Select-Object -First 1
if (-not $tgz) { throw 'npm pack did not produce a tgz.' }
$entries = & tar.exe -tf $tgz.FullName
if ($LASTEXITCODE -ne 0 -or $entries -notcontains 'package/prebuilds/win32-x64.node') {
    throw 'The final package does not contain prebuilds/win32-x64.node.'
}
$hash = (Get-FileHash -LiteralPath $tgz.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
"$hash *$($tgz.Name)" | Set-Content -LiteralPath (Join-Path $dist 'SHA256SUMS') -Encoding ascii
Write-Host "Packaged $($tgz.FullName)"
