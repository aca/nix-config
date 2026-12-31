#!/bin/bash
# install.sh <built .app> <destination .app> <key directory>
#
# Signs the app with a certificate made once for this user. macOS ties the Accessibility
# permission to bundle id and certificate, so that it outlasts new versions.
set -euo pipefail
umask 077
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
src=$1 dest=$2 keys=$3
[[ $dest == "$HOME/Applications/bspm.app" && $keys == /*/bspm ]] || { echo "bspm: bad destination" >&2; exit 1; }
if [[ -L $dest || ( -e $dest && ! -f $dest/Contents/Resources/build ) ]]; then
  echo "bspm: refusing to replace an unmanaged app at $dest" >&2
  exit 1
fi
keychain=$keys/signing.keychain-db
password=bspm # what protects the key is that only the owner can enter the directory

mkdir -p "$keys"
chmod 700 "$keys"
if [[ -e $keychain && $(cat "$dest/Contents/Resources/build" 2> /dev/null) == "$src" ]] &&
    codesign --verify "$dest" 2> /dev/null; then
  exit 0
fi

if [[ ! -e $keychain ]]; then
  echo "bspm: making a signing certificate in $keys" >&2
  tmp=$(mktemp -d "$keys/new.XXXXXX")
  trap 'rm -rf "$tmp"' EXIT
  cat > "$tmp/conf" <<'CONF'
[req]
distinguished_name = name
x509_extensions = ext
prompt = no
[name]
CN = bspm local signing
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
CONF
  openssl req -x509 -newkey rsa:2048 -nodes -sha256 -days 36500 -config "$tmp/conf" \
    -keyout "$tmp/key" -out "$tmp/cert" 2> /dev/null
  openssl pkcs12 -export -inkey "$tmp/key" -in "$tmp/cert" -passout pass:$password -out "$tmp/p12"
  security create-keychain -p $password "$tmp/keychain-db"
  security import "$tmp/p12" -k "$tmp/keychain-db" -f pkcs12 -P $password -T /usr/bin/codesign > /dev/null
  security set-key-partition-list -S apple-tool:,apple: -s -k $password "$tmp/keychain-db" > /dev/null
  mv "$tmp/keychain-db" "$keychain"
  rm -rf "$tmp"
  trap - EXIT
fi

echo "bspm: installing $dest" >&2
umask 022
mkdir -p "$HOME/Applications"
stage=$(mktemp -d "$HOME/Applications/.bspm.XXXXXX")
trap 'rm -rf "$stage"' EXIT
new=$stage/bspm.app
mkdir -p "$new/Contents/MacOS" "$new/Contents/Resources"
cp "$src/Contents/Info.plist" "$new/Contents/"
cp "$src/Contents/MacOS/bspm" "$new/Contents/MacOS/"
echo "$src" > "$new/Contents/Resources/build"
chmod -R u+w "$new"
security unlock-keychain -p $password "$keychain"
# Hardened runtime: nobody can load code into it to borrow its permission.
codesign --force --timestamp=none --options runtime --keychain "$keychain" --sign "bspm local signing" "$new"
codesign --verify --strict "$new"
rm -rf "$dest"
mv "$new" "$dest"
