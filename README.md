# linux-on-smartphone
Scripts and instructions to boot multiple OS (Linux, Android, Windows) on supported smartphone devices (e.g., OnePlus 6T).

## Project Structure (OnePlus 6T)
The `OnePlus6t/` directory contains all necessary scripts and structure references for the device:
- `file_structure.md`: The expected `/data` partition directory tree for the boot images and scripts.
- `boot_selector.sh`: A dynamic multi-boot selector script to switch between Android, Windows, and Linux.
- `backup_partitions.sh`: A script to safely backup all your critical EFS, persist, and bootloader partitions.
- `setup_dualboot_partitions.sh`: A TWRP script to carve out space for a dual-boot setup (Android + Linux).
- `setup_tripleboot_partitions.sh`: A TWRP script to carve out space for a tri-boot setup (Android + Windows + Linux).

## Scripts & Usage

> **WARNING**: These scripts are intended to be run in a root/TWRP recovery environment on the device itself. Do not run them on your host PC!

### 1. Partition Setup Scripts
Both `setup_dualboot_partitions.sh` and `setup_tripleboot_partitions.sh` are designed to modify the partition table of the internal storage. 
- **Default (Dry-Run)**: Running either script without arguments will only print out the calculated layout changes without modifying the disk.
- **Applying Changes**: To actually apply the changes, format the partitions, and wipe userdata, you **must** supply the `--hard-change` argument explicitly.
```bash
# Example: Dry run of tripleboot
sh /sdcard/setup_tripleboot_partitions.sh --dry-run

# Example: Actually wipe and partition for tripleboot
sh /sdcard/setup_tripleboot_partitions.sh --hard-change
```

### 2. Critical Partition Backup
`backup_partitions.sh` will dump critical partitions (like modemst1, modemst2, persist, etc.) that contain IMEI and fingerprint calibration data to your `/sdcard`.
```bash
sh /sdcard/backup_partitions.sh
```

### 3. Boot Selector
`boot_selector.sh` reads the available partitions out of `/dev/block/by-name/` to detect your current setup (Single, Dual, or Tri-Boot) and flashes the appropriate boot image dynamically. It requires the boot images to be placed in `/data/triboot/images/` by default.
Run the script to access the interactive boot menu:
```bash
sh /data/triboot/scripts/boot_selector.sh
```
Or use the CLI arguments: `android`, `windows`, `linux`, `status`, `backup`.
