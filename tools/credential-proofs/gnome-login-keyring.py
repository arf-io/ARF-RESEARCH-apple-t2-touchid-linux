#!/usr/bin/env python3
"""Exercise an encrypted GNOME Login collection using only disposable state."""
import os
from pathlib import Path
import secrets
import subprocess
import sys
import tempfile
import time

SERVICE = "org.freedesktop.secrets"
COLLECTION = "/org/freedesktop/secrets/collection/login"


def exercise_startup():
    # Called only on a new private bus with private XDG directories.
    runtime = Path(os.environ["XDG_RUNTIME_DIR"])
    if (not runtime.parent.name.startswith("login-collection-")
            or Path(os.environ["HOME"]) != runtime.parent / "home"
            or Path(os.environ["XDG_DATA_HOME"]) != runtime.parent / "data"
            or Path(os.environ["GNOME_KEYRING_CONTROL"]) != runtime / "keyring"):
        raise RuntimeError("This check requires a disposable fixture session")
    bus = ["busctl", "--address=" + os.environ["DBUS_SESSION_BUS_ADDRESS"]]
    daemon = subprocess.Popen(
        ["gnome-keyring-daemon", "--foreground", "--components=secrets", "--unlock",
         "--control-directory", os.environ["GNOME_KEYRING_CONTROL"]],
        stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
    )
    try:
        daemon.stdin.write(sys.stdin.buffer.read())
        daemon.stdin.close()
        for _ in range(100):
            owner = subprocess.run(
                bus + ["call", "org.freedesktop.DBus", "/org/freedesktop/DBus",
                       "org.freedesktop.DBus", "GetConnectionUnixProcessID", "s", SERVICE],
                capture_output=True, text=True,
            )
            if owner.stdout.strip() == f"u {daemon.pid}":
                state = subprocess.run(
                    bus + ["get-property", SERVICE, COLLECTION,
                           "org.freedesktop.Secret.Collection", "Locked"],
                    capture_output=True, text=True,
                )
                if state.stdout.strip() in ("b true", "b false"):
                    print(state.stdout.strip())
                    return
            if daemon.poll() is not None:
                break
            time.sleep(.05)
        raise RuntimeError("Disposable Login collection did not appear")
    finally:
        daemon.terminate()
        daemon.wait(timeout=5)


def main():
    with tempfile.TemporaryDirectory(prefix="login-collection-") as tmp:
        root = Path(tmp)
        env = {"PATH": "/usr/bin:/bin"}
        for key, folder in (("HOME", "home"), ("XDG_CONFIG_HOME", "config"),
                            ("XDG_CACHE_HOME", "cache"), ("XDG_DATA_HOME", "data")):
            (root / folder).mkdir(mode=0o700)
            env[key] = str(root / folder)
        password = secrets.token_bytes(32).hex().encode()
        for i, (label, credential, expected) in enumerate((
            ("Create disposable Login collection", password, b"b false"),
            ("Start with incorrect secret", secrets.token_hex(32).encode(), b"b true"),
            ("Start with enrolled secret", password, b"b false"),
        )):
            runtime = root / f"session-{i}"
            runtime.mkdir(mode=0o700)
            env.update(XDG_RUNTIME_DIR=str(runtime), GNOME_KEYRING_CONTROL=str(runtime / "keyring"))
            result = subprocess.run(
                ["dbus-run-session", "--", sys.executable, str(Path(__file__).resolve()), "--fixture"],
                env=env, input=credential, stdout=subprocess.PIPE, check=True, timeout=12,
            )
            if result.stdout.strip() != expected:
                raise RuntimeError(f"Unexpected collection lock state during {label}")
            print(f"{label} — {'locked' if expected == b'b true' else 'unlocked'}", flush=True)


if __name__ == "__main__":
    if sys.argv[1:] == ["--fixture"] and os.environ.get("GNOME_KEYRING_CONTROL"):
        exercise_startup()
    elif not sys.argv[1:]:
        main()
    else:
        sys.exit("Run without arguments to create disposable sessions.")
