#!/usr/bin/env bash
set -euo pipefail

target=${1:?Usage: test-unix.sh <target>}
repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
versions="$repo/config/versions.json"
electron_version=$(node -p "require('$versions').electronVersion")
node_version=$(node -p "require('$versions').nodeVersion")
platform=${target%%-*}
arch=${target#*-}
node_home="$repo/build/tools/node-v$node_version-${platform}-${arch}"
export PATH="$node_home/bin:$PATH"

tgz=$(find "$repo/dist" -maxdepth 1 -name '*.tgz' -print -quit)
test -n "$tgz"
app="$repo/build/electron-smoke-app"
rm -rf "$app"
mkdir -p "$app"
printf '%s\n' '{"name":"sqlcipher-electron-smoke","version":"1.0.0","private":true,"main":"main.js"}' > "$app/package.json"
cp "$repo/test/electron-smoke/main.js" "$app/main.js"
npm install "$tgz" --offline --ignore-scripts --no-audit --no-fund --package-lock=false --prefix "$app"

report="$repo/artifacts/electron-smoke-report-$target.json"
stdout="$repo/artifacts/electron-stdout-$target.log"
stderr="$repo/artifacts/electron-stderr-$target.log"
export SQLCIPHER_TEST_REPORT="$report"
export ELECTRON_DISABLE_SECURITY_WARNINGS=true
unset ELECTRON_RUN_AS_NODE || true

electron_home="$repo/build/tools/electron-v$electron_version-$target"
set +e
if [[ $platform == darwin ]]; then
  electron="$electron_home/Electron.app/Contents/MacOS/Electron"
  "$electron" "$app" >"$stdout" 2>"$stderr"
  electron_status=$?
else
  electron="$electron_home/electron"
  chmod +x "$electron" "$electron_home/chrome-sandbox" || true
  xvfb-run -a "$electron" --no-sandbox "$app" >"$stdout" 2>"$stderr"
  electron_status=$?
fi
set -e

if (( electron_status != 0 )); then
  echo "Electron smoke test failed with exit code $electron_status." >&2
  echo "Electron stdout:" >&2
  sed 's/^/  /' "$stdout" >&2
  echo "Electron stderr:" >&2
  sed 's/^/  /' "$stderr" >&2
  exit "$electron_status"
fi

node "$repo/scripts/Validate-SmokeReport.js" "$versions" "$target" "$report"
