#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 1 || $# -gt 2 || ! $1 =~ ^[0-9]+(\.[0-9]+)+$ || ( $# -eq 2 && $2 != --force ) ]]; then
    echo "Usage: bash get_boot_img.sh <firmware version> [--force]" >&2
    exit 1
fi

version=$1
stock_image="boot-$version-stock.img"
temp_dir=$(mktemp -d)
trap 'rm -f -- "$temp_dir/update.zip" "$temp_dir/boot.img" "$temp_dir/metadata"; rmdir -- "$temp_dir"' EXIT

echo "Downloading firmware $version..."
curl -fL "https://download.pageplace.de/ereader/$version/OS81/update.zip" -o "$temp_dir/update.zip"
unzip -p "$temp_dir/update.zip" boot.img > "$temp_dir/boot.img"
unzip -p "$temp_dir/update.zip" META-INF/com/android/metadata > "$temp_dir/metadata"

if ! IFS= read -r -N 8 magic < "$temp_dir/boot.img" || [[ $magic != 'ANDROID!' ]]; then
    echo "Error: The firmware does not contain a valid Android boot image." >&2
    exit 1
fi

post_build=
post_build_count=0
while IFS= read -r line || [[ -n $line ]]; do
    line=${line%$'\r'}
    if [[ $line == post-build=* ]]; then
        ((post_build_count += 1))
        if (( post_build_count > 1 )); then
            echo "Error: Firmware metadata contains multiple post-build values." >&2
            exit 1
        fi
        post_build=${line#post-build=}
    fi
done < "$temp_dir/metadata"

if [[ -z $post_build ]]; then
    echo "Error: Firmware metadata has no post-build fingerprint." >&2
    exit 1
fi
if ! device_build=$(adb shell getprop ro.build.fingerprint); then
    echo "Error: Could not read the Tolino's fingerprint over adb." >&2
    exit 1
fi
device_build=${device_build//$'\r'/}
if [[ -z $device_build ]]; then
    echo "Error: The Tolino returned an empty fingerprint." >&2
    exit 1
fi
if [[ $post_build != "$device_build" ]]; then
    echo "Error: Firmware fingerprint does not match the Tolino." >&2
    echo "Firmware: $post_build" >&2
    echo "Tolino:   $device_build" >&2
    if [[ ${2:-} != --force ]]; then
        echo "Use --force only if you have independently confirmed the image matches." >&2
        exit 1
    fi
    echo "Warning: Continuing because --force was given." >&2
fi

if [[ -e $stock_image || -L $stock_image ]]; then
    if [[ ! -f $stock_image ]] || ! cmp -s -- "$temp_dir/boot.img" "$stock_image"; then
        echo "Error: Existing $stock_image does not match the downloaded image or cannot be read. Move it before continuing." >&2
        exit 1
    fi
    echo "Existing $stock_image matches the downloaded image."
else
    mv -- "$temp_dir/boot.img" "$stock_image"
    echo "Saved $stock_image for recovery."
fi
adb push "$stock_image" "/sdcard/Download/$stock_image"
echo "Boot image copied to the Tolino's Download folder."
