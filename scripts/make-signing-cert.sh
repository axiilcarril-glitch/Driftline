#!/usr/bin/env bash
# Creates a self-signed code-signing identity "Driftline Self-Signed" in your login keychain.
# Signing every release with the same identity keeps macOS permissions across updates.
# Safe to re-run: does nothing if the identity already exists.
set -euo pipefail
NAME="Driftline Self-Signed"
OUT="${1:-$HOME/Driftline-signing}"

if security find-identity -v -p codesigning | grep -q "\"$NAME\""; then
  echo "\"$NAME\" already exists. Nothing to do."; exit 0
fi

mkdir -p "$OUT"; chmod 700 "$OUT"
cat > "$OUT/cert.cnf" <<CNF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $NAME
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
CNF

PASS=$(openssl rand -hex 16)
openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -config "$OUT/cert.cnf" \
  -keyout "$OUT/key.pem" -out "$OUT/cert.pem" 2>/dev/null
openssl pkcs12 -export -legacy -inkey "$OUT/key.pem" -in "$OUT/cert.pem" -name "$NAME" \
  -out "$OUT/driftline-signing.p12" -passout "pass:$PASS" 2>/dev/null \
  || openssl pkcs12 -export -inkey "$OUT/key.pem" -in "$OUT/cert.pem" -name "$NAME" \
     -out "$OUT/driftline-signing.p12" -passout "pass:$PASS"
printf '%s\n' "$PASS" > "$OUT/p12-password.txt"; chmod 600 "$OUT"/*

security import "$OUT/driftline-signing.p12" -k "$HOME/Library/Keychains/login.keychain-db" \
  -P "$PASS" -T /usr/bin/codesign
echo "macOS will now ask for your password to trust the certificate for code signing."
security add-trusted-cert -r trustRoot -p codeSign -k "$HOME/Library/Keychains/login.keychain-db" "$OUT/cert.pem"
rm -f "$OUT/key.pem"

echo
echo "Done. Keep $OUT/driftline-signing.p12 and p12-password.txt somewhere safe (not in git)."
echo "Use the same identity for every release, or users will have to re-grant permissions."
