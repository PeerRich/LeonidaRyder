# Code signing

macOS ties permissions such as Bluetooth and the camera to an app's *designated requirement*. An ad-hoc signature has only the hash of that one build, so each update looked like a different app: macOS asked again, and Privacy settings could list LeonidaRyder twice.

Since 0.0.7 releases are signed with one self-signed certificate, "LeonidaRyder Local Signing". The requirement is the same for every build:

```
identifier "com.peerrich.LeonidaRyder" and certificate leaf = H"ba27d1ded943e2b8a467d667bc4c036c1f86d5bb"
```

Another app cannot meet it without the private key. The certificate does not come from Apple, so the app is still not notarized and macOS still blocks the first launch.

## Where the key is

On the Mac that makes the releases, in `~/.leonidaryder-signing/`, readable only by its user and never in this repository:

| File | Content |
| --- | --- |
| `LeonidaRyder-Local-Signing.p12` | Backup of the certificate and private key |
| `p12-password.txt` | Password of the backup |
| `signing.keychain-db` | Keychain with only this key, which `codesign` uses |
| `keychain-password.txt` | Password of that keychain |
| `certificate.pem` | The public certificate |

The key has a keychain of its own because `codesign` can use the login keychain without a dialog only after somebody types the login password. The certificate is not trusted system-wide. Signing and checking do not need that.

**Keep a copy of this folder in a safe place.** With a new certificate, macOS asks everybody for permission once more.

## Building

`scripts/build-app.sh` signs with this certificate if the folder is there and prints the requirement. Set `LEONIDARYDER_SIGNING` to use another folder. Without the folder it signs ad hoc and says so. To make releases on a second Mac, copy the folder there with its permissions.

To check an app:

```sh
codesign --verify --deep --strict -v build/LeonidaRyder.app
codesign --display --requirements - build/LeonidaRyder.app
```

## Making a new certificate

Only if the key is lost or has leaked. Move the old folder away first.

```sh
umask 077; mkdir ~/.leonidaryder-signing; cd ~/.leonidaryder-signing
cat > cert.cnf <<'END'
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = LeonidaRyder Local Signing
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
END
/usr/bin/openssl req -x509 -newkey rsa:3072 -sha256 -nodes -days 7300 -config cert.cnf -keyout key.tmp -out certificate.pem
/usr/bin/openssl rand -hex 24 > p12-password.txt
/usr/bin/openssl rand -hex 24 > keychain-password.txt
/usr/bin/openssl pkcs12 -export -inkey key.tmp -in certificate.pem -name "LeonidaRyder Local Signing" \
    -out LeonidaRyder-Local-Signing.p12 -passout file:p12-password.txt
rm key.tmp cert.cnf
# Through standard input, so that no password is in the list of running programs.
k="$PWD/signing.keychain-db"; p=$(cat keychain-password.txt)
security -i <<END
create-keychain -p $p "$k"
set-keychain-settings "$k"
unlock-keychain -p $p "$k"
import "$PWD/LeonidaRyder-Local-Signing.p12" -k "$k" -f pkcs12 -x -T /usr/bin/codesign -P $(cat p12-password.txt)
set-key-partition-list -S apple-tool:,apple: -s -k $p "$k"
END
```
