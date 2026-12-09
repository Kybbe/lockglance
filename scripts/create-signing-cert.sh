#!/usr/bin/env bash
# Creates a local self-signed code-signing identity ("LockGlance Local") in its own keychain,
# ~/Library/Keychains/lockglance.keychain-db, which build-app.sh then finds and uses automatically.
#
# Why: macOS ties permissions (Calendars, Photos, Automation) to the app's signature. Ad-hoc builds get a
# new signature on every rebuild, so macOS would ask again each time. A stable local certificate keeps them.
# The certificate isn't trusted for anything else; it only gives the app a stable identity on this Mac.
# The separate keychain (with a non-secret password) means no prompts and no changes to your login keychain.
set -euo pipefail

NAME="${CERT_NAME:-LockGlance Local}"
KEYCHAIN="$HOME/Library/Keychains/lockglance.keychain-db"
KC_PASS="lockglance"   # not a secret: the keychain only holds this throwaway signing key

if [[ -f "$KEYCHAIN" ]] && security find-identity -p codesigning "$KEYCHAIN" | grep -q "$NAME"; then
    echo "Signing identity \"$NAME\" already exists in $KEYCHAIN"
    exit 0
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/cert.cnf" <<EOF
[ req ]
distinguished_name = dn
x509_extensions = ext
prompt = no
[ dn ]
CN = $NAME
[ ext ]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
EOF

openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -config "$TMP/cert.cnf" \
    -keyout "$TMP/key.pem" -out "$TMP/cert.pem" 2>/dev/null
P12_PASS="lockglance-$$"
openssl pkcs12 -export -legacy -inkey "$TMP/key.pem" -in "$TMP/cert.pem" -name "$NAME" \
    -out "$TMP/id.p12" -passout "pass:$P12_PASS" 2>/dev/null \
  || openssl pkcs12 -export -inkey "$TMP/key.pem" -in "$TMP/cert.pem" -name "$NAME" \
    -out "$TMP/id.p12" -passout "pass:$P12_PASS"

[[ -f "$KEYCHAIN" ]] || security create-keychain -p "$KC_PASS" "$KEYCHAIN"
security set-keychain-settings "$KEYCHAIN"          # no auto-lock timeout
security unlock-keychain -p "$KC_PASS" "$KEYCHAIN"
security import "$TMP/id.p12" -k "$KEYCHAIN" -P "$P12_PASS" -T /usr/bin/codesign >/dev/null
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$KC_PASS" "$KEYCHAIN" >/dev/null

# Add to the keychain search list (keeping the existing ones) so codesign can find the identity.
EXISTING=$(security list-keychains -d user | tr -d '"' | xargs)
case " $EXISTING " in
    *" $KEYCHAIN "*) ;;
    *) security list-keychains -d user -s $EXISTING "$KEYCHAIN" ;;
esac

echo "Created signing identity \"$NAME\" in $KEYCHAIN"
