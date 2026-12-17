#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
CERT_NAME="PulseBar Local Dev"

# Auto-create local self-signed codesign certificate if missing
if ! security find-identity -v -p codesigning | grep -q "$CERT_NAME"; then
    echo "Creating local code-signing certificate '$CERT_NAME'..."
    TMP_DIR="$(mktemp -d)"
    trap 'rm -rf "$TMP_DIR"' EXIT

    cat > "$TMP_DIR/cert.cfg" <<EOF
[ req ]
default_bits       = 2048
distinguished_name = req_dn
prompt             = no
[ req_dn ]
CN = $CERT_NAME
[ extensions ]
keyUsage = digitalSignature
extendedKeyUsage = codeSigning
basicConstraints = CA:false
EOF

    openssl req -x509 -newkey rsa:2048 -nodes \
        -keyout "$TMP_DIR/key.pem" \
        -out "$TMP_DIR/cert.pem" \
        -days 3650 \
        -config "$TMP_DIR/cert.cfg" \
        -extensions extensions >/dev/null 2>&1

    openssl pkcs12 -export -legacy \
        -inkey "$TMP_DIR/key.pem" \
        -in "$TMP_DIR/cert.pem" \
        -out "$TMP_DIR/cert.p12" \
        -passout pass:pulsebar >/dev/null 2>&1 || \
    openssl pkcs12 -export \
        -inkey "$TMP_DIR/key.pem" \
        -in "$TMP_DIR/cert.pem" \
        -out "$TMP_DIR/cert.p12" \
        -passout pass:pulsebar >/dev/null 2>&1

    LOGIN_KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"
    security import "$TMP_DIR/cert.p12" -k "$LOGIN_KEYCHAIN" -P pulsebar -T /usr/bin/codesign >/dev/null
    security add-trusted-cert -d -r trustRoot -k "$LOGIN_KEYCHAIN" "$TMP_DIR/cert.pem" >/dev/null 2>&1 || true
    echo "Certificate '$CERT_NAME' installed."
fi

# Build app bundle
"$ROOT_DIR/scripts/build_app.sh"

# Replace running instance in /Applications
pkill -x PulseBar >/dev/null 2>&1 || true
sleep 0.5
rm -rf /Applications/PulseBar.app
cp -R "$ROOT_DIR/build/PulseBar.app" /Applications/PulseBar.app
open /Applications/PulseBar.app

echo "Installed and launched /Applications/PulseBar.app"
