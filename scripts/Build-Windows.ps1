[CmdletBinding()]
param([switch]$Rebuild)

. (Join-Path $PSScriptRoot 'Common.ps1')

$root = Get-RepoRoot
$versions = Get-Versions
$build = Join-Path $root 'build'
$src = Join-Path $build 'src'
$better = Join-Path $src 'better-sqlite3'
$sqlcipher = Join-Path $src 'sqlcipher'
$opensslSource = Join-Path $src 'openssl'
$tools = Join-Path $build 'tools'

if (-not (Test-Path -LiteralPath $better)) {
    & (Join-Path $PSScriptRoot 'Prepare-Sources.ps1') -Clean
}
$vsPath = Import-VisualStudioEnvironment
$perl = Get-CommandPath @(
    (Join-Path $tools "strawberry-perl-$($versions.perlVersion)\perl\bin\perl.exe"),
    'perl.exe',
    'C:\Program Files\Git\usr\bin\perl.exe',
    'C:\Program Files\Git\mingw64\bin\perl.exe'
)
$nmake = Get-CommandPath @('nmake.exe')
$nodeHome = Join-Path $tools "node-v$($versions.nodeVersion)-win-x64"
$env:Path = "$nodeHome;$env:Path"
$node = Join-Path $nodeHome 'node.exe'

$amalgamation = Join-Path $build 'sqlcipher-amalgamation'
if ($Rebuild) { Remove-Item -LiteralPath $amalgamation -Recurse -Force -ErrorAction SilentlyContinue }
New-Item -ItemType Directory -Force -Path $amalgamation | Out-Null
if (-not (Test-Path -LiteralPath (Join-Path $amalgamation 'sqlite3.c'))) {
    Invoke-Checked -FilePath $nmake -WorkingDirectory $amalgamation -ArgumentList @(
        '/f', (Join-Path $sqlcipher 'Makefile.msc'),
        "TOP=$sqlcipher",
        'USE_AMALGAMATION=0',
        'USE_CRT_DLL=0',
        'DEBUG=0',
        'sqlite3.c'
    )
}
if (-not (Test-Path -LiteralPath (Join-Path $amalgamation 'sqlite3.h'))) {
    throw 'SQLCipher amalgamation generation did not produce sqlite3.h.'
}

$opensslBuild = Join-Path $build 'openssl-build'
$opensslInstall = Join-Path $build 'openssl-install'
if ($Rebuild) {
    Remove-Item -LiteralPath $opensslBuild, $opensslInstall -Recurse -Force -ErrorAction SilentlyContinue
}
if (-not (Test-Path -LiteralPath (Join-Path $opensslInstall 'lib\libcrypto.lib'))) {
    Remove-Item -LiteralPath $opensslBuild, $opensslInstall -Recurse -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Force -Path $opensslBuild | Out-Null
    Copy-Item -Path (Join-Path $opensslSource '*') -Destination $opensslBuild -Recurse -Force
    $prefix = ConvertTo-GypPath $opensslInstall
    Invoke-Checked -FilePath $perl -WorkingDirectory $opensslBuild -ArgumentList @(
        (Join-Path $opensslBuild 'Configure'),
        'VC-WIN64A', 'no-shared', 'no-tests', 'no-apps', 'no-docs', 'no-module', 'no-asm',
        "--prefix=$prefix", "--openssldir=$prefix/ssl"
    )
    Invoke-Checked -FilePath $nmake -WorkingDirectory $opensslBuild -ArgumentList @('DEBUG=0', 'build_sw')
    Invoke-Checked -FilePath $nmake -WorkingDirectory $opensslBuild -ArgumentList @('DEBUG=0', 'install_sw')
}

$nodeGyp = Join-Path $tools 'npm-tools\node_modules\.bin\node-gyp.cmd'
$headers = Join-Path $tools "electron-v$($versions.electronVersion)-headers"
$opensslInclude = ConvertTo-GypPath (Join-Path $opensslInstall 'include')
$opensslLib = ConvertTo-GypPath (Join-Path $opensslInstall 'lib\libcrypto.lib')
$sqlitePath = ConvertTo-GypPath $amalgamation
$headerPath = ConvertTo-GypPath $headers
$vsVersion = if ($vsPath -match '\\2019\\') { '2019' } else { '2022' }

if ($Rebuild) { Invoke-Checked -FilePath $nodeGyp -WorkingDirectory $better -ArgumentList @('clean') }
Invoke-Checked -FilePath $nodeGyp -WorkingDirectory $better -ArgumentList @(
    'rebuild', '--release', '--arch=x64', "--target=$($versions.electronVersion)", '--runtime=electron',
    "--nodedir=$headerPath", "--msvs_version=$vsVersion", '--force_build=1',
    "--sqlite3=$sqlitePath", "--openssl_include=$opensslInclude", "--openssl_lib=$opensslLib"
)

$addon = Join-Path $better 'build\Release\better_sqlite3.node'
if (-not (Test-Path -LiteralPath $addon)) { throw 'node-gyp completed without producing better_sqlite3.node.' }
Write-Host "Built $addon"
