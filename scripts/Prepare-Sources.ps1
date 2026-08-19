[CmdletBinding()]
param([switch]$Clean)

. (Join-Path $PSScriptRoot 'Common.ps1')

$root = Get-RepoRoot
$versions = Get-Versions
$build = Join-Path $root 'build'
$src = Join-Path $build 'src'
$tools = Join-Path $build 'tools'
$offline = Join-Path $root 'third_party\offline'

& (Join-Path $PSScriptRoot 'Verify-OfflineDependencies.ps1')
if ($Clean) { Remove-Item -LiteralPath $build -Recurse -Force -ErrorAction SilentlyContinue }
New-Item -ItemType Directory -Force -Path $src, $tools | Out-Null

$sourceArchives = @(
    @{ Name = "better-sqlite3-$($versions.betterSqlite3Version).tgz"; Hash = '77e0513dc1a469fb3bceec4c7fb5ad3f403109787eda05be047ec17fd56868cb' },
    @{ Name = "sqlcipher-$($versions.sqlcipherVersion).tar.gz"; Hash = 'fd2701fe77c7794e2b2eb6b5d60ac634fe59903a0ccdf840432952c2e3aa7e1e' },
    @{ Name = "openssl-$($versions.opensslVersion).tar.gz"; Hash = 'a8c0d28a529ca480f9f36cf5792e2cd21984552a3c8e4aa11a24aa31aeac98e8' }
)
foreach ($archive in $sourceArchives) {
    Assert-Sha256 -Path (Join-Path $root "third_party\$($archive.Name)") -Expected $archive.Hash
}

$better = Join-Path $src 'better-sqlite3'
$sqlcipher = Join-Path $src 'sqlcipher'
$openssl = Join-Path $src 'openssl'
Remove-Item -LiteralPath $better, $sqlcipher, $openssl -Recurse -Force -ErrorAction SilentlyContinue

Invoke-Checked -FilePath 'tar.exe' -ArgumentList @('-xf', (Join-Path $root "third_party\better-sqlite3-$($versions.betterSqlite3Version).tgz"), '-C', $src)
Move-Item -LiteralPath (Join-Path $src 'package') -Destination $better
Invoke-Checked -FilePath 'tar.exe' -ArgumentList @('-xf', (Join-Path $root "third_party\sqlcipher-$($versions.sqlcipherVersion).tar.gz"), '-C', $src)
Move-Item -LiteralPath (Join-Path $src "sqlcipher-$($versions.sqlcipherVersion)") -Destination $sqlcipher
Invoke-Checked -FilePath 'tar.exe' -ArgumentList @('-xf', (Join-Path $root "third_party\openssl-$($versions.opensslVersion).tar.gz"), '-C', $src)
Move-Item -LiteralPath (Join-Path $src "openssl-$($versions.opensslVersion)") -Destination $openssl

Copy-Item -LiteralPath (Join-Path $root 'overlays\better-sqlite3\binding.gyp') -Destination (Join-Path $better 'binding.gyp') -Force
Copy-Item -LiteralPath (Join-Path $root 'overlays\better-sqlite3\deps\common.gypi') -Destination (Join-Path $better 'deps\common.gypi') -Force
Copy-Item -LiteralPath (Join-Path $root 'overlays\better-sqlite3\deps\sqlite3.gyp') -Destination (Join-Path $better 'deps\sqlite3.gyp') -Force
Copy-Item -LiteralPath (Join-Path $root 'overlays\better-sqlite3\lib\binding.js') -Destination (Join-Path $better 'lib\binding.js') -Force

$packagePath = Join-Path $better 'package.json'
$package = Get-Content -LiteralPath $packagePath -Raw | ConvertFrom-Json
$package.name = $versions.packageName
$package.version = $versions.packageVersion
$package.description = 'better-sqlite3 with statically linked SQLCipher and OpenSSL for Electron'
$package.dependencies = [ordered]@{}
$package.devDependencies = [ordered]@{}
$package.scripts = [ordered]@{}
$package | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $packagePath -Encoding utf8

$toolsHome = Join-Path $tools 'npm-tools'
Remove-Item -LiteralPath $toolsHome -Recurse -Force -ErrorAction SilentlyContinue
Expand-Archive -LiteralPath (Join-Path $offline "npm-tools-node-gyp-$($versions.nodeGypVersion).zip") -DestinationPath $toolsHome -Force
New-Item -ItemType Directory -Force -Path (Join-Path $better 'node_modules') | Out-Null
Copy-Item -LiteralPath (Join-Path $toolsHome 'node_modules\node-addon-api') -Destination (Join-Path $better 'node_modules\node-addon-api') -Recurse -Force

$nodeHome = Join-Path $tools "node-v$($versions.nodeVersion)-win-x64"
Remove-Item -LiteralPath $nodeHome -Recurse -Force -ErrorAction SilentlyContinue
Expand-Archive -LiteralPath (Join-Path $offline "node-v$($versions.nodeVersion)-win-x64.zip") -DestinationPath $tools -Force

$headers = Join-Path $tools "electron-v$($versions.electronVersion)-headers"
Remove-Item -LiteralPath $headers -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force -Path $headers | Out-Null
Invoke-Checked -FilePath 'tar.exe' -ArgumentList @('-xf', (Join-Path $offline "electron-headers-v$($versions.electronVersion).tar.gz"), '-C', $headers, '--strip-components=1')
New-Item -ItemType Directory -Force -Path (Join-Path $headers 'Release'), (Join-Path $headers 'x64') | Out-Null
Copy-Item -LiteralPath (Join-Path $offline "electron-node-v$($versions.electronVersion)-win-x64.lib") -Destination (Join-Path $headers 'Release\node.lib') -Force
Copy-Item -LiteralPath (Join-Path $offline "electron-node-v$($versions.electronVersion)-win-x64.lib") -Destination (Join-Path $headers 'x64\node.lib') -Force

$electron = Join-Path $tools "electron-v$($versions.electronVersion)-win32-x64"
Remove-Item -LiteralPath $electron -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force -Path $electron | Out-Null
Expand-Archive -LiteralPath (Join-Path $offline "electron-v$($versions.electronVersion)-win32-x64.zip") -DestinationPath $electron -Force

$perlHome = Join-Path $tools "strawberry-perl-$($versions.perlVersion)"
Remove-Item -LiteralPath $perlHome -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force -Path $perlHome | Out-Null
Expand-Archive -LiteralPath (Join-Path $offline "strawberry-perl-$($versions.perlVersion)-64bit-portable.zip") -DestinationPath $perlHome -Force

Write-Host 'Source and tool trees are prepared.'
