#!/bin/bash
# SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
# SPDX-License-Identifier: GPL-3.0-or-later
# Additional terms under GPLv3 section 7: see NOTICE.
# Uploads what CI needs to sign the Mac app with the Developer ID and have Apple notarize it.
#
# The files come from the Apple Developer account and stay under ~/.andromac/ (never in the repo):
#   developer-id.key, developer-id.cer    the "Developer ID Application" certificate and its key
#   developer-id.password                 protects the certificate on its way to the secrets
#   developer-id.provisionprofile         the "AndroMac Developer ID" profile
#   ApiKey_<id>.p8 or AuthKey_<id>.p8     the App Store Connect API key, for notarytool
#
# Usage:  scripts/setup-notarization.sh [owner/repo]     (defaults to the current repo)
#         scripts/setup-notarization.sh --check          only check the files, upload nothing
set -euo pipefail

DIR="$HOME/.andromac"
PASSFILE="$DIR/developer-id.password"
# macOS's own LibreSSL writes a PKCS#12 that `security import` reads without extra flags.
OPENSSL=/usr/bin/openssl

shopt -s nullglob
keys=("$DIR"/ApiKey_*.p8 "$DIR"/AuthKey_*.p8)
[[ ${#keys[@]} -eq 1 ]] || { echo "expected one App Store Connect key in $DIR, found ${#keys[@]}" >&2; exit 1; }
KEY_ID="$(basename "${keys[0]}" .p8)"; KEY_ID="${KEY_ID#*_}"

umask 077
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
"$OPENSSL" x509 -inform der -in "$DIR/developer-id.cer" -out "$TMP/cert.pem"
# The runner may lack Apple's intermediate certificate, and codesign needs the whole chain.
curl -fsSL https://www.apple.com/certificateauthority/DeveloperIDG2CA.cer \
    | "$OPENSSL" x509 -inform der -out "$TMP/g2.pem"
security verify-cert -q -c "$TMP/cert.pem" -c "$TMP/g2.pem" -p codeSign
"$OPENSSL" pkcs12 -export -name "AndroMac Developer ID" -inkey "$DIR/developer-id.key" \
    -in "$TMP/cert.pem" -certfile "$TMP/g2.pem" -passout "file:$PASSFILE" -out "$TMP/developer-id.p12"
xcrun notarytool history --key "${keys[0]}" --key-id "$KEY_ID" >/dev/null
echo "The certificate, its chain and the notary key are good."

[[ "${1:-}" == "--check" ]] && exit 0

REPO="${1:-$(gh repo view --json nameWithOwner -q .nameWithOwner)}"
base64 < "$TMP/developer-id.p12" | tr -d '\n' | gh secret set DEVELOPER_ID_P12_BASE64 --repo "$REPO" --env release
gh secret set DEVELOPER_ID_PASSWORD --repo "$REPO" --env release < "$PASSFILE"
base64 < "$DIR/developer-id.provisionprofile" | tr -d '\n' | gh secret set DEVELOPER_ID_PROFILE_BASE64 --repo "$REPO" --env release
base64 < "${keys[0]}" | tr -d '\n' | gh secret set NOTARY_KEY_BASE64 --repo "$REPO" --env release
printf '%s' "$KEY_ID" | gh secret set NOTARY_KEY_ID --repo "$REPO" --env release
echo "✓ 5 secrets set for $REPO. The next published build has a notarized image."
