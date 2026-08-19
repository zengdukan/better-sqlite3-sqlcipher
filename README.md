# @notera/sqlcipher for Electron

This repository builds `@notera/sqlcipher`, a better-sqlite3 native addon with statically linked SQLCipher and OpenSSL for Electron.

## Locked target

- Package: `@notera/sqlcipher@13.0.3-sqlcipher.4.17.0`
- Electron: 42.9.3
- Node embedded in Electron: 24.18.1
- N-API: 10
- SQLCipher: 4.17.0
- OpenSSL: 3.5.7, statically linked with assembly disabled
- Targets: Windows x64, macOS x64/arm64, Linux glibc x64/arm64
- macOS deployment target: 12.0
- Linux GLIBC symbol ceiling: 2.31

The npm package has no runtime npm dependencies and contains these native files:

```text
prebuilds/win32-x64.node
prebuilds/darwin-x64.node
prebuilds/darwin-arm64.node
prebuilds/linux-x64.node
prebuilds/linux-arm64.node
```

Windows ARM64 and Linux musl are not supported.

## Offline inputs

Source, Electron, Node, and JavaScript build-tool inputs are locked by SHA-256. Large binary inputs live in Git LFS. To refresh every platform input, run on Windows:

```powershell
./scripts/Prepare-OfflineDependencies.ps1
```

Review `config/offline-inputs.json`, `third_party/offline/manifest.json`, and the resulting LFS changes before committing. CI pulls only the common inputs and files required by its matrix target.

## GitHub Actions build

`.github/workflows/build-multiplatform.yml` is the supported build interface. Five native jobs compile and test on their target architectures, and a final job assembles one npm tgz. Linux compilation runs in digest-pinned manylinux containers; the Electron smoke test runs on the native GitHub runner.

Each native test verifies encrypted database operations, invalid keys, rekey, FTS5, JSON, backup behavior, SQLCipher/OpenSSL versions, Electron/Node/N-API versions, and the exact platform architecture. Dependency reports also reject dynamic OpenSSL; Linux additionally rejects dynamic libstdc++/libgcc and GLIBC symbols newer than 2.31.

Electron 42.9.3 aborts during browser startup on the GitHub `windows-2022` runner before application code starts. For the Windows smoke test only, CI runs the test script through that Electron binary with `ELECTRON_RUN_AS_NODE=1`. The package does not use Electron browser APIs, and the test still executes in Electron 42.9.3's embedded Node while verifying its Electron, Node, N-API, platform and architecture versions together with the complete SQLCipher test suite. macOS and Linux continue to run as normal Electron applications.

The workflow runs for relevant pull requests and pushes, manual dispatches, and version tags. A release tag must be:

```text
v13.0.3-sqlcipher.4.17.0
```

Tag builds exercise `npm publish --dry-run --tag electron42`; they do not publish or require npm credentials. To enable publishing later, configure npm Trusted Publishing for `@notera/sqlcipher`, grant the workflow OIDC permission, and replace the dry run with the real publish command using the `electron42` dist-tag.

## Outputs

- `dist/*.tgz`: five-platform npm package
- `dist/SHA256SUMS`: package digest
- `artifacts/BUILD-MANIFEST.json`: aggregate build manifest with per-target smoke-test and native-dependency verification results
- Per-target Actions artifacts: native binary, build manifest, dependency report, Electron smoke report and logs
