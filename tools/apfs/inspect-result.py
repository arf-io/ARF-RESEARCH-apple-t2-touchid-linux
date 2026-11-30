"""Check the fixture from an independent APFS parser and emit a JSON receipt."""
import hashlib
import json
import stat
import sys
from pathlib import Path

from dissect.apfs import APFS


def check(condition, description):
    if not condition:
        raise ValueError(description)


def inspect(image):
    rows = []
    with image.open("rb") as stream:
        volume, = APFS(stream).volumes
        check(volume.name == "T2Compat", "unexpected volume")
        for directory, file, hard, soft, owner, group, mode, text, attr in [
            ("seed", "Catalina.txt", "hard", "soft", 501, 20, 0o640, b"apple-to-linux\n", b"seed-value"),
            ("linux-result", "Reply.txt", "reply-hard", "reply-soft", 502, 21, 0o604, b"linux-to-apple\n", b"changed-value"),
        ]:
            prefix = f"/{directory}/"
            inode = volume.get(prefix + file)
            with inode.open() as content, inode.xattr["org.example.apfs-fixture"].open() as value:
                check(content.read() == text and value.read() == attr, file + " contents or attribute")
            check((inode.uid, inode.gid, stat.S_IMODE(inode.mode)) == (owner, group, mode), file + " metadata")
            check(volume.get(prefix + hard).oid == inode.oid, file + " hard link")
            check(volume.get(prefix + soft).readlink() == file, file + " symlink")
            rows.append({"path": prefix + file, "uid": owner, "gid": group, "mode": oct(mode),
                         "hard_link_same_inode": True, "symlink_target": file, "xattr": attr.decode()})
        check(set(volume.get("/linux-result").listdir()) == {"Reply.txt", "reply-hard", "reply-soft", "extent"},
              "unexpected directory entries after rename and deletion")
        with volume.get("/linux-result/extent").open() as extent:
            check(extent.read() == bytes(8190) + b"END!", "extent contents")
        stream.seek(0)
        return {"image_sha256": hashlib.file_digest(stream, "sha256").hexdigest(),
                "reader": "dissect.apfs", "files": rows, "extent_and_directory_verified": True}


if __name__ == "__main__":
    print(json.dumps(inspect(Path(sys.argv[1])), indent=2))
