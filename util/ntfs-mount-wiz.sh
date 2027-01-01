
#!/usr/bin/env bash

# Uses ntfs-3g for read/write mounting.

set -u

CURRENT_USER="${SUDO_USER:-$USER}"
USER_UID=$(id -u "$CURRENT_USER")
USER_GID=$(id -g "$CURRENT_USER")

MOUNT_BASE="/mnt"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

if [[ $EUID -eq 0 ]]; then
    echo -e "${RED}Do not run this script as root.${NC}"
    echo "Run it as your normal user:"
    echo "  ./ntfs-wizard.sh"
    exit 1
fi

if ! command -v sudo >/dev/null 2>&1; then
    echo -e "${RED}sudo is not installed.${NC}"
    exit 1
fi

for cmd in lsblk findmnt ntfs-3g ntfsfix mountpoint umount; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        echo -e "${RED}Missing dependency: $cmd${NC}"
        exit 1
    fi
done

echo
echo -e "${CYAN}NTFS Mount Wizard${NC}"
echo "User : $CURRENT_USER"
echo "UID  : $USER_UID"
echo "GID  : $USER_GID"
echo

if ! sudo -v; then
    echo -e "${RED}Sudo authentication failed.${NC}"
    exit 1
fi

get_ntfs_drives() {
    lsblk -rpno NAME,FSTYPE,LABEL,SIZE,UUID |
        awk '$2 == "ntfs"'
}

get_mounted_drives() {
    findmnt -rn -t fuseblk,ntfs,ntfs3 \
        -o SOURCE,TARGET,FSTYPE 2>/dev/null || true
}

is_mounted() {
    local device="$1"
    findmnt -rn -S "$device" >/dev/null 2>&1
}

list_drives() {
    echo
    echo -e "${CYAN}========== AVAILABLE NTFS DRIVES ==========${NC}"
    printf "%-5s %-18s %-22s %-12s %-25s\n" \
        "No." "DEVICE" "LABEL" "SIZE" "MOUNT POINT"

    echo "--------------------------------------------------------------------------------"

    local count=0
    local device fstype label size uuid mountpoint

    while read -r device fstype label size uuid; do
        [[ -z "$device" ]] && continue
        ((count+=1))
        mountpoint=$(findmnt -rn -S "$device" -o TARGET 2>/dev/null || true)

        [[ -z "$label" || "$label" == "-" ]] && label="NO_LABEL"
        [[ -z "$mountpoint" ]] && mountpoint="Not mounted"

        printf "%-5s %-18s %-22s %-12s %-25s\n" \
            "$count" "$device" "$label" "$size" "$mountpoint"

    done < <(get_ntfs_drives)

    echo "--------------------------------------------------------------------------------"

    if (( count == 0 )); then
        echo -e "${YELLOW}No NTFS partitions detected.${NC}"
    fi
}

mount_wizard() {
    echo
    echo -e "${BLUE}========== MOUNT NTFS DRIVE ==========${NC}"

    local devices=()
    local labels=()
    local sizes=()

    while read -r device fstype label size uuid; do
        [[ -z "$device" ]] && continue

        devices+=("$device")
        labels+=("$label")
        sizes+=("$size")
    done < <(get_ntfs_drives)

    if (( ${#devices[@]} == 0 )); then
        echo -e "${YELLOW}No NTFS drives available.${NC}"
        return
    fi

    echo
    printf "%-5s %-18s %-25s %-12s\n" \
        "No." "DEVICE" "LABEL" "SIZE"

    echo "---------------------------------------------------------------"

    local i

    for i in "${!devices[@]}"; do
        printf "%-5s %-18s %-25s %-12s\n" \
            "$((i+1))" \
            "${devices[$i]}" \
            "${labels[$i]:-NO_LABEL}" \
            "${sizes[$i]}"
    done

    echo "---------------------------------------------------------------"

    read -rp "Select drive number to mount (0 = cancel): " choice

    [[ "$choice" == "0" ]] && return

    if ! [[ "$choice" =~ ^[0-9]+$ ]] ||
       (( choice < 1 || choice > ${#devices[@]} )); then

        echo -e "${RED}Invalid selection.${NC}"
        return
    fi

    local index=$((choice-1))
    local device="${devices[$index]}"
    local label="${labels[$index]}"

    if [[ -z "$label" || "$label" == "-" ]]; then
        echo -e "${RED}This partition has no label.${NC}"
        echo "Please assign a label before mounting."
        return
    fi

    # Validate label for safe mount path.
    if [[ ! "$label" =~ ^[a-zA-Z0-9._-]+$ ]]; then
        echo -e "${RED}Unsafe drive label: $label${NC}"
        echo "Use only letters, numbers, dots, underscores, or hyphens."
        return
    fi

    local mountpoint="${MOUNT_BASE}/${label}"

    if is_mounted "$device"; then
        echo -e "${YELLOW}This drive is already mounted.${NC}"
        findmnt -rn -S "$device"
        return
    fi

    # Refuse to mount over an existing mount.
    if mountpoint -q "$mountpoint"; then
        echo -e "${RED}Mount directory is already occupied: $mountpoint${NC}"
        return
    fi

    if ! sudo mkdir -p "$mountpoint"; then
        echo -e "${RED}Could not create mount directory.${NC}"
        return
    fi

    sudo chown "$USER_UID:$USER_GID" "$mountpoint"

    echo
    echo -e "${CYAN}Mount details:${NC}"
    echo "--------------------------------------"
    echo "Device      : $device"
    echo "Label       : $label"
    echo "Mount point : $mountpoint"
    echo "Driver      : ntfs-3g"
    echo "Mode        : Read / Write"
    echo "UID         : $USER_UID"
    echo "GID         : $USER_GID"
    echo "--------------------------------------"
    echo

    read -rp "Proceed with mounting? (y/n): " confirm

    [[ ! "$confirm" =~ ^[Yy]$ ]] && {
        sudo rmdir "$mountpoint" 2>/dev/null || true
        return
    }

    if sudo ntfs-3g \
        -o "rw,uid=$USER_UID,gid=$USER_GID,umask=0022" \
        "$device" "$mountpoint"; then
        echo
        echo -e "${GREEN}Successfully mounted!${NC}"
        echo "Drive: $device"
        echo "Path : $mountpoint"
    else
        echo
        echo -e "${RED}Mount failed!${NC}"
        echo "Check whether Windows Fast Startup or hibernation"
        echo "has left the NTFS volume in an unsafe state."
        sudo rmdir "$mountpoint" 2>/dev/null || true
    fi
}

unmount_wizard() {
    echo
    echo -e "${BLUE}========== UNMOUNT NTFS DRIVE ==========${NC}"

    local devices=()
    local targets=()

    while read -r device target fstype; do
        [[ -z "$device" ]] && continue
        devices+=("$device")
        targets+=("$target")
    done < <(get_mounted_drives)

    if (( ${#devices[@]} == 0 )); then

        echo -e "${YELLOW}No mounted NTFS drives found.${NC}"
        return
    fi

    echo
    printf "%-5s %-20s %-30s\n" \
        "No." "DEVICE" "MOUNT POINT"

    echo "---------------------------------------------------------------"

    local i

    for i in "${!devices[@]}"; do
        printf "%-5s %-20s %-30s\n" \
            "$((i+1))" \
            "${devices[$i]}" \
            "${targets[$i]}"
    done

    echo "---------------------------------------------------------------"

    read -rp "Select drive number to unmount (0 = cancel): " choice

    [[ "$choice" == "0" ]] && return

    if ! [[ "$choice" =~ ^[0-9]+$ ]] ||
       (( choice < 1 || choice > ${#devices[@]} )); then

        echo -e "${RED}Invalid selection.${NC}"
        return
    fi

    local index=$((choice-1))
    local device="${devices[$index]}"
    local target="${targets[$index]}"

    echo
    echo "Device      : $device"
    echo "Mount point : $target"
    echo

    read -rp "Are you sure you want to unmount? (y/n): " confirm

    [[ ! "$confirm" =~ ^[Yy]$ ]] && return

    if sudo umount "$target"; then
        echo
        echo -e "${GREEN}Successfully unmounted.${NC}"

        # Remove empty mount directory.
        sudo rmdir "$target" 2>/dev/null || true
    else
        echo -e "${RED}Unmount failed.${NC}"
        echo "The drive may be busy."
        echo "Close files and terminals using this mount point."
    fi
}

ntfsfix_wizard() {
    echo
    echo -e "${BLUE}========== NTFS FILESYSTEM REPAIR ==========${NC}"

    local devices=()
    local labels=()
    local sizes=()

    while read -r device fstype label size uuid; do
        [[ -z "$device" ]] && continue
        devices+=("$device")
        labels+=("$label")
        sizes+=("$size")
    done < <(get_ntfs_drives)

    if (( ${#devices[@]} == 0 )); then
        echo -e "${YELLOW}No NTFS partitions detected.${NC}"
        return
    fi

    echo
    printf "%-5s %-18s %-25s %-12s\n" \
        "No." "DEVICE" "LABEL" "SIZE"
    echo "---------------------------------------------------------------"

    local i

    for i in "${!devices[@]}"; do
        printf "%-5s %-18s %-25s %-12s\n" \
            "$((i+1))" \
            "${devices[$i]}" \
            "${labels[$i]:-NO_LABEL}" \
            "${sizes[$i]}"
    done

    echo "---------------------------------------------------------------"

    read -rp "Select NTFS partition to repair (0 = cancel): " choice

    [[ "$choice" == "0" ]] && return

    if ! [[ "$choice" =~ ^[0-9]+$ ]] ||
       (( choice < 1 || choice > ${#devices[@]} )); then

        echo -e "${RED}Invalid selection.${NC}"
        return
    fi

    local index=$((choice-1))
    local device="${devices[$index]}"
    local label="${labels[$index]}"

    # Verify that the partition still exists and is NTFS.
    local current_fstype

    current_fstype=$(lsblk -dnro FSTYPE "$device" 2>/dev/null || true)

    if [[ "$current_fstype" != "ntfs" ]]; then
        echo -e "${RED}Selected device is no longer detected as NTFS.${NC}"
        return
    fi

    # Never run ntfsfix on a mounted partition.
    if is_mounted "$device"; then
        echo
        echo -e "${RED}ERROR: Partition is currently mounted!${NC}"
        echo
        echo "Device: $device"
        echo
        echo "Please unmount this partition first."
        echo "Use option 2 from the main menu."
        return
    fi

    echo
    echo -e "${YELLOW}WARNING: NTFS FILESYSTEM REPAIR${NC}"
    echo "------------------------------------------------"
    echo "Device : $device"
    echo "Label  : ${label:-NO_LABEL}"
    echo
    echo "ntfsfix will attempt limited NTFS repairs."
    echo "It may modify filesystem metadata."
    echo
    echo "IMPORTANT:"
    echo "- Ensure the drive is not mounted."
    echo "- Back up important data if possible."
    echo "- This is not a replacement for Windows chkdsk."
    echo "- Do not disconnect the drive during repair."
    echo "------------------------------------------------"
    echo

    read -rp "Are you sure you want to run NTFSFix? (y/n): " confirm

    [[ ! "$confirm" =~ ^[Yy]$ ]] && {
        echo "Operation cancelled."
        return
    }

    if is_mounted "$device"; then
        echo -e "${RED}Partition became mounted. Aborting.${NC}"
        return
    fi

    echo
    echo -e "${CYAN}Running NTFSFix...${NC}"
    echo "Device: $device"
    echo

    if sudo ntfsfix "$device"; then
        echo
        echo -e "${GREEN}NTFSFix completed successfully!${NC}"
        echo
        echo "Device: $device"
        echo
        echo "For additional filesystem verification,"
        echo "consider running chkdsk from Windows."
    else
        echo
        echo -e "${RED}NTFSFix failed!${NC}"
        echo
        echo "Possible reasons:"
        echo "- Filesystem is seriously damaged."
        echo "- Hardware or I/O errors."
        echo "- Partition is in an unsafe state."
        echo "- NTFSFix cannot handle the detected problem."
        echo
        echo "Check the error messages above."
    fi
}

main_menu() {
    while true; do
        clear

        echo -e "${CYAN}"
        echo "=========================================="
        echo "             NTFS MOUNT WIZARD"
        echo "=========================================="
        echo -e "${NC}"

        echo "Running as : $CURRENT_USER"
        echo "UID        : $USER_UID"
        echo "GID        : $USER_GID"

        list_drives

        echo
        echo "1. Mount NTFS drive (Read / Write)"
        echo "2. Unmount NTFS drive"
        echo "3. Run NTFSFix (Repair NTFS filesystem)"
        echo "4. Refresh drive list"
        echo "5. Exit"
        echo

        read -rp "Choose an option: " option

        case "$option" in
            1)
                mount_wizard
                ;;
            2)
                unmount_wizard
                ;;
            3)
                ntfsfix_wizard
                ;;
            4)
                continue
                ;;
            5)
                echo -e "${GREEN}Goodbye!${NC}"
                exit 0
                ;;
            *)
                echo -e "${RED}Invalid option.${NC}"
                ;;
        esac

        echo
        read -rp "Press Enter to return to the main menu..."
    done
}

# ---------- Start ----------
main_menu
