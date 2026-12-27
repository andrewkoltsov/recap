#!/bin/bash
# Local code signing identity for Recap. macOS ties privacy permissions to the
# signature: an ad hoc one changes with every build, this one does not.
#   ./signing.sh setup   create the identity once in the login keychain
#   ./signing.sh id      print its SHA-1, fail if it is missing or ambiguous
# The certificate is never added to the trusted roots. The private key exists
# outside the keychain only in a temporary folder while it is being imported.
set -euo pipefail
name="Recap Local Signing"
find_ids() {
  /usr/bin/security find-identity -p codesigning |
    /usr/bin/awk -v n="\"$name\"" 'index($0, n) { print $2 }' | /usr/bin/sort -u
}
ids=$(find_ids)
count=$(printf '%s' "$ids" | /usr/bin/grep -c . || true)
if [[ $count -gt 1 ]]; then
  echo "Several \"$name\" identities found. Keep the original one in Keychain Access." >&2
  exit 1
fi
case "${1:-}" in
id)
  if [[ $count -eq 0 ]]; then
    echo "No \"$name\" identity. Run ./signing.sh setup once." >&2
    exit 1
  fi
  echo "$ids"
  ;;
setup)
  if [[ $count -eq 1 ]]; then
    echo "Already exists: $ids"
    exit 0
  fi
  umask 077
  dir=$(/usr/bin/mktemp -d "${TMPDIR:-/tmp}/recap-signing.XXXXXXXX")
  trap '/bin/rm -rf "$dir"' EXIT
  /bin/cat >"$dir/config" <<CONF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $name
[ext]
basicConstraints = critical,CA:FALSE
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
CONF
  /usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -sha256 -days 3650 \
    -config "$dir/config" -keyout "$dir/key" -out "$dir/cert" 2>/dev/null
  pass=$(/usr/bin/openssl rand -hex 24)
  export pass
  /usr/bin/openssl pkcs12 -export -name "$name" -inkey "$dir/key" -in "$dir/cert" \
    -out "$dir/identity.p12" -passout env:pass
  # -x: the key cannot be exported again. Only codesign is preauthorised.
  /usr/bin/security import "$dir/identity.p12" -f pkcs12 -P "$pass" -x \
    -k "$HOME/Library/Keychains/login.keychain-db" -T /usr/bin/codesign
  echo "Created: $("$0" id)"
  ;;
*)
  echo "Usage: $0 setup | id" >&2
  exit 2
  ;;
esac
