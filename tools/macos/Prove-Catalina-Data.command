#!/bin/bash
# Catalina Recovery has diskutil and PlistBuddy, including on images without Python.
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
umask 077
case $0 in */*) workspace=$(cd -- "${0%/*}" && pwd -P);; *) workspace=$(pwd -P);; esac
diskutil=/usr/sbin/diskutil
buddy=/usr/libexec/PlistBuddy
die() { echo "$*" >&2; exit 1; }
# shellcheck source=apfs-store.sh
source "$workspace/apfs-store.sh"
[[ -x $diskutil && -x $buddy ]] || die 'Open in macOS or run with /bin/bash in Recovery Terminal.'
load_layout
work=$(mktemp -d /tmp/t2-catalina-data.XXXXXXXX)
owned=''
cleanup() {
    local status=$?
    trap - EXIT
    if [[ -n $owned ]]; then
        "$diskutil" info -plist "$work/mount" > "$work/path.plist" &&
            [[ $(key "$work/path.plist" DeviceIdentifier) == "$owned" ]] &&
            "$diskutil" unmount "$owned" || status=1
    fi
    rm -f -- "$work/list.plist" "$work/physical.plist" "$work/volume.plist" "$work/path.plist"
    rmdir "$work/mount" "$work" || status=1
    exit "$status"
}
mkdir "$work/mount"
trap cleanup EXIT
receipt_dir="$workspace/../../evidence/local/filevault"
mkdir -p "$receipt_dir"
receipt=$(mktemp "$receipt_dir/catalina-data.XXXXXXXX")
record() { printf '%s\n' "$*" >> "$receipt"; printf '%s\n' "$*"; }
echo "Saving the result in $receipt"
selected_guid=''
device=''
locked=false
for store in catalina tahoe-target; do
    case $store in
        catalina) guid=$catalina_guid ;;
        tahoe-target) guid=$tahoe_guid ;;
    esac
    [[ -n $guid ]] || continue
    if ! state=$(device_for "$guid" Data with-lock with-physical); then
        record "candidate=$store physical_gpt_uuid=$guid state=undetermined"
        continue
    fi
    read -r candidate candidate_locked physical <<< "$state"
    record "candidate=$store physical=$physical data=$candidate locked=$candidate_locked"
    if [[ $candidate == "$device" ]]; then
        record 'result=ambiguous-data-device'
        die 'Both physical stores resolved to the same Data device.'
    fi
    # Keep the first candidate on a tie, but prefer a fresh unlock over a readback.
    if [[ -z $selected_guid || ( $locked == false && $candidate_locked == true ) ]]; then
        selected_guid=$guid
        selected_store=$store
        selected_physical=$physical
        device=$candidate
        locked=$candidate_locked
    fi
done
if [[ -z $selected_guid ]]; then
    record 'result=no-identifiable-data-volume'
    die 'Could not identify a configured internal Data volume with a known lock state.'
fi
record "selected=$selected_store physical=$selected_physical"
record "physical_gpt_uuid=$selected_guid"
record "device=$device locked_before=$locked"
data_state() { device_for "$selected_guid" Data with-lock with-physical; }
[[ $(data_state) == "$device $locked $selected_physical" ]] || {
    record 'result=selection-changed'
    die 'The selected Data volume or its lock state changed. Run the check again.'
}
if [[ $locked == true ]]; then
    [[ -t 0 ]] || die 'Run in an interactive terminal for the FileVault password prompt.'
    echo 'Enter the FileVault password if macOS requests it.'
    "$diskutil" apfs unlockVolume "$device" -nomount || { record 'result=unlock-failed'; exit 1; }
fi
[[ $(data_state) == "$device false $selected_physical" ]] || {
    record 'result=unlock-state-unconfirmed'
    die 'Could not confirm that the selected physical store and Data device are unlocked.'
}
"$diskutil" info -plist "$device" > "$work/volume.plist"
mount_path=$(key "$work/volume.plist" MountPoint || :)
if [[ -z $mount_path ]]; then
    mount_path="$work/mount"
    "$diskutil" mount readOnly -mountPoint "$mount_path" "$device"
    owned=$device
fi
# Hold the directory while checking its device and reading the catalog.
(
    cd -- "$mount_path" || exit 1
    "$diskutil" info -plist "$(pwd -P)" > "$work/path.plist" || exit 1
    [[ $(key "$work/path.plist" DeviceIdentifier) == "$device" ]] || exit 1
    [[ $(/usr/bin/stat -f %d .) == "$(/usr/bin/stat -f %r "/dev/$device")" ]] || exit 1
    [[ $(data_state) == "$device false $selected_physical" ]] || exit 1
    /bin/ls -Af . > /dev/null
) || { record 'result=catalog-unconfirmed'; exit 1; }
if [[ $locked == true ]]; then
    record 'result=unlocked-and-catalog-readable'
else
    record 'result=already-unlocked-and-catalog-readable'
fi
