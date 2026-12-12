#!/bin/bash
set -euo pipefail
bin=$1
tmp=$(mktemp -d .build/cli.XXXXXXXX)
trap 'rm -rf "$tmp"' EXIT
app="$tmp/离线 Fixture.app"
id="org.example.copy-check-$(uuidgen)"
mkdir -p "$app/Contents"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>$id</string>
<key>CFBundleShortVersionString</key><string>2.1</string>
<key>CFBundleVersion</key><string>317</string>
<key>OtherKey</key><string>not-for-output</string>
</dict></plist>
PLIST

invalid() {
    local status=0
    "$bin" "$@" >"$tmp/out" 2>"$tmp/err" || status=$?
    [[ $status == 2 && ! -s "$tmp/out" && -s "$tmp/err" ]]
}
invalid
invalid --id
invalid --app "$tmp"
invalid --app "$app" --id "$id"
invalid --id "$id" --json --json
invalid --id "org.*"
invalid --other
"$bin" --help | grep -q 'Usage:'
"$bin" --json --app "$app" >"$tmp/report.json"
check() {
    [[ $(plutil -extract "$1" raw -o - "$tmp/report.json") == "$2" ]]
}
check bundleID "$id"
check copies.0.sources.0 selected
check copies.0.status verified
check copies.0.version 2.1
check copies.0.build 317
check copies.0.path "$(cd "$app" && pwd -P)"
if grep -q 'not-for-output' "$tmp/report.json"; then exit 1; fi
"$bin" --app "$app" | grep -q 'Build: 317'
# The fixture itself may already have been indexed.
missing_id="org.example.copy-check-$(uuidgen)"
"$bin" --id "$missing_id" --json >"$tmp/report.json"
check bundleID "$missing_id"
check findings.0.code noVerifiedCopy
printf 'broken' > "$app/Contents/Info.plist"
invalid --app "$app"
echo 'Compiled CLI checks passed.'
