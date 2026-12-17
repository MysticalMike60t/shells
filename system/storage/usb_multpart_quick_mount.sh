#!/usr/bin/env bash
set -uo pipefail

c_ok='' c_warn='' c_err='' c_info='' c_ask='' c_dev='' c_dir='' c_text='' c_key='' c_mute=''
h_type='' h_size='' h_name='' reset=''
if [[ -t 1 ]]; then
    c_ok=$'\e[1;38;5;83m'
    c_warn=$'\e[1;38;5;214m'
    c_err=$'\e[1;38;5;203m'
    c_info=$'\e[1;38;5;75m'
    c_ask=$'\e[1;38;5;213m'
    c_dev=$'\e[1;38;5;87m'
    c_dir=$'\e[38;5;117m'
    c_text=$'\e[38;5;252m'
    c_key=$'\e[38;5;246m'
    c_mute=$'\e[38;5;242m'
    h_type=$'\e[1;38;5;231;48;5;61m'
    h_size=$'\e[1;38;5;16;48;5;220m'
    h_name=$'\e[1;38;5;16;48;5;120m'
    reset=$'\e[0m'
fi

dev()  { echo "${c_mute}{${c_dev}$1${c_mute}}${reset}"; }
dir()  { echo "${c_mute}{${c_dir}$1${c_mute}}${reset}"; }
tag()  { echo "${c_mute}[${c_key}$1: ${2}$3${c_mute}]${reset}"; }
chip() { echo "${c_mute}[${c_key}$1: ${2} $3 ${reset}${c_mute}]${reset}"; }

line() { printf '%s[%s] %-11s%s %s\n' "$1" "$2" "[$3]" "$reset" "$4"; }
info() { line "$c_info" '*' INFO "${c_text}$1${reset}"; }
ok()   { line "$c_ok" '+' "$1" "$2"; done=$((done + 1)); }
note() { line "$c_mute" '-' SKIPPED "$1 ${c_mute}- $2${reset}"; skipped=$((skipped + 1)); }
warn() { line "$c_warn" '!' SKIPPED "$1 ${c_warn}! $2${reset}"; skipped=$((skipped + 1)); }
err()  { line "$c_err" 'x' FAILED "$1 ${c_err}!! $2${reset}" >&2; failed=$((failed + 1)); }

usage() {
    echo "${c_info}Usage:${reset} ${0##*/} ${c_mute}[${c_text}-u${c_mute}]${reset} ${c_dev}<disk>${reset} ${c_dir}<target>${reset}"
    echo "  ${c_text}-u${reset}        ${c_key}Unmount instead of mount${reset}"
    echo "  ${c_dev}<disk>${reset}    ${c_key}Whole disk, e.g. /dev/sdg${reset}"
    echo "  ${c_dir}<target>${reset}  ${c_key}Folder that holds usb1, usb2, ... e.g. /mnt/tmp_devices${reset}"
}

prop() { lsblk -dno "$1" "$2" 2>/dev/null | sed 's/^ *//; s/ *$//'; }

create_all=0
make_dir() {
    [[ -d $1 ]] && return 0
    local answer=''
    if (( ! create_all )); then
        printf '%s[?] %-11s%s %s %sdoes not exist. Create it?%s %s[Y]es [N]o [A]ll:%s ' \
            "$c_ask" "[CONFIRM]" "$reset" "$(dir "$1")" "$c_text" "$reset" "$c_ask" "$reset"
        read -r answer || echo
        case ${answer,,} in
            y|yes) ;;
            a|all) create_all=1 ;;
            *) return 1 ;;
        esac
    fi
    mkdir -p -- "$1" && line "$c_info" '*' CREATED "$(dir "$1")"
}

done=0 skipped=0 failed=0 unmount=0
while getopts ':uh' flag; do
    case $flag in
        u) unmount=1 ;;
        h) usage; exit 0 ;;
        *) usage >&2; exit 2 ;;
    esac
done
args=("${@:OPTIND}")
(( ${#args[@]} == 2 )) && [[ -n ${args[0]} && -n ${args[1]} ]] || { usage >&2; exit 2; }

disk=$(realpath -m -- "${args[0]}")
base=$(realpath -m -- "${args[1]}")

[[ -b $disk ]] || { err "$(dev "$disk")" "Not a block device"; exit 1; }
[[ $(prop TYPE "$disk") != part ]] || { err "$(dev "$disk")" "This is a partition. Pass the whole disk"; exit 1; }
[[ ! -e $base || -d $base ]] || { err "$(dir "$base")" "Not a folder"; exit 1; }

(( EUID == 0 )) || exec sudo bash "$0" "$@"

mapfile -t parts < <(lsblk -lnpo NAME,TYPE "$disk" | awk '$2 == "part" { print $1 }' | sort -V)
(( ${#parts[@]} )) || { err "$(dev "$disk")" "No partitions found"; exit 1; }

action=Mounting verb=Mounted
(( unmount )) && action=Unmounting verb=Unmounted

model=$(prop MODEL "$disk")
info "Disk   $(dev "$disk") $(chip Size "$h_size" "$(prop SIZE "$disk")") $(tag Model "$c_text" "${model:-Unknown}")"
info "Target $(dir "$base")"
noun=partitions
(( ${#parts[@]} == 1 )) && noun=partition
info "$action ${#parts[@]} $noun..."
echo

if (( ! unmount )) && ! make_dir "$base"; then
    err "$(dir "$base")" "Target folder was not created. Nothing was mounted"
    exit 1
fi

for part in "${parts[@]}"; do
    path=$base/usb${part##*[!0-9]}
    source=$(findmnt -vno SOURCE -M "$path" 2>/dev/null | tail -n 1)

    if (( unmount )); then
        if [[ $source != "$part" ]]; then
            note "$(dev "$part")" "Not mounted at $path"
        elif umount "$path"; then
            ok UNMOUNTED "$(dev "$part") ${c_mute}<-${reset} $(dir "$path")"
        else
            err "$(dev "$part")" "Could not unmount $path"
        fi
        continue
    fi

    size=$(chip Size "$h_size" "$(prop SIZE "$part")")
    fstype=$(blkid -p -o value -s TYPE "$part")
    label=$(blkid -p -o value -s LABEL "$part")
    label=${label//[[:cntrl:]]/}
    if [[ -n $fstype ]]; then
        type=$(chip Type "$h_type" "$fstype")
    else
        type=$(tag Type "$c_mute" None)
    fi
    if [[ -n $label ]]; then
        name=$(chip Name "$h_name" "$label")
    else
        name=$(tag Name "$c_mute" None)
    fi
    details="    ${c_mute}|${reset} $type $size $name"

    if [[ $source == "$part" ]]; then
        note "$(dev "$part")" "Already mounted at $path"
        echo "$details"
        continue
    elif [[ -n $source ]]; then
        warn "$(dev "$part")" "Folder $path is in use by $source"
        echo "$details"
        continue
    fi

    opts=nosuid,nodev
    case $fstype in
        "")
            note "$(dev "$part")" "No filesystem detected"
            echo "$details"
            continue ;;
        swap|crypto_LUKS|LVM2_member|linux_raid_member)
            warn "$(dev "$part")" "Not directly mountable"
            echo "$details"
            continue ;;
        vfat|exfat|ntfs)
            opts+=,uid=${SUDO_UID:-0},gid=${SUDO_GID:-0} ;;
    esac

    if ! make_dir "$path"; then
        warn "$(dev "$part")" "Folder $path was not created"
        echo "$details"
        continue
    fi

    if mount -o "$opts" "$part" "$path"; then
        read -r free used < <(df -h --output=avail,pcent "$path" | tail -n 1)
        pct=${used%\%}
        c_free=$c_ok
        if [[ $pct =~ ^[0-9]+$ ]]; then
            (( pct >= 75 )) && c_free=$c_warn
            (( pct >= 90 )) && c_free=$c_err
        fi
        ok MOUNTED "$(dev "$part") ${c_mute}->${reset} $(dir "$path")"
        echo "$details $(tag Free "$c_free" "$free")"
        echo "    ${c_mute}| [Options: $opts]${reset}"
    else
        err "$(dev "$part")" "Could not mount at $path"
        echo "$details"
    fi
done

(( done ))    || c_ok=$c_mute
(( skipped )) || c_warn=$c_mute
(( failed ))  || c_err=$c_mute
echo
info "Done! ${c_ok}[$verb: $done]${reset} ${c_warn}[Skipped: $skipped]${reset} ${c_err}[Failed: $failed]${reset}"
(( failed == 0 ))
