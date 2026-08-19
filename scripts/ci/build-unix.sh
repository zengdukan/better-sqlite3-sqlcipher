#!/usr/bin/env bash
set -euo pipefail

target=${1:?Usage: build-unix.sh <darwin-x64|darwin-arm64|linux-x64|linux-arm64>}
case "$target" in
  darwin-x64) platform=darwin; arch=x64; node_platform=darwin-x64; openssl_target=darwin64-x86_64-cc ;;
  darwin-arm64) platform=darwin; arch=arm64; node_platform=darwin-arm64; openssl_target=darwin64-arm64-cc ;;
  linux-x64) platform=linux; arch=x64; node_platform=linux-x64; openssl_target=linux-x86_64 ;;
  linux-arm64) platform=linux; arch=arm64; node_platform=linux-arm64; openssl_target=linux-aarch64 ;;
  *) echo "Unsupported target: $target" >&2; exit 2 ;;
esac

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
export PERL5LIB="$repo/scripts/perl${PERL5LIB:+:$PERL5LIB}"
versions="$repo/config/versions.json"
electron_version=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["electronVersion"])' "$versions")
node_version=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["nodeVersion"])' "$versions")
better_version=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["betterSqlite3Version"])' "$versions")
sqlcipher_version=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["sqlcipherVersion"])' "$versions")
openssl_version=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["opensslVersion"])' "$versions")
macos_target=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["macosDeploymentTarget"])' "$versions")

build="$repo/build"
src="$build/src"
tools="$build/tools"
offline="$repo/third_party/offline"
rm -rf "$build" "$repo/dist" "$repo/artifacts"
mkdir -p "$src" "$tools" "$repo/dist" "$repo/artifacts"

tar -xf "$repo/third_party/better-sqlite3-$better_version.tgz" -C "$src"
mv "$src/package" "$src/better-sqlite3"
rm -rf "$src/better-sqlite3/prebuilds"
tar -xf "$repo/third_party/sqlcipher-$sqlcipher_version.tar.gz" -C "$src"
mv "$src/sqlcipher-$sqlcipher_version" "$src/sqlcipher"
python3 "$repo/scripts/Normalize-LineEndings.py" "$src/sqlcipher"
tar -xf "$repo/third_party/openssl-$openssl_version.tar.gz" -C "$src"
mv "$src/openssl-$openssl_version" "$src/openssl"

cp "$repo/overlays/better-sqlite3/binding.gyp" "$src/better-sqlite3/binding.gyp"
cp "$repo/overlays/better-sqlite3/deps/common.gypi" "$src/better-sqlite3/deps/common.gypi"
cp "$repo/overlays/better-sqlite3/deps/sqlite3.gyp" "$src/better-sqlite3/deps/sqlite3.gyp"
cp "$repo/overlays/better-sqlite3/lib/binding.js" "$src/better-sqlite3/lib/binding.js"

tar -xzf "$offline/node-v$node_version-$node_platform.tar.gz" -C "$tools"
node_home="$tools/node-v$node_version-$node_platform"
export PATH="$node_home/bin:$PATH"
rm -rf "$tools/npm-tools"
mkdir -p "$tools/npm-tools"
python3 "$repo/scripts/Extract-Zip.py" "$offline/npm-tools-node-gyp-10.3.1.zip" "$tools/npm-tools"
mkdir -p "$src/better-sqlite3/node_modules"
cp -R "$tools/npm-tools/node_modules/node-addon-api" "$src/better-sqlite3/node_modules/node-addon-api"
node "$repo/scripts/Configure-Package.js" "$src/better-sqlite3" "$versions"

headers="$tools/electron-v$electron_version-headers"
mkdir -p "$headers"
tar -xzf "$offline/electron-headers-v$electron_version.tar.gz" -C "$headers" --strip-components=1
electron="$tools/electron-v$electron_version-$target"
mkdir -p "$electron"
python3 "$repo/scripts/Extract-Zip.py" "$offline/electron-v$electron_version-$target.zip" "$electron"

amalgamation="$build/sqlcipher-amalgamation"
mkdir -p "$amalgamation"
(
  cd "$amalgamation"
  "$src/sqlcipher/configure"
  make -j2 sqlite3.c
)
test -f "$amalgamation/sqlite3.c"
test -f "$amalgamation/sqlite3.h"

openssl_build="$build/openssl-build"
openssl_install="$build/openssl-install"
mkdir -p "$openssl_build"
if [[ $platform == darwin ]]; then
  export MACOSX_DEPLOYMENT_TARGET="$macos_target"
  openssl_extra=("-mmacosx-version-min=$macos_target")
else
  openssl_extra=(-fPIC)
fi
(
  cd "$openssl_build"
  "$src/openssl/Configure" "$openssl_target" no-shared no-tests no-apps no-docs no-module no-asm \
    "--prefix=$openssl_install" "--openssldir=$openssl_install/ssl" "${openssl_extra[@]}"
  make -j2 build_sw
  make install_sw
)
openssl_lib=$(find "$openssl_install" -type f -name 'libcrypto.a' -print -quit)
test -n "$openssl_lib"

node_gyp="$tools/npm-tools/node_modules/node-gyp/bin/node-gyp.js"
node "$node_gyp" rebuild --release "--arch=$arch" "--target=$electron_version" --runtime=electron \
  "--nodedir=$headers" --force_build=1 "--sqlite3=$amalgamation" \
  "--openssl_include=$openssl_install/include" "--openssl_lib=$openssl_lib" \
  --directory "$src/better-sqlite3"

addon="$src/better-sqlite3/build/Release/better_sqlite3.node"
test -f "$addon"
mkdir -p "$src/better-sqlite3/prebuilds" "$src/better-sqlite3/licenses"
cp "$addon" "$src/better-sqlite3/prebuilds/$target.node"
cp "$repo/overlays/better-sqlite3/THIRD_PARTY_NOTICES.md" "$src/better-sqlite3/THIRD_PARTY_NOTICES.md"
cp "$src/better-sqlite3/LICENSE" "$src/better-sqlite3/licenses/better-sqlite3-MIT.txt"
cp "$src/sqlcipher/LICENSE.txt" "$src/better-sqlite3/licenses/SQLCipher.txt"
cp "$src/sqlcipher/SQLITE_LICENSE.md" "$src/better-sqlite3/licenses/SQLite.md"
cp "$src/openssl/LICENSE.txt" "$src/better-sqlite3/licenses/OpenSSL-Apache-2.0.txt"

compiler=${CC:-cc}
manifest="$repo/artifacts/BUILD-MANIFEST-$target.json"
node "$repo/scripts/Write-TargetManifest.js" "$versions" "$target" "$compiler" "$manifest"
cp "$manifest" "$src/better-sqlite3/BUILD-MANIFEST.json"

report="$repo/artifacts/native-dependencies-$target.txt"
if [[ $platform == darwin ]]; then
  {
    file "$addon"
    lipo -archs "$addon"
    otool -L "$addon"
    otool -l "$addon"
  } > "$report"
  expected_arch=$([[ $arch == x64 ]] && echo x86_64 || echo arm64)
  [[ $(lipo -archs "$addon") == "$expected_arch" ]]
  ! otool -L "$addon" | grep -Eiq 'lib(crypto|ssl)'
  minos=$(otool -l "$addon" | awk '/LC_BUILD_VERSION/{seen=1} seen && /minos/{print $2; exit}')
  [[ -n $minos ]]
  node -e 'const [limit,actual]=process.argv.slice(1).map(v=>v.split(".").map(Number)); if(actual[0]>limit[0] || (actual[0]===limit[0] && actual[1]>limit[1])) process.exit(1)' "$macos_target" "$minos"
else
  {
    file "$addon"
    readelf -h "$addon"
    readelf -d "$addon"
    readelf --version-info "$addon"
  } > "$report"
  ! readelf -d "$addon" | grep -Eiq 'lib(crypto|ssl|stdc\+\+|gcc_s)\.so'
  maximum=$(node -p "require('$versions').glibcMaximum")
  while read -r symbol; do
    version=${symbol#GLIBC_}
    [[ $(printf '%s\n' "$maximum" "$version" | sort -V | tail -1) == "$maximum" ]] || {
      echo "GLIBC symbol $symbol exceeds $maximum" >&2
      exit 1
    }
  done < <(readelf --version-info "$addon" | grep -oE 'GLIBC_[0-9.]+' | sort -Vu)
fi

npm pack --ignore-scripts --offline --no-audit --pack-destination "$repo/dist" "$src/better-sqlite3"
echo "Built and packaged $target"
