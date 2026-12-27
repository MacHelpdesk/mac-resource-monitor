#!/bin/bash
# 簽章、公證並壓縮 App。不安裝，也不上傳到 GitHub。
# 用法：NOTARY_PROFILE=<keychain 設定名稱> scripts/release.sh
set -euo pipefail
umask 022
cd "$(dirname "$0")/.."
: "${NOTARY_PROFILE:?請指定 NOTARY_PROFILE}"
[ -z "$(git status --porcelain)" ] || { echo "有還沒提交的修改，停止發布。" >&2; exit 1; }
if [ -z "${SIGN_IDENTITY:-}" ]; then
    SIGN_IDENTITY=$(security find-identity -v -p codesigning | awk '/"Developer ID Application:/ {print $2}')
    [[ "$SIGN_IDENTITY" =~ ^[0-9A-F]{40}$ ]] || { echo "需要唯一的 Developer ID Application 憑證，或以 SIGN_IDENTITY 指定。" >&2; exit 1; }
fi
export SIGN_IDENTITY
/bin/bash scripts/build-app.sh
name=$(plutil -extract CFBundleName raw Resources/Info.plist)
version=$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)
app="$PWD/.build/$name.app"
out="$PWD/.release/$version"
mkdir -p "$out"
signature=$(codesign --display --verbose=4 "$app" 2>&1)
for part in "Authority=Developer ID Application:" "Timestamp=" "(runtime)"; do
    [[ "$signature" == *"$part"* ]] || { echo "簽章缺少 $part" >&2; exit 1; }
done

upload="$out/upload.zip"
ditto -c -k --keepParent --norsrc --noextattr "$app" "$upload"
xcrun notarytool submit "$upload" --keychain-profile "$NOTARY_PROFILE" --wait --output-format json > "$out/notary.json"
[ "$(plutil -extract status raw "$out/notary.json")" = Accepted ] || { echo "公證未通過，見 $out/notary.json" >&2; exit 1; }
xcrun stapler staple "$app"
xcrun stapler validate "$app"
spctl --assess --type execute --verbose=2 "$app"

zip="$name-$version.zip"
ditto -c -k --keepParent --norsrc --noextattr "$app" "$out/$zip"
(cd "$out" && shasum -a 256 "$zip" > "$zip.sha256")
printf '%s\n' "$out/$zip"
