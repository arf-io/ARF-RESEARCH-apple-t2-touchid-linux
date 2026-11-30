#!/bin/sh
# Used unchanged on Catalina Recovery and in the Linux guest.
set -eu
action=${1:?expected seed, verify-seed, mutate or verify-result}
root=${2:?expected a mounted disposable fixture volume}
case "$0" in */*) script_dir=$(cd "${0%/*}" && pwd);; *) script_dir=$(pwd);; esac
cd "$root"
if [ -x /usr/bin/sw_vers ]; then platform=Darwin; else platform=$(uname -s); fi
attr=org.example.apfs-fixture

set_attr() {
    if [ "$platform" = Darwin ]; then /usr/bin/perl "$script_dir/recovery-attr.pl" set "$1" "$attr" "$2"
    else setfattr -n "osx.$attr" -v "$2" "$1"; fi
}
get_attr() {
    if [ "$platform" = Darwin ]; then /usr/bin/perl "$script_dir/recovery-attr.pl" get "$1" "$attr"
    else getfattr --only-values -n "osx.$attr" "$1"; fi
}
metadata() {
    if [ "$platform" = Darwin ]; then stat -f '%Lp %u %g %l' "$1"
    else stat -c '%a %u %g %h' "$1"; fi
}
link_target() {
    if [ "$platform" = Darwin ]; then /usr/bin/perl -e 'print readlink($ARGV[0]) // die $!' "$1"
    else readlink "$1"; fi
}
check_seed() {
    [ "$(cat T2-APFS-FIXTURE-V1)" = 't2-apfs-roundtrip-v1' ]
    [ "$(cat seed/Catalina.txt)" = 'apple-to-linux' ]
    [ "$(cat seed/catalina.TXT)" = 'apple-to-linux' ]
    [ "$(metadata seed/Catalina.txt)" = '640 501 20 2' ]
    [ seed/Catalina.txt -ef seed/hard ]
    [ "$(link_target seed/soft)" = 'Catalina.txt' ]
    [ "$(cat seed/soft)" = 'apple-to-linux' ]
    [ "$(get_attr seed/Catalina.txt)" = 'seed-value' ]
}
case "$action" in
    seed)
        mkdir seed
        printf '%s\n' 't2-apfs-roundtrip-v1' > T2-APFS-FIXTURE-V1
        printf '%s\n' 'apple-to-linux' > seed/Catalina.txt
        chmod 640 seed/Catalina.txt
        chown 501:20 seed/Catalina.txt
        ln seed/Catalina.txt seed/hard
        ln -s Catalina.txt seed/soft
        set_attr seed/Catalina.txt seed-value
        check_seed
        ;;
    verify-seed) check_seed ;;
    mutate)
        check_seed
        mkdir linux-result
        printf '%s\n' 'linux-to-apple' > linux-result/temporary
        mv linux-result/temporary linux-result/Reply.txt
        chmod 604 linux-result/Reply.txt
        chown 502:21 linux-result/Reply.txt
        ln linux-result/Reply.txt linux-result/reply-hard
        ln -s Reply.txt linux-result/reply-soft
        set_attr linux-result/Reply.txt changed-value
        dd if=/dev/zero of=linux-result/extent bs=4096 count=5 2>/dev/null
        printf 'END!' | dd of=linux-result/extent bs=1 seek=8190 conv=notrunc 2>/dev/null
        truncate -s 8194 linux-result/extent
        printf 'removed' > linux-result/deleted
        rm linux-result/deleted
        ;;
    verify-result)
        check_seed
        [ ! -e linux-result/temporary ] && [ ! -e linux-result/deleted ] || exit 1
        [ "$(cat linux-result/REPLY.txt)" = 'linux-to-apple' ]
        [ "$(metadata linux-result/Reply.txt)" = '604 502 21 2' ]
        [ linux-result/reply-hard -ef linux-result/Reply.txt ]
        [ "$(link_target linux-result/reply-soft)" = 'Reply.txt' ]
        [ "$(get_attr linux-result/Reply.txt)" = 'changed-value' ]
        [ "$(wc -c < linux-result/extent | tr -d ' ')" = 8194 ]
        # Includes the zero prefix and a marker straddling a 4 KiB boundary.
        if [ "$platform" = Darwin ]; then
            /usr/bin/perl -e 'local $/; binmode STDIN; exit((<STDIN> eq ("\0" x 8190)."END!") ? 0 : 1)' < linux-result/extent
        else
            hash=$(sha256sum linux-result/extent)
            [ "${hash%% *}" = ea9596dd96f1d2c3f6e51dd0a7a8996c6cd7d94b75fd8f96cfb7c3da90adcaee ]
        fi
        ;;
    *) exit 2 ;;
esac
printf 'PASS %s on %s\n' "$action" "$platform"
