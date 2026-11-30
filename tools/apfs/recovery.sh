#!/bin/sh
# Use /bin/sh in the Terminal of Intel Catalina Recovery.
set -eu
usage() { echo 'usage: recovery.sh create NEW-DIR | verify RESULT.raw NEW-DIR' >&2; exit 2; }
case ${1-} in
    create) [ "$#" = 2 ] || usage; output=$2 ;;
    verify) [ "$#" = 3 ] || usage; image=$2; output=$3 ;;
    *) usage ;;
esac
action=$1
[ -x /usr/bin/sw_vers ] || { echo 'Requires native Catalina tools' >&2; exit 1; }
[ "$(/usr/bin/sw_vers -productVersion)" = 10.15.7 ] || { echo 'Expected Catalina 10.15.7' >&2; exit 1; }
case "$0" in */*) here=$(cd "${0%/*}" && pwd);; *) here=$(pwd);; esac
if [ "$action" = verify ]; then
    [ -f "$image" ] && [ ! -L "$image" ] && [ "$(/usr/bin/stat -f %z "$image")" = 67108864 ] || exit 1
    case "$image" in /*) ;; *) image="$PWD/$image";; esac
fi
mkdir "$output"
output=$(cd "$output" && pwd)
exec > "$output/recovery.log" 2>&1
/usr/bin/sw_vers
tmp=$(/usr/bin/mktemp -d /tmp/t2-apfs.XXXXXXXX)
mnt=$tmp/mnt
mkdir "$mnt"
device=''
detach() {
    if [ -n "$device" ]; then /usr/bin/hdiutil detach "$device"; device=''; fi
}
cleanup() {
    rc=$?
    trap - EXIT
    detach || exit 1
    /bin/rm -f "$tmp/attach.plist"
    /usr/bin/perl -e 'for (@ARGV) { rmdir($_) or die "rmdir $_: $!" }' "$mnt" "$tmp"
    exit "$rc"
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM
attach() {
    /usr/bin/hdiutil attach -plist -imagekey diskimage-class=CRawDiskImage "$@" "$image" > "$tmp/attach.plist"
    device=$(/usr/libexec/PlistBuddy -c 'Print :system-entities:0:dev-entry' "$tmp/attach.plist")
    /usr/bin/perl -e 'exit($ARGV[0] =~ m{^/dev/disk[0-9]+$} ? 0 : 1)' "$device"
}
assert_mount() {
    i=0
    while /usr/libexec/PlistBuddy -c "Print :system-entities:$i" "$tmp/attach.plist" >/dev/null 2>&1; do
        path=$(/usr/libexec/PlistBuddy -c "Print :system-entities:$i:mount-point" "$tmp/attach.plist" 2>/dev/null || :)
        [ "$path" != "$mnt" ] || return 0
        i=$((i+1))
    done
    echo 'Fixture mount missing from image attachment' >&2
    return 1
}
if [ "$action" = create ]; then
    image=$output/recovery-seed.raw
    dd if=/dev/zero of="$image" bs=1048576 count=64
    attach -nomount
    # Only the attachment returned for the newly created 64 MiB regular file.
    /sbin/newfs_apfs -v T2Compat "$device"
    detach
    attach -owners on -nobrowse -mountpoint "$mnt"
    assert_mount
    /bin/sh "$here/fixture.sh" seed "$mnt"
    detach
fi
attach -readonly -nomount
/sbin/fsck_apfs -n "/dev/r${device#/dev/}"
detach
attach -readonly -owners on -nobrowse -mountpoint "$mnt"
assert_mount
if [ "$action" = create ]; then mode=verify-seed; else mode=verify-result; fi
/bin/sh "$here/fixture.sh" "$mode" "$mnt"
detach
echo "PASS Catalina $action"
