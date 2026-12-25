#!/bin/bash
set -eu
make build
app=.build/Smoke.app
ditto .build/debug/Captionary.app "$app"
plutil -replace CFBundleIdentifier -string com.soumen.Captionary.Smoke "$app/Contents/Info.plist"
plutil -remove NSServices "$app/Contents/Info.plist"
codesign -f -s - --entitlements Resources/Captionary.entitlements "$app"
: >.build/smoke.log
: >.build/relaunch.log
open -nW --stdout "$PWD/.build/smoke.log" --stderr "$PWD/.build/smoke.err" "$app" --args "$@"
cat .build/smoke.log
open -nW --stdout "$PWD/.build/relaunch.log" --stderr "$PWD/.build/smoke.err" "$app" --args --check-bookmark
tail -1 .build/relaunch.log
grep -q 'Results 10 0 10 OCR hits 10' .build/smoke.log
grep -q 'Relaunch bookmark true' .build/relaunch.log
for label in 'Multi-folder service' 'Batch applied' 'Undo' 'External rename' 'Preview preserved file' 'Relaunch review' 'Blank renamed' 'Independent folders' 'Ordinary numbers' 'Card protected'; do
    grep -q "$label true" .build/smoke.log
done
