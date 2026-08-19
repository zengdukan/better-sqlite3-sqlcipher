# better-sqlite3 + SQLCipher for Electron

This repository builds a Windows x64 Electron native package from the source archives in `third_party/`.

## Locked target

- Package: `better-sqlite3-sqlcipher@13.0.3-sqlcipher.4.17.0`
- Electron: 42.9.3
- Node embedded in Electron: 24.18.1
- SQLCipher: 4.17.0
- OpenSSL: 3.5.7, statically linked, assembly disabled
- MSVC runtime: statically linked (`/MT`) consistently across addon, SQLCipher, and OpenSSL
- Platform: Windows x64

## One-time online preparation

Run this on Windows before the first offline build:

```powershell
./scripts/Prepare-OfflineDependencies.ps1
```

It downloads locked Electron headers/runtime and Node, builds a self-contained node-gyp/node-addon-api tool archive, verifies upstream SHA-256 values, and writes `third_party/offline/manifest.json`. Large archives are configured for Git LFS.

## Offline build

Requirements already present on the machine or GitHub runner:

- Visual Studio 2019 or 2022 with x64 C++ tools and a Windows SDK
- Visual Studio-compatible Perl is supplied as a locked Strawberry Perl Portable offline input
- PowerShell 5.1 or newer

Run:

```powershell
./scripts/Build-All.ps1 -Rebuild
```

The build scripts validate all offline inputs before extracting or compiling anything. Outputs are written to `dist/` and verification reports to `artifacts/`.

The final npm package has no runtime npm dependencies and contains only `prebuilds/win32-x64.node`. It is officially supported only in Electron 42.9.3 on Windows x64.

## Individual stages

```powershell
./scripts/Verify-OfflineDependencies.ps1
./scripts/Prepare-Sources.ps1 -Clean
./scripts/Build-Windows.ps1 -Rebuild
./scripts/Package-Windows.ps1
./scripts/Test-Electron.ps1
```
