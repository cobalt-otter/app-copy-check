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
    local expected=$1 status=0
    shift
    "$bin" "$@" >"$tmp/out" 2>"$tmp/err" || status=$?
    if [[ $status != 2 || -s "$tmp/out" ]] ||
        ! grep -Fq -- "$expected" "$tmp/err" ||
        grep -Fq 'not-for-output' "$tmp/err"; then
        printf 'Expected exit 2, empty stdout and a private error containing "%s".\n' "$expected" >&2
        exit 1
    fi
}
invalid 'Choose one target'
grep -Fq -- 'drag the app from Finder' "$tmp/err"
invalid 'Choose one target' --json
invalid '--id requires' --id
invalid '--id requires' --id --json
invalid '--app requires' --app ""
invalid '--app requires' --app --json
invalid 'only once' --app "$app" --app "$app"
invalid 'only once' --id "$id" --id "$id"
invalid 'only once' --id "$id" --json --json
invalid 'cannot be combined' --app "$app" --id "$id"
invalid 'cannot be combined' --id "$id" --app "$app"
invalid 'Invalid bundle ID' --id "org.not-for-output.*"
invalid 'use --app' --id "$tmp/not-for-output.app"
invalid 'Unknown option' --not-for-output
invalid 'by itself' --help --json
invalid 'Use --app' "$tmp/not-for-output.app"
invalid 'Quote' --app "$tmp/离线" "Fixture.app"
invalid 'Select the .app' --app "$tmp"
invalid 'Select the .app' --app "$app/Contents/Info.plist"
invalid 'Cannot find or access' --app "$tmp/not-for-output.app"
touch "$tmp/not-for-output.app"
invalid 'directory' --app "$tmp/not-for-output.app"

"$bin" --help >"$tmp/help" 2>"$tmp/err"
[[ ! -s "$tmp/err" ]]
"$bin" -h >"$tmp/short-help"
cmp "$tmp/help" "$tmp/short-help"
grep -Fq 'Usage:' "$tmp/help"
grep -Fq -- '--app "/System/Applications/TextEdit.app"' "$tmp/help"
grep -Fq -- '--id com.apple.TextEdit --json' "$tmp/help"
awk 'length > 80 { exit 1 }' "$tmp/help"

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
"$bin" --app "$app" >"$tmp/human"
grep -q 'Build: 317' "$tmp/human"
printf 'preserve' >"$tmp/input"
write_error() {
    local status=0
    "$bin" "$@" 1<"$tmp/input" 2>"$tmp/err" || status=$?
    [[ $status == 1 && $(cat "$tmp/input") == preserve ]]
    grep -Fq 'Cannot write' "$tmp/err"
}
write_error --help
write_error --app "$app"
write_error --app "$app" --json
# The fixture itself may already have been indexed.
missing_id="org.example.copy-check-$(uuidgen)"
"$bin" --id "$missing_id" --json >"$tmp/report.json"
check bundleID "$missing_id"
check findings.0.code noVerifiedCopy
printf 'broken' > "$app/Contents/Info.plist"
invalid 'Contents/Info.plist' --app "$app"
echo 'Compiled CLI checks passed.'
