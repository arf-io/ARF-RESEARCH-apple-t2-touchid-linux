# Common Catalina diskutil/PlistBuddy lookup. Callers supply workspace, work, diskutil, buddy and die.
key() { "$buddy" -c "Print :$2" "$1" 2>/dev/null; }
load_layout() {
    local label value extra config="$workspace/stores.tsv"
    local uuid_re='^[[:xdigit:]]{8}-[[:xdigit:]]{4}-[[:xdigit:]]{4}-[[:xdigit:]]{4}-[[:xdigit:]]{12}$'
    catalina_guid=''; tahoe_guid=''
    [[ -f $config ]] || die 'Configure stores.tsv with the physical GPT partition UUIDs first.'
    while read -r label value extra; do
        [[ -z $label || $label == \#* ]] && continue
        [[ -z $extra && $value =~ $uuid_re ]] || die "Invalid UUID in $config."
        case "$label" in
            group) : ;; # Optional field in older layouts.
            catalina) [[ -z $catalina_guid ]] || die 'Duplicate Catalina store.'; catalina_guid=$(echo "$value" | tr '[:upper:]' '[:lower:]');;
            tahoe-target) [[ -z $tahoe_guid ]] || die 'Duplicate second store.'; tahoe_guid=$(echo "$value" | tr '[:upper:]' '[:lower:]');;
            *) die 'Unknown layout entry.';;
        esac
    done < "$config"
    [[ -z $catalina_guid || $catalina_guid != "$tahoe_guid" ]] || die 'The physical stores must be distinct.'
    [[ -n ${catalina_guid}${tahoe_guid} ]] || die 'Expected a configured physical Data store.'
}
device_for() {
    local wanted=$1 i=0 j k ident guid role match='' list="$work/list.plist" inf="$work/physical.plist"
    local wanted_role=$2 locked= physical=
    "$diskutil" apfs list -plist > "$list" || return 1
    while key "$list" "Containers:$i" >/dev/null; do
        if ! key "$list" "Containers:$i:PhysicalStores:1" >/dev/null; then
            ident=$(key "$list" "Containers:$i:PhysicalStores:0:DeviceIdentifier") || return 1
            [[ $ident =~ ^disk[0-9]+s[0-9]+$ ]] || { i=$((i+1)); continue; }
            "$diskutil" info -plist "$ident" > "$inf" || return 1
            guid=$(key "$inf" DiskUUID || key "$list" "Containers:$i:PhysicalStores:0:DiskUUID") || { i=$((i+1)); continue; }
            if [[ $(echo "$guid" | tr '[:upper:]' '[:lower:]') == "$wanted" ]]; then
                [[ $(key "$inf" Internal) == true ]] || return 1
                j=0
                while key "$list" "Containers:$i:Volumes:$j" >/dev/null; do
                    k=0
                    while role=$(key "$list" "Containers:$i:Volumes:$j:Roles:$k"); do
                        if [[ $role == "$wanted_role" ]]; then
                            [[ -z $match ]] || return 1
                            match=$(key "$list" "Containers:$i:Volumes:$j:DeviceIdentifier") || return 1
                            physical=$ident
                            if [[ ${3:-} == with-lock ]]; then
                                if ! locked=$(key "$list" "Containers:$i:Volumes:$j:Locked"); then
                                    "$diskutil" info -plist "$match" > "$work/volume.plist" || return 1
                                    [[ $(key "$work/volume.plist" DeviceIdentifier) == "$match" ]] || return 1
                                    locked=$(key "$work/volume.plist" Locked || key "$work/volume.plist" APFSVolumeLocked || :)
                                    if [[ -z $locked && $(key "$work/volume.plist" MountPoint || :) == /* ]]; then
                                        locked=false
                                    fi
                                fi
                                [[ $locked == true || $locked == false ]] || return 1
                            fi
                        fi
                        k=$((k+1))
                    done
                    j=$((j+1))
                done
            fi
        fi
        i=$((i+1))
    done
    [[ $match =~ ^disk[0-9]+s[0-9]+$ ]] || return 1
    if [[ ${4:-} == with-physical ]]; then
        printf '%s %s %s\n' "$match" "$locked" "$physical"
    elif [[ -n $locked ]]; then
        printf '%s %s\n' "$match" "$locked"
    else
        echo "$match"
    fi
}
