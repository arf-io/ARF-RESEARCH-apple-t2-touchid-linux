#!/bin/bash
# Double-click in Finder from a signed-in Catalina desktop.
set -eu
umask 077
if [[ $(uname -s) != Darwin ]]; then
    echo 'Open Prove-T2-SSH.command in the macOS account that has Touch ID enrolled.' >&2
    exit 1
fi
here=$(cd -- "$(dirname -- "$0")" && pwd -P)
if ! /usr/bin/xcrun --find swiftc >/dev/null 2>&1 || ! command -v python3 >/dev/null; then
    echo 'This proof needs the Xcode Command Line Tools (swiftc) and Python 3.' >&2
    exit 1
fi
# Finder may omit Homebrew from PATH. Prefer a verifier already on PATH.
preferred=$(command -v ssh-keygen || :)
verifier=''
for candidate in "$preferred" /usr/local/opt/openssh/bin/ssh-keygen /usr/local/bin/ssh-keygen /usr/bin/ssh-keygen; do
    [[ -x $candidate ]] || continue
    usage=$("$candidate" '-?' 2>&1 || :)
    if [[ $usage == *'-Y verify'* ]]; then
        verifier=$candidate
        break
    fi
done
if [[ -z $verifier ]]; then
    echo 'Install an OpenSSH build with ssh-keygen -Y verify, then reopen this file.' >&2
    exit 1
fi
export PATH="${verifier%/*}:$PATH"
mkdir -p "$here/../../evidence/local/ssh"
proof="$here/../../evidence/local/ssh/t2-ssh-proof-$(date +%Y%m%d-%H%M%S)-$(uuidgen)"
echo 'Touch the built-in sensor when macOS asks to sign the SSH challenge.'
exec python3 "$here/p256-ssh-proof.py" "$proof"
