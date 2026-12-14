# Tolino Vision 6 Root (firmware 16.x, tested on 16.2.2) - Linux
## Why?
I followed [the tutorial by Chalid El-Heliebi](https://allesebook.de/anleitung/tolino-vision-6-root-adb-und-apps-installieren-anleitung-982588/) while creating this Linux script.

## How to
### Requirements
- A Tolino Vision 6 with USB debugging enabled and connected via USB. Accept the USB debugging prompt on the Tolino.
- [Android platform tools](https://developer.android.com/tools/releases/platform-tools) (`adb` and `fastboot`), `bash`, `curl` and `unzip`.
- [Magisk v22.1](https://github.com/topjohnwu/Magisk/releases/tag/v22.1). The APK's SHA256 checksum is `22ef6017c2ad8222b89d98eb46ebd9566605ee2cd2ac0614014b2f659d250f5f`.

This was tested on firmware 16.2.2. Other firmware versions have not been tested with this method.
Keep a copy of the stock boot image for recovery. Flashing a boot image can prevent the Tolino from starting.
Connect only the Tolino while running these steps.

### First step
Connect the running Tolino via USB and run from this repository's directory:

```sh
bash root_tolino_vision_6.sh
```

Enter the firmware version from the Tolino settings when asked.
The script downloads the official `update.zip`, extracts `boot.img` and compares its `post-build` fingerprint with the Tolino's fingerprint.
It saves the stock image in the current directory and pushes a copy to the Tolino's Download folder.
Keep the local stock image for recovery. If the fingerprints do not match, the script stops.

### Patch the boot image
Enter the path to the downloaded Magisk v22.1 APK when asked, or press Enter if it is already installed.
Check the APK's SHA256 checksum before installing it.
For example, run `sha256sum Magisk-v22.1.apk` and compare the output with the checksum above.
Open Magisk on the Tolino. Select 'Install', then 'Select and Patch a File' and choose the stock image in the Download folder.
Leave all options off, including keeping AVB/dm-verity, patching vbmeta in the boot image and recovery mode.
Press Enter in the terminal after Magisk finishes patching. The script pulls the new patched image to the current directory and starts flashing it.

### Flash the boot image
The script reboots the connected Tolino into fastboot and waits for it to appear before flashing.
The e-ink screen keeps its last image and does not show whether fastboot is running.
To flash an existing image instead, run `bash root_tolino_vision_6.sh patched-boot-16.2.2.img` with the image's filename.
If the Tolino is powered off, hold the power and the lower button on the right side of the device until fastboot detects it.

The warning `skip copying boot image avb footer` can appear while flashing.
Do not use `fastboot boot` to test an image; it does not seem to work, as my device was stuck multiple times trying it.

### Start the Tolino
After a successful flash, hold power for about 20 seconds until the LED flashes, then press power for 2–3 seconds.

### Verify
After the Tolino starts, run:

```sh
adb shell su -c id
```

Accept the superuser request on the Tolino. The output should include `uid=0(root)`.

### Recovery
If the Tolino does not start, hold power and the lower button on the right side of the device to enter fastboot.
Flash the saved stock image, using your firmware version in the filename:

```sh
bash restore_stock_boot.sh boot-16.2.2-stock.img
```

Start the Tolino by hand as described above.

### Notes
On Fedora 39, [whatevergit](https://github.com/whatevergit) reported needing newer platform tools and `sudo` for fastboot ([issue #1](https://github.com/A-wels/Tolino-vision-6-root-linux/issues/1)).
They used platform-tools r35.0.0. Download the current version from the link in Requirements and add its `platform-tools` folder to your PATH.
If fastboot cannot access the Tolino, configure a udev rule for USB ID `1f3a:1010` or run the flash manually with `sudo`.
For example, after entering fastboot and checking that only the Tolino is connected:

```sh
sudo env "PATH=$PATH" fastboot devices
sudo env "PATH=$PATH" fastboot flash boot patched-boot-16.2.2.img
```

Use the patched image saved by the script for your firmware version. For recovery, use the saved stock image instead.
Start the Tolino by hand after a successful flash.
Keep holding the power and lower button until the terminal shows the device; releasing them too early can leave fastboot waiting.

### Warnings
- Do not use the old firmware 16.0 `custom_boot.img` on other firmware.
- Do not update Magisk or the Magisk app. Versions 26.1 and 31.1 failed to boot on firmware 16.2.2.
- Firmware updates remove root. Download and patch the matching stock boot image again after each update.

### Install Apps (optional)
Get the files from the tutorial. Its 35.5MB zip file has the SHA256 checksum `a6f34ef28e346268a889975bc2f8686349e39b45f0ee836dfb84eac2c87c4649`.
Unzip the contents so that the `c_adb` folder is in the current directory, then run `sh install_apps.sh` and wait for the device to reboot.
The script uninstalls Magisk and installs the bundled Magisk v22.1 again.

### Setup (optional)
- Select 'Simple Ink Launcher' as your launcher.
- Press on 'VirtualSoftKeys'
- 'Go to Settings'
- 'Allow' and swipe up from bottom of the page
- 'Go to settings'
- Activate VirtualSoftKeys and swipe up again
- Select 'Dont remind' and select 'I knew'
- Setup VirtualSoftKeys to your liking and swipe up from the bottom of the page
- You are done
