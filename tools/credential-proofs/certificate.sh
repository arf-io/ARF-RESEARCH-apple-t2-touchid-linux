#!/usr/bin/env bash
# Issue a disposable client certificate and verify possession of its leaf key.
set -euo pipefail
umask 077
proof=
case $# in
    0) ;;
    1) proof=$(cd -- "$1" && pwd -P) ;;
    *) echo "Usage: certificate.sh [SSH_PROOF_DIRECTORY]" >&2; exit 2 ;;
esac
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
cd "$work"
for ca in issuer untrusted; do
    openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 1 \
        -subj "/CN=$ca" -addext basicConstraints=critical,CA:TRUE \
        -addext keyUsage=critical,keyCertSign -keyout "$ca.key" -out "$ca.pem" 2>/dev/null
done
printf '%s\n' 'basicConstraints=critical,CA:FALSE' 'keyUsage=critical,digitalSignature' \
    'extendedKeyUsage=clientAuth' > leaf.ext
if [[ -n $proof ]]; then
    ssh-keygen -e -m PKCS8 -f "$proof/key.pub" > capture.pub
    openssl x509 -new -subj /CN=ssh-proof-client -force_pubkey capture.pub -CA issuer.pem \
        -CAkey issuer.key -set_serial 1 -days 1 -extfile leaf.ext -out leaf.pem
else
    openssl req -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -subj /CN=fixture-client \
        -keyout leaf.key -out leaf.csr 2>/dev/null
    openssl x509 -req -CA issuer.pem -CAkey issuer.key -set_serial 1 -days 1 \
        -in leaf.csr -extfile leaf.ext -out leaf.pem 2>/dev/null
fi
openssl verify -purpose sslclient -CAfile issuer.pem leaf.pem
if openssl verify -purpose sslclient -CAfile untrusted.pem leaf.pem >/dev/null 2>&1; then exit 1; fi
openssl x509 -in leaf.pem -pubkey -noout > leaf.pub
if [[ -n $proof ]]; then
    ssh-keygen -i -m PKCS8 -f leaf.pub > certified.ssh
    read -r algorithm point _ < certified.ssh
    [[ $algorithm == ecdsa-sha2-nistp256 ]]
    printf 'proof %s %s\n' "$algorithm" "$point" > certified.signers
    verify=(ssh-keygen -Y verify -f certified.signers -I proof -n t2-touchid-ssh-proof -s "$proof/challenge.sig")
    "${verify[@]}" < "$proof/challenge"
    cat "$proof/challenge" > changed
    printf x >> changed
    if "${verify[@]}" < changed >/dev/null 2>&1; then exit 1; fi
    echo 'PASS certificate for captured P-256 public key, SSH proof of possession, wrong CA and altered challenge'
else
    openssl rand -out challenge 32
    openssl dgst -sha256 -sign leaf.key -out signature challenge
    openssl dgst -sha256 -verify leaf.pub -signature signature challenge
    printf x >> challenge
    if openssl dgst -sha256 -verify leaf.pub -signature signature challenge >/dev/null 2>&1; then exit 1; fi
    echo 'PASS software P-256 client certificate chain, proof of possession, wrong CA and altered challenge'
fi
