#!/usr/bin/env bash
# Only new regular files in the named output directory are attached to QEMU.
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd)
[[ $# == 2 ]] || { echo 'usage: linux-run.sh --linux-control|RECOVERY-SEED.raw NEW-DIRECTORY' >&2; exit 2; }
input=$1
out=$(realpath -m -- "$2")
kernel=$(uname -r)
module=$(modinfo -n apfs)
mkdir -- "$out"
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
image="$out/linux-result.raw"
marker=''
if [[ $input == --linux-control ]]; then
    truncate -s 64M "$image"
    mkapfs -L T2Compat "$image"
    marker=t2_linux_control
    echo 'seed_origin=apfsprogs Linux control' > "$out/run.txt"
else
    [[ -f $input && ! -L $input && $(stat -c %s -- "$input") == 67108864 ]]
    cp --reflink=auto --sparse=always -- "$input" "$image"
    sha256sum -- "$input" > "$out/source.sha256"
    echo 'seed_origin=caller-supplied; see Recovery create log for provenance' > "$out/run.txt"
fi
# Reject an unexpected disk layout before starting the guest.
[[ $(dd if="$image" bs=1 skip=32 count=4 status=none) == NXSB ]]
root="$work/root"
mkdir -p "$root"/{bin,proc,dev,sys,lib64,etc,mnt}
add_binary() {
    local src=$1 dst=$2 so
    cp -L -- "$src" "$root/bin/$dst"
    while read -r so; do
        mkdir -p "$root$(dirname -- "$so")"
        cp -L -- "$so" "$root$so"
    done < <(ldd "$src" | awk '/=> \// {print $3} /^[[:space:]]*\// {print $1}')
}
add_binary /usr/lib/initcpio/busybox busybox
for tool in mount insmod getfattr tr; do add_binary "$(command -v "$tool")" "$tool"; done
ln -s busybox "$root/bin/sh"
ln -s /proc/self/mounts "$root/etc/mtab"
case $module in
    *.zst) zstd -dc -- "$module" > "$root/apfs.ko" ;;
    *.xz) xz -dc -- "$module" > "$root/apfs.ko" ;;
    *.ko) cp -- "$module" "$root/apfs.ko" ;;
    *) echo "Unsupported module format: $module" >&2; exit 2 ;;
esac
install -m755 "$here/guest-init.sh" "$root/init"
install -m644 "$here/fixture.sh" "$root/fixture.sh"
(cd "$root" && find . -print0 | cpio --null --quiet -o -H newc | gzip -1) > "$work/guest.cpio.gz"
{
    printf 'kernel=%s\n' "$kernel"
    modinfo -F version apfs
    (cd "$root" && sha256sum apfs.ko)
    pacman -Q linux-apfs-rw-dkms apfsprogs
} >> "$out/run.txt"
# An explicit raw file block node prevents format guessing or external backing paths.
python - "$image" > "$work/block.json" <<'PY'
import json, sys
print(json.dumps({"driver":"raw","node-name":"fixture","file":{"driver":"file","filename":sys.argv[1]}}))
PY
timeout 90 qemu-system-x86_64 -machine q35,accel=kvm -cpu host -m 512 -no-reboot \
    -display none -nic none -nodefaults -serial stdio -monitor none \
    -kernel "/usr/lib/modules/$kernel/vmlinuz" -initrd "$work/guest.cpio.gz" \
    -append "console=ttyS0 quiet panic=1 $marker" -blockdev "$(cat "$work/block.json")" \
    -device virtio-blk-pci,drive=fixture > "$out/guest.log" 2>&1
grep -Fxq 'fixture-exit=0' < <(tr -d '\r' < "$out/guest.log") || { cat "$out/guest.log" >&2; exit 1; }
apfsck "$image" > "$out/apfsprogs-check.log" 2>&1
(cd "$out" && sha256sum linux-result.raw > result.sha256)
printf 'Linux checks passed. Result image: %s\n' "$image"
