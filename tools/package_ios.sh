#!/usr/bin/env bash
# Run on a macOS build host with Xcode, Flutter and iOS simulators.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/ios-checks
plist=ios/Runner/Info.plist
cp "$plist" build/ios-checks/original.plist
trap 'cp build/ios-checks/original.plist "$plist"' EXIT
client="${GOOGLE_IOS_CLIENT_ID:-}"
if [[ -n "$client" ]]; then
  [[ "$client" =~ ^[a-zA-Z0-9-]+\.apps\.googleusercontent\.com$ ]]
  scheme="com.googleusercontent.apps.${client%%.*}"
  plutil -replace CFBundleURLTypes -json "[{\"CFBundleURLSchemes\":[\"$scheme\"]}]" "$plist"
fi
plutil -lint "$plist"
define="--dart-define=GOOGLE_IOS_CLIENT_ID=$client"
flutter build ios --simulator --debug --no-pub "$define"
app=build/ios/iphonesimulator/Runner.app
bundle=$(plutil -extract CFBundleIdentifier raw "$app/Info.plist")
[[ "$bundle" == com.mtfooda.cvPortfolioMaker ]]

# Validate rendered UI as well as the process. A blank launch screen is a failure.
cat > build/ios-checks/read.swift <<'SWIFT'
import Foundation
import Vision
let url = URL(fileURLWithPath: CommandLine.arguments[1])
let request = VNRecognizeTextRequest()
request.recognitionLevel = .accurate
request.recognitionLanguages = ["en-US"]
try VNImageRequestHandler(url: url, options: [:]).perform([request])
let text = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ").lowercased()
print(text)
guard text.contains("email") || text.contains("create new account") else { exit(1) }
SWIFT
xcrun swiftc build/ios-checks/read.swift -o build/ios-checks/read
for family in iPhone iPad; do
  id=$(xcrun simctl list devices available -j | python3 -c '
import json,sys
devices=json.load(sys.stdin)["devices"]
print(next(d["udid"] for r,ds in reversed(list(devices.items())) if ".iOS-" in r for d in ds if d["name"].startswith(sys.argv[1]) and d["state"] == "Shutdown"))' "$family")
  xcrun simctl boot "$id"
  xcrun simctl bootstatus "$id" -b
  xcrun simctl install "$id" "$app"
  for theme in light dark; do
    xcrun simctl ui "$id" appearance "$theme"
    xcrun simctl launch --terminate-running-process "$id" "$bundle" -AppleLanguages '(en)' -AppleLocale en_US
    shot="build/ios-checks/$family-$theme.png"
    sleep 7
    xcrun simctl io "$id" screenshot "$shot"
    if ! build/ios-checks/read "$shot"; then
      sleep 12
      xcrun simctl io "$id" screenshot "$shot"
      build/ios-checks/read "$shot"
    fi
    xcrun simctl terminate "$id" "$bundle"
  done
  xcrun simctl shutdown "$id"
done

flutter build ios --release --no-codesign --no-pub "$define"
app=build/ios/iphoneos/Runner.app
plutil -lint "$app/Info.plist"
[[ "$(plutil -extract CFBundleIdentifier raw "$app/Info.plist")" == "$bundle" ]]
for binary in Runner Frameworks/App.framework/App Frameworks/Flutter.framework/Flutter; do
  xcrun lipo "$app/$binary" -verify_arch arm64
done
version=$(plutil -extract CFBundleShortVersionString raw "$app/Info.plist")
mkdir -p build/ios/ipa
stage=$(mktemp -d)
mkdir "$stage/Payload"
ditto "$app" "$stage/Payload/Runner.app"
ipa="$PWD/build/ios/ipa/CV-Portfolio-Builder-$version-unsigned.ipa"
(cd "$stage" && /usr/bin/zip -qry "$stage/unsigned.ipa" Payload)
unzip -tq "$stage/unsigned.ipa"
cp "$stage/unsigned.ipa" "$ipa"
shasum -a 256 "$ipa"
