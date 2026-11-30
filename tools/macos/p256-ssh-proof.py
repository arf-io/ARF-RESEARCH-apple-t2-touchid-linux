#!/usr/bin/env python3
"""Create and verify a disposable P-256 OpenSSH signature. Only public artifacts are saved."""
import argparse
import base64
import hashlib
import os
from pathlib import Path
import secrets
import struct
import subprocess
import sys
import tempfile
import textwrap

ALGORITHM = b"ecdsa-sha2-nistp256"
NAMESPACE = b"t2-touchid-ssh-proof"


def field(data):
    return struct.pack(">I", len(data)) + data


def mpint(raw):
    value = raw.lstrip(b"\0")
    if not value:
        raise ValueError("Zero ECDSA signature component")
    return field((b"\0" if value[0] & 128 else b"") + value)


def native_sign(data, work):
    if sys.platform != "darwin":
        raise ValueError("The built-in Secure Enclave signer requires a logged-in macOS session")
    signer = work / "sep-check"
    subprocess.run(["/usr/bin/xcrun", "--sdk", "macosx", "swiftc", "-target",
                    "x86_64-apple-macosx10.15", Path(__file__).with_name("sep-check.swift"),
                    "-o", signer], check=True)
    message = work / "to-sign"
    message.write_bytes(data)
    capture = work / "capture"
    subprocess.run([signer, "sign-ssh", message, capture], check=True)
    return (capture / "public-point.bin").read_bytes(), (capture / "signature.raw").read_bytes()


def software_control(data):
    from cryptography.hazmat.primitives import hashes, serialization
    from cryptography.hazmat.primitives.asymmetric import ec, utils
    key = ec.generate_private_key(ec.SECP256R1())
    point = key.public_key().public_bytes(serialization.Encoding.X962,
                                          serialization.PublicFormat.UncompressedPoint)
    r, s = utils.decode_dss_signature(key.sign(data, ec.ECDSA(hashes.SHA256())))
    return point, r.to_bytes(32, "big") + s.to_bytes(32, "big")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--software-control", action="store_true",
                        help="use an ephemeral software key to test SSH encoding")
    parser.add_argument("output", type=Path, help="new directory for the verified public artifacts")
    args = parser.parse_args()
    if os.path.lexists(args.output):
        parser.error("Choose a new output directory")
    os.umask(0o077)
    message = secrets.token_bytes(32)
    metadata = field(NAMESPACE) + field(b"") + field(b"sha256")
    signed = b"SSHSIG" + metadata + field(hashlib.sha256(message).digest())
    with tempfile.TemporaryDirectory() as tmp:
        work = Path(tmp)
        if args.software_control:
            point, signature = software_control(signed)
            source = "software-control"
        else:
            point, signature = native_sign(signed, work)
            source = "macos-secure-enclave"
        if len(point) != 65 or point[0] != 4 or len(signature) != 64:
            raise ValueError("Unexpected P-256 public point or signature size")
        key = field(ALGORITHM) + field(b"nistp256") + field(point)
        sig = field(ALGORITHM) + field(mpint(signature[:32]) + mpint(signature[32:]))
        envelope = b"SSHSIG" + struct.pack(">I", 1) + field(key) + metadata + field(sig)
        body = "\n".join(textwrap.wrap(base64.b64encode(envelope).decode("ascii"), 76))
        public = ALGORITHM + b" " + base64.b64encode(key)
        files = {
            "key.pub": public + b" " + source.encode("ascii") + b"\n",
            "allowed_signers": b"proof " + public + b"\n",
            "challenge": message,
            "challenge.sig": ("-----BEGIN SSH SIGNATURE-----\n" + body +
                              "\n-----END SSH SIGNATURE-----\n").encode("ascii"),
        }
        for name, contents in files.items():
            (work / name).write_bytes(contents)
        verify = ["ssh-keygen", "-Y", "verify", "-f", str(work / "allowed_signers"),
                  "-I", "proof", "-n", NAMESPACE.decode("ascii"), "-s", str(work / "challenge.sig")]
        subprocess.run(verify, input=message, check=True)
        if subprocess.run(verify, input=message + b"!", stdout=subprocess.DEVNULL,
                          stderr=subprocess.DEVNULL).returncode == 0:
            raise ValueError("OpenSSH accepted an altered challenge")
        args.output.mkdir(mode=0o700)
        for name, contents in files.items():
            (args.output / name).write_bytes(contents)
    print("OpenSSH verified the {} signature and rejected an altered challenge.".format(source))
    print("Public proof files:", args.output)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        sys.exit(str(error))
