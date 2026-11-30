"""Exercise libfprint's virtual storage device with two synthetic account labels."""
import os
from pathlib import Path
import socket
import tempfile
import gi
gi.require_version("FPrint", "2.0")
from gi.repository import FPrint, GLib

with tempfile.TemporaryDirectory() as tmp:
    path = str(Path(tmp) / "fixture.sock")
    os.environ["FP_VIRTUAL_DEVICE_STORAGE"] = path
    os.environ["FP_DRIVERS_ALLOWLIST"] = "virtual_device_storage"
    ctx = FPrint.Context()
    dev, = [d for d in ctx.get_devices() if d.get_driver() == "virtual_device_storage"]
    dev.open_sync()
    assert Path(path).is_socket()

    def send_scan(label):
        with socket.socket(socket.AF_UNIX) as sock:
            sock.connect(path)
            sock.sendall(("SCAN " + label).encode("ascii"))
        return False

    def enroll(user, finger, label):
        template = FPrint.Print.new(dev)
        template.set_username(user)
        template.set_finger(finger)
        for i in range(dev.get_nr_enroll_stages()):
            GLib.timeout_add(100 * (i + 1), send_scan, label)
        enrolled = dev.enroll_sync(template)
        assert enrolled.get_username() == user
        return enrolled

    def matches(label, enrolled):
        GLib.timeout_add(100, send_scan, label)
        result, _ = dev.verify_sync(enrolled)
        return result

    try:
        assert not dev.list_prints_sync()
        original = enroll("existing", FPrint.Finger.RIGHT_INDEX, "original")
        additional = enroll("existing", FPrint.Finger.LEFT_THUMB, "additional")
        new = enroll("new-user", FPrint.Finger.LEFT_INDEX, "new-user-test")
        assert len(dev.list_prints_sync()) == 3
        assert matches("additional", additional) and not matches("original", additional)
        assert matches("new-user-test", new) and not matches("original", new)
        dev.delete_print_sync(additional)
        assert len(dev.list_prints_sync()) == 2 and matches("original", original)
        dev.delete_print_sync(new)
        remaining, = dev.list_prints_sync()
        assert remaining.equal(original)
        dev.delete_print_sync(original)
        assert not dev.list_prints_sync()
        print("Virtual libfprint enrollment, match, mismatch and selective deletion passed for both test users.")
    finally:
        dev.close_sync()
