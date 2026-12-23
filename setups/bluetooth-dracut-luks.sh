#!/bin/bash

# Bluetooth dracut setup wizard for Fedora

SOURCE="/var/lib/bluetooth"
DEST="/etc/bluetooth-dracut"
CONFIG="/etc/dracut.conf.d/ble.conf"

# Must run as root
if [[ $EUID -ne 0 ]]; then
    echo "Please run as root:"
    echo "sudo bash $0"
    exit 1
fi

if [[ ! -d "$SOURCE" ]]; then
    echo "Bluetooth data directory not found: $SOURCE"
    exit 1
fi

# Discover paired devices
device_dirs=()
adapter_dirs=()
device_names=()
device_icons=()
keep=()

for adapter in "$SOURCE"/*; do
    [[ -d "$adapter" ]] || continue

    for device in "$adapter"/*; do
        [[ -f "$device/info" ]] || continue

        name=""
        icon="unknown"

        while IFS= read -r line || [[ -n "$line" ]]; do
            case "$line" in
                Name=*) name="${line#Name=}" ;;
                Icon=*) icon="${line#Icon=}" ;;
            esac
        done < "$device/info"

        [[ -z "$name" ]] && name="Unknown device"

        device_dirs+=("$device")
        adapter_dirs+=("$adapter")
        device_names+=("$name")
        device_icons+=("$icon")
        keep+=("no")
    done
done

count=${#device_dirs[@]}

if [[ $count -eq 0 ]]; then
    echo "No paired Bluetooth devices found."
    exit 1
fi

# Display discovered devices
echo
echo "Paired Bluetooth devices:"
echo "-------------------------"

for ((i=0; i<count; i++)); do
    address="${device_dirs[i]##*/}"

    case "${device_icons[i]}" in
        input-keyboard) type="Keyboard" ;;
        input-mouse)    type="Mouse" ;;
        *)              type="Other" ;;
    esac

    printf "%2d. %-25s %-18s %s\n" \
        "$((i+1))" "${device_names[i]}" "$address" "$type"
done

# Select devices to keep
echo
echo "Enter the numbers of devices to KEEP."
echo "Usually this means your keyboard and optionally your mouse."
echo "Separate numbers with spaces."
echo

read -r -p "Devices to keep: " selection

if [[ -z "$selection" ]]; then
    echo "No devices selected. Aborting."
    exit 1
fi

read -r -a numbers <<< "$selection"

for number in "${numbers[@]}"; do
    if [[ ! "$number" =~ ^[0-9]+$ ]] ||
       (( number < 1 || number > count )); then
        echo "Invalid selection: $number"
        exit 1
    fi

    keep[$((number-1))]="yes"
done

# Show selected devices
echo
echo "Devices selected:"

selected=0

for ((i=0; i<count; i++)); do
    if [[ "${keep[i]}" == "yes" ]]; then
        echo "  ${device_names[i]} (${device_dirs[i]##*/})"
        selected=$((selected+1))
    fi
done

# Ask whether to copy cache
echo
read -r -p "Copy Bluetooth cache? [y/N] " answer

copy_cache="no"

if [[ "$answer" =~ ^[Yy]$ ]]; then
    copy_cache="yes"
fi

echo
if [[ "$copy_cache" == "yes" ]]; then
    echo "Bluetooth cache will be copied for selected devices only."
else
    echo "Bluetooth cache will NOT be copied."
fi

echo
read -r -p "Continue? [y/N] " answer

if [[ ! "$answer" =~ ^[Yy]$ ]]; then
    echo "Aborted."
    exit 1
fi

# Verify pairing information
echo
echo "Checking pairing information..."

for ((i=0; i<count; i++)); do
    [[ "${keep[i]}" == "yes" ]] || continue

    info="${device_dirs[i]}/info"

    if [[ ! -r "$info" ]]; then
        echo "ERROR: Cannot read pairing information for:"
        echo "${device_names[i]} (${device_dirs[i]##*/})"
        exit 1
    fi

    section=""
    has_key="no"

    while IFS= read -r line || [[ -n "$line" ]]; do
        case "$line" in
            \[*\])
                section="${line#\[}"
                section="${section%\]}"
                ;;
            Key=*)
                value="${line#Key=}"

                case "$section" in
                    LinkKey|LongTermKey|PeripheralLongTermKey|\
                    SlaveLongTermKey|IdentityResolvingKey|\
                    RemoteIdentityResolvingKey|Signing)
                        if [[ -n "$value" ]]; then
                            has_key="yes"
                        fi
                        ;;
                esac
                ;;
        esac
    done < "$info"

    if [[ "$has_key" != "yes" ]]; then
        echo "ERROR: No recognized pairing key found for:"
        echo "${device_names[i]} (${device_dirs[i]##*/})"
        echo "Please pair the device again and retry."
        exit 1
    fi

    echo "OK: ${device_names[i]} (${device_dirs[i]##*/})"
done

echo "All selected devices have pairing keys."

# Prepare destination
if [[ -e "$DEST" ]]; then
    echo
    read -r -p "$DEST already exists. Replace it? [y/N] " answer

    if [[ ! "$answer" =~ ^[Yy]$ ]]; then
        echo "Aborted."
        exit 1
    fi

    rm -rf -- "$DEST"
fi

mkdir -p "$DEST"

# Copy selected devices and optional cache
for ((i=0; i<count; i++)); do
    [[ "${keep[i]}" == "yes" ]] || continue

    adapter="${adapter_dirs[i]}"
    adapter_name="${adapter##*/}"
    destination="$DEST/$adapter_name"

    # Create adapter directory and copy adapter-level files
    if [[ ! -d "$destination" ]]; then
        mkdir -p "$destination"

        for item in "$adapter"/*; do
            if [[ -f "$item" ]]; then
                cp -a "$item" "$destination/"
            fi
        done
    fi

    # Copy selected device pairing data
    cp -a "${device_dirs[i]}" "$destination/"

    # Copy selected device cache only when requested
    if [[ "$copy_cache" == "yes" ]]; then
        address="${device_dirs[i]##*/}"
        cache="$adapter/cache/$address"

        if [[ -e "$cache" ]]; then
            mkdir -p "$destination/cache"
            cp -a "$cache" "$destination/cache/"
        fi
    fi
done

echo
echo "Selected device data copied to $DEST."

# Create dracut configuration
mkdir -p /etc/dracut.conf.d

echo 'add_dracutmodules+=" bluetooth "' > "$CONFIG"
chmod 644 "$CONFIG"

echo "Dracut configuration created: $CONFIG"

# Regenerate initramfs
echo

if command -v rpm-ostree >/dev/null 2>&1; then
    echo "rpm-ostree detected."

    read -r -p "Use rpm-ostree initramfs commands? [y/N] " answer

    if [[ "$answer" =~ ^[Yy]$ ]]; then
        echo
        echo "Running rpm-ostree initramfs..."

        rpm-ostree initramfs --enable \
            --arg=--add \
            --arg=bluetooth \
            --arg=--include \
            --arg=/etc/bluetooth-dracut \
            --arg=/var/lib/bluetooth
    else
        echo
        echo "Running standard dracut..."

        dracut --regenerate-all --force
    fi
else
    echo "rpm-ostree not found. Using standard dracut."

    dracut --regenerate-all --force
fi

if [[ $? -ne 0 ]]; then
    echo
    echo "ERROR: Initramfs regeneration failed."
    exit 1
fi

# Display Bluetooth-related initramfs contents
echo
echo "Initramfs Bluetooth verification"
echo "================================"
echo

lsinitrd | grep -E 'bluetooth|dracut' || true

echo
echo "done"
