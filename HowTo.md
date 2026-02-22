# HowTo Guide: OnePlus 6T Multi-Boot Setup

This guide provides detailed instructions on how to transfer the setup scripts to your device, create a complete backup of critical partitions, and manage your boot options for Android, Windows, and Linux.

## 1. Transferring and Running Scripts in TWRP

To execute these scripts safely, your device must be booted into the TWRP Recovery environment.

**Prerequisites:**
- Device booted into TWRP.
- Device connected to your computer via USB.
- `adb` installed and working on your computer.

**Steps to Transfer:**
1. Open a terminal on your computer and navigate to this repository's root folder.
2. Push the `OnePlus6t` scripts to your device's internal storage:
   ```bash
   adb push OnePlus6t /sdcard/
   ```

**Steps to Run Scripts:**
1. In TWRP, tap on **Advanced** -> **Terminal**, or use `adb shell` from your computer.
2. Navigate to the scripts directory or run them directly. For example, to run a dry-run of the dual-boot setup:
   ```bash
   sh /sdcard/OnePlus6t/setup_dualboot_partitions.sh --dry-run
   ```
   *(Replace with the appropriate script and arguments for your setup.)*
3. **Important:** Running these setup scripts with `--hard-change` **will wipe all data** on your internal storage. Proceed ONLY after backing up!

---

## 2. Creating and Saving a Critical Partition Backup

Before making any partition changes, it is absolutely essential to back up your critical partitions (like modemst1, modemst2, persist, and bootloader). Losing these can permanently damage cellular connectivity or sensors.

**Step 1: Create the Backup on the Device**
1. Boot into TWRP.
2. Ensure you have transferred the scripts to `/sdcard/OnePlus6t/` as described above.
3. Open TWRP Terminal (or use `adb shell`) and run the backup script:
   ```bash
   sh /sdcard/OnePlus6t/backup_partitions.sh
   ```
4. The script will create a new folder under `/sdcard/op6t_backup/` with a timestamped directory containing all the `.img` files (e.g., `/sdcard/op6t_backup/20260222_180000/`) and a `restore.sh` script to revert changes.

**Step 2: Move the Backup to Your Computer**
1. Do not leave the backup on the internal storage, because partitioning **will format** your userdata (which includes `/sdcard`).
2. On your computer, pull the entire backup directory:
   ```bash
   adb pull /sdcard/op6t_backup ./my_op6t_backups
   ```
3. Store `./my_op6t_backups` securely on your PC or cloud storage.
4. *Note: If you run `setup_tripleboot_partitions.sh`, it also creates a partition info backup at `/sdcard/partition_backup_<timestamp>`. Pull that as well:*
   ```bash
   adb pull /sdcard/partition_backup_* ./my_op6t_backups/
   ```

**Reverting to Original State:**
To restore your partitions in the future, boot to TWRP, `adb push` your backup folder back to `/sdcard/`, and from the TWRP terminal run the `restore.sh` script included within your specific backup timestamp folder.

---

## 3. Choosing Boot Options

Once you have set up your partitions and flashed your respective Operating Systems, you use the `boot_selector.sh` script to switch between them. 

The script dynamically detects if you have Windows and/or Linux partitions and requires the boot images to be placed in `/data/boot_options/images/` by default.

**Method A: Interactive Boot Menu**
1. Reboot to TWRP.
2. Open TWRP Terminal or `adb shell`.
3. Run the script without arguments to open the interactive menu:
   ```bash
   sh /sdcard/OnePlus6t/boot_selector.sh
   ```
   *(Or if you moved the script to `/data/`, run `sh /data/boot_options/scripts/boot_selector.sh`)*
4. Select `1` for Android, `2` for Windows ARM, or `3` for Linux. The script will flash the corresponding boot image to the correct active slot and automatically reboot the device.

**Method B: Command-Line Arguments**
You can also immediately boot into an OS by passing an argument to the script:
```bash
# Boot into Android
sh /sdcard/OnePlus6t/boot_selector.sh android

# Boot into Windows
sh /sdcard/OnePlus6t/boot_selector.sh windows

# Boot into Linux
sh /sdcard/OnePlus6t/boot_selector.sh linux
```

**Additional Options:**
- **Status:** View your current setup, last booted OS, active slot, and missing images.
  ```bash
  sh /sdcard/OnePlus6t/boot_selector.sh status
  ```
- **Backup Current Boot Image:** Backup the boot image that is currently in your active slot.
  ```bash
  sh /sdcard/OnePlus6t/boot_selector.sh backup
  ```
