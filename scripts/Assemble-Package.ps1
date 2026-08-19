[CmdletBinding()]
param([Parameter(Mandatory = $true)][string]$NativeArtifacts)

. (Join-Path $PSScriptRoot 'Common.ps1')

$root = Get-RepoRoot
$versions = Get-Versions
$nativeRoot = (Resolve-Path -LiteralPath $NativeArtifacts).Path
$assembly = Join-Path $root 'build/assembly'
$packageRoot = Join-Path $assembly 'package'
$tools = Join-Path $assembly 'tools'
$dist = Join-Path $root 'dist'
$artifacts = Join-Path $root 'artifacts'
$offline = Join-Path $root 'third_party/offline'
Remove-Item -LiteralPath $assembly, $dist, $artifacts -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force -Path $assembly, $tools, $dist, $artifacts | Out-Null

Invoke-Checked -FilePath 'tar' -ArgumentList @('-xf', (Join-Path $root "third_party/better-sqlite3-$($versions.betterSqlite3Version).tgz"), '-C', $assembly)
Move-Item -LiteralPath (Join-Path $assembly 'package') -Destination (Join-Path $assembly 'package-source')
$packageRoot = Join-Path $assembly 'package-source'
Copy-Item -LiteralPath (Join-Path $root 'overlays/better-sqlite3/lib/binding.js') -Destination (Join-Path $packageRoot 'lib/binding.js') -Force

$nodeArchive = Join-Path $offline "node-v$($versions.nodeVersion)-linux-x64.tar.gz"
Invoke-Checked -FilePath 'tar' -ArgumentList @('-xzf', $nodeArchive, '-C', $tools)
$nodeHome = Join-Path $tools "node-v$($versions.nodeVersion)-linux-x64"
$node = Join-Path $nodeHome 'bin/node'
$npm = Join-Path $nodeHome 'bin/npm'
Invoke-Checked -FilePath $node -ArgumentList @(
    (Join-Path $PSScriptRoot 'Configure-Package.js'),
    $packageRoot,
    (Join-Path $root 'config/versions.json')
)

$prebuilds = Join-Path $packageRoot 'prebuilds'
$licenses = Join-Path $packageRoot 'licenses'
Remove-Item -LiteralPath $prebuilds -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force -Path $prebuilds, $licenses | Out-Null
foreach ($target in $versions.targets) {
    $matches = @(Get-ChildItem -LiteralPath $nativeRoot -Recurse -File -Filter "$target.node")
    if ($matches.Count -ne 1) { throw "Expected exactly one $target.node, found $($matches.Count)." }
    Copy-Item -LiteralPath $matches[0].FullName -Destination (Join-Path $prebuilds "$target.node") -Force
}

$sqlcipherExtract = Join-Path $assembly 'sqlcipher-license'
$opensslExtract = Join-Path $assembly 'openssl-license'
New-Item -ItemType Directory -Force -Path $sqlcipherExtract, $opensslExtract | Out-Null
Invoke-Checked -FilePath 'tar' -ArgumentList @('-xf', (Join-Path $root "third_party/sqlcipher-$($versions.sqlcipherVersion).tar.gz"), '-C', $sqlcipherExtract)
Invoke-Checked -FilePath 'tar' -ArgumentList @('-xf', (Join-Path $root "third_party/openssl-$($versions.opensslVersion).tar.gz"), '-C', $opensslExtract)
$sqlcipherRoot = Join-Path $sqlcipherExtract "sqlcipher-$($versions.sqlcipherVersion)"
$opensslRoot = Join-Path $opensslExtract "openssl-$($versions.opensslVersion)"
Copy-Item -LiteralPath (Join-Path $root 'overlays/better-sqlite3/THIRD_PARTY_NOTICES.md') -Destination (Join-Path $packageRoot 'THIRD_PARTY_NOTICES.md') -Force
Copy-Item -LiteralPath (Join-Path $packageRoot 'LICENSE') -Destination (Join-Path $licenses 'better-sqlite3-MIT.txt') -Force
Copy-Item -LiteralPath (Join-Path $sqlcipherRoot 'LICENSE.txt') -Destination (Join-Path $licenses 'SQLCipher.txt') -Force
Copy-Item -LiteralPath (Join-Path $sqlcipherRoot 'SQLITE_LICENSE.md') -Destination (Join-Path $licenses 'SQLite.md') -Force
Copy-Item -LiteralPath (Join-Path $opensslRoot 'LICENSE.txt') -Destination (Join-Path $licenses 'OpenSSL-Apache-2.0.txt') -Force

$manifest = Join-Path $packageRoot 'BUILD-MANIFEST.json'
Invoke-Checked -FilePath $node -ArgumentList @(
    (Join-Path $PSScriptRoot 'Write-AggregateManifest.js'),
    (Join-Path $root 'config/versions.json'),
    $nativeRoot,
    $manifest
)
Copy-Item -LiteralPath $manifest -Destination (Join-Path $artifacts 'BUILD-MANIFEST.json') -Force

$env:Path = "$(Join-Path $nodeHome 'bin')$([IO.Path]::PathSeparator)$env:Path"
Invoke-Checked -FilePath $npm -WorkingDirectory $packageRoot -ArgumentList @('pack', '--ignore-scripts', '--offline', '--no-audit', '--pack-destination', $dist)
$tgz = @(Get-ChildItem -LiteralPath $dist -File -Filter '*.tgz')
if ($tgz.Count -ne 1) { throw "Expected exactly one package tgz, found $($tgz.Count)." }
$entries = @(& tar -tf $tgz[0].FullName)
if ($LASTEXITCODE -ne 0) { throw 'Unable to inspect final package.' }
foreach ($target in $versions.targets) {
    if ($entries -notcontains "package/prebuilds/$target.node") { throw "Final package is missing $target.node." }
}
$nativeEntries = @($entries | Where-Object { $_ -like 'package/prebuilds/*.node' })
if ($nativeEntries.Count -ne $versions.targets.Count) { throw 'Final package contains an unexpected native prebuild.' }
if (@($entries | Where-Object { $_ -like 'package/build/*' -or $_ -like 'package/node_modules/*' }).Count -gt 0) {
    throw 'Final package contains build or node_modules files.'
}
$hash = (Get-FileHash -LiteralPath $tgz[0].FullName -Algorithm SHA256).Hash.ToLowerInvariant()
"$hash *$($tgz[0].Name)" | Set-Content -LiteralPath (Join-Path $dist 'SHA256SUMS') -Encoding ascii
Write-Host "Assembled $($tgz[0].FullName)"
