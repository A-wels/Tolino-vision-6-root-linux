#!/usr/bin/env bash
set -euo pipefail

if [[ $# -gt 1 ]]; then
    echo "Usage: bash root_tolino_vision_6.sh [boot.img]" >&2
    exit 1
fi

check_adb() {
    if ! adb_output=$(adb devices); then
        echo "Error: Could not list adb devices." >&2
        return 1
    fi

    adb_count=0
    adb_serial=
    while read -r serial state rest; do
        [[ -z ${serial:-} || $serial == List ]] && continue
        if [[ ${state:-} != device ]]; then
            echo "Error: adb device $serial is ${state:-unavailable}. Disconnect it or resolve its status." >&2
            return 1
        fi
        adb_serial=$serial
        ((adb_count += 1))
    done <<< "$adb_output"

    if (( adb_count > 1 )); then
        echo "Error: Connect only the Tolino before flashing." >&2
        return 1
    fi
}

if [[ $# -eq 0 ]]; then
    check_adb
    if (( adb_count != 1 )); then
        echo "Error: Connect the running Tolino with USB debugging enabled and accept the debugging prompt." >&2
        exit 1
    fi
    guided_serial=$adb_serial

    echo "Find the installed firmware version in the Tolino settings."
    if ! IFS= read -r -p "Firmware version (for example 16.2.2): " version; then
        echo "Error: No firmware version provided." >&2
        exit 1
    fi
    if [[ ! $version =~ ^[0-9]+(\.[0-9]+)+$ ]]; then
        echo "Error: Enter a firmware version such as 16.2.2." >&2
        exit 1
    fi
    script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
    bash "$script_dir/get_boot_img.sh" "$version"

    echo "Install Magisk v22.1 from https://github.com/topjohnwu/Magisk/releases/tag/v22.1."
    echo "APK SHA256: 22ef6017c2ad8222b89d98eb46ebd9566605ee2cd2ac0614014b2f659d250f5f"
    echo "Check the APK checksum before installing it."
    if ! IFS= read -r -p "Path to the v22.1 APK (or press Enter if already installed): " apk; then
        echo "Error: No APK response provided." >&2
        exit 1
    fi
    if [[ -n $apk ]]; then
        if [[ ! -f $apk ]]; then
            echo "Error: APK not found: $apk" >&2
            exit 1
        fi
        adb -s "$guided_serial" install -r "$apk"
    fi

    if ! before=$(adb -s "$guided_serial" shell ls -1 /sdcard/Download); then
        echo "Error: Could not list the Tolino's Download folder." >&2
        exit 1
    fi
    existing_patches=()
    while IFS= read -r name; do
        name=${name%$'\r'}
        [[ $name == magisk_patched-22100_*.img ]] && existing_patches+=("$name")
    done <<< "$before"

    echo "On the Tolino, open Magisk v22.1 and select 'Install' then 'Select and Patch a File'."
    echo "Select Download/boot-$version-stock.img and leave all options off."
    if ! IFS= read -r -p "Press Enter after Magisk finishes patching: " response; then
        echo "Error: Patching was not confirmed." >&2
        exit 1
    fi
    if ! after=$(adb -s "$guided_serial" shell ls -1 /sdcard/Download); then
        echo "Error: Could not list the Tolino's Download folder." >&2
        exit 1
    fi
    patched_name=
    patch_count=0
    while IFS= read -r name; do
        name=${name%$'\r'}
        [[ $name == magisk_patched-22100_*.img && $name != *[!A-Za-z0-9_.-]* ]] || continue
        already_exists=0
        for existing in "${existing_patches[@]}"; do
            if [[ $name == "$existing" ]]; then
                already_exists=1
                break
            fi
        done
        if (( ! already_exists )); then
            patched_name=$name
            ((patch_count += 1))
        fi
    done <<< "$after"
    if (( patch_count != 1 )); then
        echo "Error: Expected one new Magisk v22.1 patched image, found $patch_count. No image was flashed." >&2
        exit 1
    fi
    image="patched-boot-$version.img"
    if [[ -e $image || -L $image ]]; then
        echo "Error: $image already exists. Move it before continuing." >&2
        exit 1
    fi
    if ! adb -s "$guided_serial" pull "/sdcard/Download/$patched_name" "$image"; then
        rm -f -- "$image"
        echo "Error: Could not pull the patched image." >&2
        exit 1
    fi
    echo "Saved the patched image as $image."
else
    image=$1
fi

if [[ ! -f $image ]] || ! IFS= read -r -N 8 magic < "$image" || [[ $magic != 'ANDROID!' ]]; then
    echo "Error: $image is not an Android boot image." >&2
    exit 1
fi

check_adb
if [[ $# -eq 0 ]] && { (( adb_count != 1 )) || [[ $adb_serial != "$guided_serial" ]]; }; then
    echo "Error: The Tolino disconnected or changed. Reconnect it before flashing." >&2
    exit 1
fi

check_fastboot() {
    if ! fastboot_output=$(fastboot devices); then
        echo "Error: Could not list fastboot devices." >&2
        return 1
    fi
    fastboot_count=0
    fastboot_serial=
    while read -r serial state rest; do
        [[ -z ${serial:-} ]] && continue
        if [[ ${state:-} != fastboot ]]; then
            echo "Error: fastboot device $serial is ${state:-unavailable}. Check device permissions." >&2
            return 1
        fi
        fastboot_serial=$serial
        ((fastboot_count += 1))
    done <<< "$fastboot_output"

    if (( fastboot_count > 1 )); then
        echo "Error: Connect only the Tolino before flashing." >&2
        return 1
    fi
}

check_fastboot
if (( adb_count == 1 )); then
    if (( fastboot_count != 0 )); then
        echo "Error: Disconnect the other fastboot device before flashing." >&2
        exit 1
    fi
    echo "Rebooting into fastboot..."
    adb -s "$adb_serial" reboot bootloader
else
    echo "Waiting for a Tolino in fastboot. Connect only the Tolino."
fi

for ((attempt = 0; attempt < 60; attempt += 1)); do
    check_fastboot
    if (( fastboot_count == 1 )); then
        echo "Flashing boot image..."
        fastboot -s "$fastboot_serial" flash boot "$image"
        echo "Hold power for about 20 seconds until the LED flashes, then press power for 2–3 seconds."
        exit 0
    fi
    sleep 1
done

echo "Error: Timed out waiting for a fastboot device." >&2
exit 1
