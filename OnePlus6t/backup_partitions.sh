#!/sbin/sh
# ============================================================================
# Critical Partition Backup Script for OnePlus 6T (Fajita)
# ============================================================================
# 
# Run this from TWRP Terminal!
# Creates backups of critical partitions (EFS, Persist, Bootloader).
#
# ============================================================================

BACKUP_BASE="/sdcard/op6t_backup"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
BACKUP_DIR="${BACKUP_BASE}/${TIMESTAMP}"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

log_info() { echo "${GREEN}[INFO]${NC} $1"; }
log_warn() { echo "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo "${RED}[ERROR]${NC} $1"; }

print_banner() {
    echo ""
    echo "${CYAN}╔══════════════════════════════════════════════════════════════╗${NC}"
    echo "${CYAN}║${NC}      Critical Partition Backup for OnePlus 6T (Fajita)       ${CYAN}║${NC}"
    echo "${CYAN}╚══════════════════════════════════════════════════════════════╝${NC}"
    echo ""
}

# Critical partitions that MUST be backed up
# Note: OnePlus 6T stores IMEI in modemst1/2 and Fingerprint Calib in persist
CRITICAL_PARTITIONS="
modemst1
modemst2
fsc
fsg
persist
boot_a
boot_b
dtbo_a
dtbo_b
vbmeta_a
vbmeta_b
abl_a
abl_b
xbl_a
xbl_b
xbl_config_a
xbl_config_b
keymaster_a
keymaster_b
"

# Additional partitions recommended for backup
# Adjusted for OnePlus 6T A/B layout
OPTIONAL_PARTITIONS="
bluetooth_a
bluetooth_b
dsp_a
dsp_b
logo_a
logo_b
devcfg_a
devcfg_b
qupfw_a
qupfw_b
storsec
op1
op2
"

backup_partition() {
    local part_name="$1"
    local part_path="/dev/block/by-name/${part_name}"
    local output_file="${BACKUP_DIR}/${part_name}.img"
    
    # Check if partition exists before trying to dump
    if [ ! -e "$part_path" ]; then
        # Silent fail for optional partitions to keep log clean, or warn if preferred
        # log_warn "Partition not found: $part_name (Skipping)"
        return 1
    fi
    
    printf "  Backing up %-15s ... " "$part_name"
    
    if dd if="$part_path" of="$output_file" bs=4M 2>/dev/null; then
        local size=$(ls -lh "$output_file" 2>/dev/null | awk '{print $5}')
        echo "${GREEN}OK${NC} ($size)"
        return 0
    else
        echo "${RED}FAILED${NC}"
        return 1
    fi
}

verify_backup() {
    local part_name="$1"
    local backup_file="${BACKUP_DIR}/${part_name}.img"
    local part_path="/dev/block/by-name/${part_name}"
    
    if [ ! -f "$backup_file" ]; then
        return 1
    fi
    
    # Compare MD5
    local backup_md5=$(md5sum "$backup_file" 2>/dev/null | awk '{print $1}')
    local part_md5=$(dd if="$part_path" bs=4M 2>/dev/null | md5sum | awk '{print $1}')
    
    if [ "$backup_md5" = "$part_md5" ]; then
        return 0
    else
        return 1
    fi
}

create_restore_script() {
    local script="${BACKUP_DIR}/restore.sh"
    
    cat > "$script" << 'RESTORE_SCRIPT'
#!/sbin/sh
# Restore script for OnePlus 6T partition backup
# Run from TWRP terminal

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

echo "OnePlus 6T Partition Restore"
echo "============================"
echo ""
echo "This will restore partitions from: $SCRIPT_DIR"
echo ""

restore_partition() {
    local name="$1"
    local img="${SCRIPT_DIR}/${name}.img"
    local dev="/dev/block/by-name/${name}"
    
    if [ ! -f "$img" ]; then
        echo "  $name: SKIP (no backup)"
        return
    fi
    
    if [ ! -e "$dev" ]; then
        echo "  $name: SKIP (partition not found)"
        return
    fi
    
    printf "  Restoring %-15s ... " "$name"
    if dd if="$img" of="$dev" bs=4M 2>/dev/null; then
        echo "OK"
    else
        echo "FAILED"
    fi
}

echo "Restoring critical partitions..."
# Restoring Persist/Modem partitions
for part in modemst1 modemst2 fsc fsg persist; do
    restore_partition "$part"
done

# Restoring Boot partitions
for part in boot_a boot_b dtbo_a dtbo_b; do
    restore_partition "$part"
done

echo ""
echo "Restore complete. Reboot to apply changes."
RESTORE_SCRIPT

    chmod +x "$script"
    log_info "Restore script created: $script"
}

create_info_file() {
    local info_file="${BACKUP_DIR}/backup_info.txt"
    
    cat > "$info_file" << EOF
OnePlus 6T (Fajita) Partition Backup
=====================================
Created: $(date)
Device: $(getprop ro.product.device 2>/dev/null || echo "fajita")
Build: $(getprop ro.build.display.id 2>/dev/null || echo "unknown")

Backup Contents:
EOF
    
    ls -la "${BACKUP_DIR}"/*.img 2>/dev/null >> "$info_file"
    
    echo "" >> "$info_file"
    echo "Partition Table:" >> "$info_file"
    # sda is the main UFS storage on 845 devices
    parted /dev/block/sda print 2>/dev/null >> "$info_file"
    
    log_info "Backup info saved: $info_file"
}

main() {
    print_banner
    
    # Check storage
    if [ ! -d "/sdcard" ]; then
        mkdir -p /sdcard
        mount /data/media/0 /sdcard 2>/dev/null
    fi
    
    if [ ! -w "/sdcard" ]; then
        log_error "Cannot write to /sdcard"
        log_info "Try mounting data first: mount /data"
        exit 1
    fi
    
    # Create backup directory
    mkdir -p "$BACKUP_DIR"
    log_info "Backup directory: $BACKUP_DIR"
    echo ""
    
    # Backup critical partitions
    echo "${CYAN}Backing up CRITICAL partitions:${NC}"
    echo "────────────────────────────────────────────────────────────────"
    
    critical_failed=0
    for part in $CRITICAL_PARTITIONS; do
        if ! backup_partition "$part"; then
            critical_failed=$((critical_failed + 1))
        fi
    done
    
    echo ""
    
    # Backup optional partitions
    echo "${CYAN}Backing up optional partitions:${NC}"
    echo "────────────────────────────────────────────────────────────────"
    
    for part in $OPTIONAL_PARTITIONS; do
        backup_partition "$part"
    done
    
    echo ""
    
    # Verify critical backups
    echo "${CYAN}Verifying critical backups:${NC}"
    echo "────────────────────────────────────────────────────────────────"
    
    verify_failed=0
    # Verifying the most dangerous partitions
    for part in modemst1 modemst2 fsc fsg persist; do
        printf "  Verifying %-15s ... " "$part"
        if verify_backup "$part"; then
            echo "${GREEN}OK${NC}"
        else
            echo "${RED}MISMATCH${NC}"
            verify_failed=$((verify_failed + 1))
        fi
    done
    
    echo ""
    
    # Create helper files
    create_restore_script
    create_info_file
    
    # Summary
    echo ""
    echo "${CYAN}Backup Summary:${NC}"
    echo "────────────────────────────────────────────────────────────────"
    
    total_size=$(du -sh "$BACKUP_DIR" 2>/dev/null | awk '{print $1}')
    file_count=$(ls -1 "${BACKUP_DIR}"/*.img 2>/dev/null | wc -l)
    
    echo "  Location:     $BACKUP_DIR"
    echo "  Total size:   $total_size"
    echo "  Files:        $file_count partition images"
    
    if [ $critical_failed -gt 0 ]; then
        echo ""
        log_error "$critical_failed critical partition(s) failed to backup!"
        log_warn "DO NOT proceed with partitioning until resolved!"
    elif [ $verify_failed -gt 0 ]; then
        echo ""
        log_warn "$verify_failed backup(s) failed verification"
        log_warn "Consider re-running backup"
    else
        echo ""
        log_info "${GREEN}All critical partitions backed up successfully!${NC}"
    fi
    
    echo ""
    log_warn "IMPORTANT: Copy this backup to a PC or cloud storage!"
    log_warn "Path: $BACKUP_DIR"
    echo ""
}

main "$@"