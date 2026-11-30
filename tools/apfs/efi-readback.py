"""Read the Linux-written fixture through Catalina Recovery's APFS EFI driver."""
import argparse
import hashlib
import json
import shutil
import stat
import subprocess
import tempfile
from pathlib import Path

CATALINA_EFI = "1bdfc3793532090eac26b341b7f010a09cfb983205f618960bcd639d3e5df79d"
EDK = Path("/usr/share/edk2/x64")
EXPECTED = {
    "seed.txt": ("seed\\Catalina.txt", b"apple-to-linux\n"),
    "reply.txt": ("linux-result\\Reply.txt", b"linux-to-apple\n"),
    "extent.bin": ("linux-result\\extent", bytes(8190) + b"END!"),
}


def digest(data):
    return hashlib.sha256(data).hexdigest()


def readback(driver, image, output):
    if not all(stat.S_ISREG(p.lstat().st_mode) for p in (image, driver)):
        raise ValueError("inputs must be regular files")
    if image.stat().st_size != 64 * 1024**2 or digest(driver.read_bytes()) != CATALINA_EFI:
        raise ValueError("expected a 64 MiB fixture and the Recovery 19H15 EFI driver")
    output.mkdir()
    with tempfile.TemporaryDirectory() as scratch:
        work = Path(scratch)

        def run(*args):
            subprocess.run(args, cwd=work, check=True, stdout=subprocess.DEVNULL, timeout=60)

        with (work / "shell.img").open("xb") as fat:
            fat.truncate(32 * 1024**2)
        run("mformat", "-i", "shell.img", "::")
        run("mmd", "-i", "shell.img", "::/EFI", "::/EFI/BOOT")
        run("mcopy", "-i", "shell.img", "/usr/share/edk2-shell/x64/Shell_Full.efi", "::/EFI/BOOT/BOOTX64.EFI")
        run("mcopy", "-i", "shell.img", driver, "::/apfs.efi")
        script = ["@echo -off", "fs0:", "load fs0:\\apfs.efi > fs0:\\load.txt",
                  "echo %lasterror% >> fs0:\\load.txt", "connect -r", "map -r"]
        for fs in range(1, 5):
            script.append(f"if exist fs{fs}:\\T2-APFS-FIXTURE-V1 then")
            for name, (source, _) in EXPECTED.items():
                script.append(f"  cp fs{fs}:\\{source} fs0:\\{name}")
            script.append("endif")
        script.append("reset -s")
        (work / "startup.nsh").write_bytes(("\r\n".join(script) + "\r\n").encode("ascii"))
        run("mcopy", "-i", "shell.img", "startup.nsh", "::/startup.nsh")
        with (work / "wrapper.raw").open("xb") as wrapper:
            wrapper.truncate(68 * 1024**2)
        run("sgdisk", "-n", "1:2048:+64M", "-t", "1:AF0A", "wrapper.raw")
        with (work / "wrapper.raw").open("r+b") as wrapper, image.open("rb") as source:
            wrapper.seek(1024**2)
            shutil.copyfileobj(source, wrapper)
        shutil.copyfile(EDK / "OVMF_VARS.4m.fd", work / "vars.fd")
        run("qemu-system-x86_64", "-machine", "q35,accel=kvm", "-cpu", "host", "-m", "512",
            "-nic", "none", "-display", "none", "-monitor", "none", "-serial", "none", "-no-reboot",
            "-drive", f"if=pflash,format=raw,unit=0,readonly=on,file={EDK}/OVMF_CODE.4m.fd",
            "-drive", "if=pflash,format=raw,unit=1,file=vars.fd",
            "-drive", "format=raw,if=virtio,file=shell.img",
            "-drive", "format=raw,if=virtio,readonly=on,file=wrapper.raw")
        run("mcopy", "-i", "shell.img", "::/load.txt", "load.txt")
        log = (work / "load.txt").read_text(encoding="utf-16")
        (output / "apple-efi.log").write_text(log)
        if "apfs_efi_osx-1412.141.1" not in log or log.strip().splitlines()[-1] != "0x0":
            raise RuntimeError("Apple EFI driver did not report a successful mount")
        hashes = {}
        for name, (source, expected) in EXPECTED.items():
            run("mcopy", "-i", "shell.img", f"::/{name}", name)
            data = (work / name).read_bytes()
            if data != expected:
                raise ValueError(f"Recovery EFI returned unexpected contents for {source}")
            hashes[source] = digest(data)
        report = {"driver_sha256": CATALINA_EFI, "image_sha256": digest(image.read_bytes()),
                  "files_read_by_apple_efi": hashes, "fixture_attached_read_only": True}
        (output / "readback.json").write_text(json.dumps(report, indent=2) + "\n")
        print(f"Apple EFI verified {len(hashes)} files")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("driver", type=Path)
    parser.add_argument("image", type=Path)
    parser.add_argument("new_output", type=Path)
    args = parser.parse_args()
    readback(args.driver.absolute(), args.image.absolute(), args.new_output.absolute())
