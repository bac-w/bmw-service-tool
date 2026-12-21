#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
if [[ $# != 2 || ! -f "$1" ]]; then
    printf '%s\n' 'Usage: verify-signature.sh path/to/BMW-Service-Tool.apk trusted-certificate-sha256' >&2
    printf '%s\n' 'Obtain the trusted certificate fingerprint independently of the APK. https://github.com/bac-w/bmw-service-tool' >&2
    exit 2
fi
apk=$(cd "$(dirname "$1")" && printf '%s/%s' "$(pwd -P)" "$(basename "$1")")
expected=$(printf '%s' "$2" | tr -d ':' | tr A-F a-f)
[[ "$expected" =~ ^[0-9a-f]{64}$ ]] || { printf '%s\n' 'Invalid SHA-256 fingerprint.' >&2; exit 2; }
sdk=${ANDROID_HOME:-${ANDROID_SDK_ROOT:-"$HOME/Library/Android/sdk"}}
for path in "$sdk"/build-tools/*; do
    if [[ -x "$path/apksigner" && -x "$path/aapt2" ]]; then PATH="$path:$PATH"; fi
done
command -v apksigner >/dev/null && command -v aapt2 >/dev/null || {
    printf '%s\n' 'Install Android SDK Build Tools and set ANDROID_HOME.' >&2
    exit 2
}
result=$(apksigner verify --min-sdk-version 26 --verbose --print-certs "$apk")
grep -q '^Verified using v2 scheme .*: true$' <<<"$result"
grep -q '^Verified using v3 scheme .*: true$' <<<"$result"
signers=$(awk '/^Signer #[0-9]+ certificate SHA-256 digest:/ {print tolower($NF)}' <<<"$result")
if [[ "$signers" != "$expected" ]]; then
    printf '%s\n' 'Unexpected signing certificate. Do not install this APK.' >&2
    exit 1
fi
manifest=$(aapt2 dump badging "$apk")
grep -q "^package: name='io\.github\.bac_w\.bmwservicetool' " <<<"$manifest" || {
    printf '%s\n' 'Unexpected Android package.' >&2
    exit 1
}
if grep -q '^application-debuggable' <<<"$manifest"; then
    printf '%s\n' 'Debuggable APK rejected.' >&2
    exit 1
fi
printf 'Verified BMW Service Tool\nCertificate SHA-256 %s\n' "$signers"
awk '/^package: / {print $2,$3,$4}' <<<"$manifest"
