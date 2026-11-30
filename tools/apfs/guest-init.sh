#!/bin/sh
set -eu
export PATH=/bin
/bin/busybox --install -s /bin
mount -t devtmpfs dev /dev
mount -t proc proc /proc
mount -t sysfs sys /sys
finish() { echo "fixture-exit=$?"; sync; poweroff -f; }
trap finish EXIT
insmod /apfs.ko
[ -b /dev/vda ]
[ "$(cat /sys/block/vda/size)" = 131072 ]
mount_ro() { mount -t apfs -o ro,vol=0,cknodes /dev/vda /mnt; }
mount_rw() { mount -t apfs -o rw,readwrite,vol=0,cknodes /dev/vda /mnt; }
if grep -qw t2_linux_control /proc/cmdline; then
    mount_rw
    sh /fixture.sh seed /mnt
    sync
    umount /mnt
fi
mount_ro
sh /fixture.sh verify-seed /mnt
umount /mnt
mount_rw
sh /fixture.sh mutate /mnt
sync
umount /mnt
mount_ro
sh /fixture.sh verify-result /mnt
umount /mnt
