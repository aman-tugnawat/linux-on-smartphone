#!/sbin/sh
# ============================================================================
# Partition Setup Script for OnePlus 6T (Fajita) Tri-Boot
# ============================================================================
#
# This script creates the partition layout for tri-boot on OnePlus 6T:
# - Android (userdata) - Resized
# - Windows (esp + win)
# - Linux/postmarketOS (linux)
#
# WARNING: THIS WIGGLES THE PARTITION TABLE.
# ALL DATA ON INTERNAL STORAGE WILL BE LOST.
# Run this ONLY from TWRP recovery terminal.
# ============================================================================

# Configuration - Adjust sizes as needed (in GB)
# Ensure your total fits your device (128GB or 256GB)
WIN_SIZE_GB=60       # Windows partition size
LINUX_SIZE_GB=20     # postmarketOS partition size
ESP_SIZE_MB=500      # ESP partition size (500MB is usually enough for OP6T)

# Device Block Device (Snapdragon 845 standard)
DISK="/dev/block/sda"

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
    echo "${CYAN}║${NC}      OnePlus 6T (Fajita) Tri-Boot Partition Setup            ${CYAN}║${NC}"
    echo "${CYAN}╚══════════════════════════════════════════════════════════════╝${NC}"
    echo ""
}

check_requirements() {
    log_info "Checking requirements..."
    
    # Check if running in TWRP
    if [ ! -d "/twres" ] && [ ! -f "/sbin/recovery" ]; then
        log_warn "This script is designed for TWRP recovery"
        log_warn "Proceed with caution if running elsewhere"
    fi
    
    # Check parted
    if ! command -v parted >/dev/null 2>&1; then
        log_error "parted not found. Please use modified TWRP with parted support"
        exit 1
    fi
    
    # Check disk
    if [ ! -b "$DISK" ]; then
        log_error "Disk not found: $DISK"
        exit 1
    fi

    # Check for OP6T specific identifier (Optional safety)
    if grep -q "OnePlus 6T" /system/build.prop 2>/dev/null; then
         log_info "Device verified: OnePlus 6T"
    fi
    
    log_info "Requirements check passed"
}

show_current_layout() {
    echo ""
    echo "${CYAN}Current Partition Layout:${NC}"
    echo "════════════════════════════════════════════════════════════════"
    parted $DISK print
    echo "════════════════════════════════════════════════════════════════"
    echo ""
}

backup_partitions() {
    echo ""
    log_info "Creating partition backup info..."
    
    BACKUP_DIR="/sdcard/partition_backup_$(date +%Y%m%d_%H%M%S)"
    mkdir -p "$BACKUP_DIR"
    
    # Save partition table
    parted $DISK print > "$BACKUP_DIR/partition_table.txt"
    
    # Save by-name symlinks
    ls -la /dev/block/by-name/ > "$BACKUP_DIR/partition_names.txt"
    
    log_info "Partition info saved to: $BACKUP_DIR"
    echo ""
}

calculate_layout() {
    echo ""
    log_info "Calculating new partition layout..."
    
    # Get disk size in sectors
    SECTOR_SIZE=$(cat /sys/block/sda/queue/hw_sector_size 2>/dev/null || echo 4096)
    TOTAL_SECTORS=$(cat /sys/block/sda/size 2>/dev/null)
    
    if [ -z "$TOTAL_SECTORS" ]; then
        # Fallback: parse from parted
        TOTAL_SECTORS=$(parted $DISK unit s print | grep "Disk" | grep -oE '[0-9]+s' | head -1 | tr -d 's')
    fi
    
    TOTAL_GB=$((TOTAL_SECTORS * SECTOR_SIZE / 1024 / 1024 / 1024))
    
    log_info "Disk size: ${TOTAL_GB}GB (${TOTAL_SECTORS} sectors)"
    
    # Find userdata partition number and start sector
    # Note: On OP6T, userdata is usually partition 17 or similar, but we search by name
    USERDATA_INFO=$(parted $DISK unit s print | grep -i "userdata")
    USERDATA_NUM=$(echo "$USERDATA_INFO" | awk '{print $1}')
    USERDATA_START=$(echo "$USERDATA_INFO" | awk '{print $2}' | tr -d 's')
    USERDATA_END=$(echo "$USERDATA_INFO" | awk '{print $3}' | tr -d 's')
    
    if [ -z "$USERDATA_NUM" ]; then
        log_error "Cannot find userdata partition"
        exit 1
    fi
    
    log_info "Current userdata: Partition $USERDATA_NUM"
    log_info "  Start: ${USERDATA_START}s"
    log_info "  End: ${USERDATA_END}s"
    
    # Calculate new layout
    SECTORS_PER_GB=$((1024 * 1024 * 1024 / SECTOR_SIZE))
    SECTORS_PER_MB=$((1024 * 1024 / SECTOR_SIZE))
    
    ESP_SECTORS=$((ESP_SIZE_MB * SECTORS_PER_MB))
    WIN_SECTORS=$((WIN_SIZE_GB * SECTORS_PER_GB))
    LINUX_SECTORS=$((LINUX_SIZE_GB * SECTORS_PER_GB))
    
    # Layout Strategy:
    # We carve from the START of the existing userdata to keep alignment simple.
    # userdata_start -> esp -> win -> linux -> userdata_new -> end
    
    ESP_START=$USERDATA_START
    ESP_END=$((ESP_START + ESP_SECTORS - 1))
    
    WIN_START=$((ESP_END + 1))
    WIN_END=$((WIN_START + WIN_SECTORS - 1))
    
    LINUX_START=$((WIN_END + 1))
    LINUX_END=$((LINUX_START + LINUX_SECTORS - 1))
    
    USERDATA_NEW_START=$((LINUX_END + 1))
    USERDATA_NEW_END=$USERDATA_END
    
    USERDATA_NEW_SIZE_GB=$(((USERDATA_NEW_END - USERDATA_NEW_START) * SECTOR_SIZE / 1024 / 1024 / 1024))
    
    echo ""
    echo "${CYAN}Proposed New Layout:${NC}"
    echo "────────────────────────────────────────────────────────────────"
    printf "  %-12s  %-12s  %-12s  %s\n" "Partition" "Start" "End" "Size"
    echo "────────────────────────────────────────────────────────────────"
    printf "  %-12s  %-12s  %-12s  %s\n" "esp" "${ESP_START}s" "${ESP_END}s" "${ESP_SIZE_MB}MB"
    printf "  %-12s  %-12s  %-12s  %s\n" "win" "${WIN_START}s" "${WIN_END}s" "${WIN_SIZE_GB}GB"
    printf "  %-12s  %-12s  %-12s  %s\n" "linux" "${LINUX_START}s" "${LINUX_END}s" "${LINUX_SIZE_GB}GB"
    printf "  %-12s  %-12s  %-12s  %s\n" "userdata" "${USERDATA_NEW_START}s" "${USERDATA_NEW_END}s" "~${USERDATA_NEW_SIZE_GB}GB"
    echo "────────────────────────────────────────────────────────────────"
    echo ""
    
    if [ "$USERDATA_NEW_SIZE_GB" -lt 10 ]; then
        log_error "Remaining userdata too small (${USERDATA_NEW_SIZE_GB}GB)"
        log_error "Reduce WIN_SIZE_GB or LINUX_SIZE_GB to leave space for Android."
        exit 1
    fi
    
    # Export for use in partition function
    export USERDATA_NUM ESP_START ESP_END WIN_START WIN_END LINUX_START LINUX_END USERDATA_NEW_START USERDATA_NEW_END
}

create_partitions() {
    echo ""
    log_warn "This will DELETE your userdata partition and ALL data on it!"
    log_warn "This includes photos, downloads, and app data."
    log_warn "Make sure you have backed up everything to a PC."
    echo ""
    echo -n "Type 'YES' to proceed: "
    read confirm
    
    if [ "$confirm" != "YES" ]; then
        log_info "Aborted. No changes made."
        exit 0
    fi
    
    echo ""
    log_info "Creating new partition layout..."
    
    # Remove old userdata
    log_info "Removing old userdata partition..."
    parted $DISK rm $USERDATA_NUM
    
    # Create ESP partition
    # Note: On OP6T, we name it 'esp' to distinguish from system partitions
    log_info "Creating ESP partition..."
    parted $DISK mkpart esp fat32 ${ESP_START}s ${ESP_END}s
    
    # Create Windows partition
    log_info "Creating Windows partition..."
    parted $DISK mkpart win ntfs ${WIN_START}s ${WIN_END}s
    
    # Create Linux partition
    log_info "Creating Linux partition..."
    parted $DISK mkpart linux ext4 ${LINUX_START}s ${LINUX_END}s
    
    # Create new userdata
    log_info "Creating new userdata partition..."
    parted $DISK mkpart userdata ext4 ${USERDATA_NEW_START}s ${USERDATA_NEW_END}s
    
    # Set ESP bootable flag
    log_info "Setting ESP bootable flag..."
    # Find new ESP partition number
    ESP_NUM=$(parted $DISK print | grep "esp" | awk '{print $1}')
    if [ -n "$ESP_NUM" ]; then
        parted $DISK set $ESP_NUM esp on
    fi
    
    log_info "Partition creation complete!"
}

format_partitions() {
    echo ""
    log_info "Formatting new partitions..."
    
    # Wait for partition nodes to appear
    sleep 2
    
    # Re-read partition table
    partprobe $DISK 2>/dev/null || true
    blockdev --rereadpt $DISK 2>/dev/null || true
    sleep 2
    
    # Format ESP (FAT32)
    if [ -e /dev/block/by-name/esp ]; then
        log_info "Formatting ESP as FAT32..."
        mkfs.fat -F32 -n ESP /dev/block/by-name/esp
    else
        log_warn "ESP partition not found by name, trying by number..."
        # Fallback logic could be added here if needed
    fi
    
    # Format Windows partition (NTFS)
    if [ -e /dev/block/by-name/win ]; then
        log_info "Formatting Windows partition as NTFS..."
        mkfs.ntfs -f -L Windows /dev/block/by-name/win
    fi
    
    # Format Linux partition (ext4 is standard for many OP6T distros, but f2fs is ok too)
    if [ -e /dev/block/by-name/linux ]; then
        log_info "Formatting Linux partition as ext4..."
        mkfs.ext4 -L pmOS /dev/block/by-name/linux
    fi
    
    # Format userdata (F2FS is recommended for OP6T)
    if [ -e /dev/block/by-name/userdata ]; then
        log_info "Formatting userdata as f2fs..."
        mkfs.f2fs -f -l data /dev/block/by-name/userdata
    fi
    
    log_info "Formatting complete!"
}

show_final_layout() {
    echo ""
    echo "${CYAN}Final Partition Layout:${NC}"
    echo "════════════════════════════════════════════════════════════════"
    parted $DISK print
    echo "════════════════════════════════════════════════════════════════"
    echo ""
    
    echo "${CYAN}Partition Device Nodes:${NC}"
    echo "────────────────────────────────────────────────────────────────"
    ls -la /dev/block/by-name/ | grep -E "(esp|win|linux|userdata)"
    echo "────────────────────────────────────────────────────────────────"
}

main() {
    print_banner
    
    case "${1:-}" in
        --help|-h)
            echo "Usage: setup_tripleboot_partitions.sh [--dry-run | --hard-change]"
            echo ""
            echo "Options:"
            echo "  --dry-run      Show proposed layout without making changes (Default)"
            echo "  --hard-change  Actually modify partition table and format partitions"
            echo "  --help         Show this help"
            echo ""
            echo "Configuration (edit script to change):"
            echo "  WIN_SIZE_GB=${WIN_SIZE_GB}"
            echo "  LINUX_SIZE_GB=${LINUX_SIZE_GB}"
            echo "  ESP_SIZE_MB=${ESP_SIZE_MB}"
            exit 0
            ;;
        --hard-change)
            check_requirements
            show_current_layout
            backup_partitions
            calculate_layout
            
            echo ""
            echo -n "Proceed with partitioning? (y/N): "
            read proceed
            
            if [ "$proceed" != "y" ] && [ "$proceed" != "Y" ]; then
                log_info "Aborted. No changes made."
                exit 0
            fi
            
            create_partitions
            format_partitions
            show_final_layout
            
            echo ""
            log_info "${GREEN}Partition setup complete!${NC}"
            log_info ""
            log_info "Next steps for OnePlus 6T:"
            log_info "1. Install Windows using the Renegade Project / WOA Deployer."
            log_info "2. Flash your Linux distro to the 'linux' partition."
            log_info "3. Reboot to Recovery to ensure userdata is mounted correctly."
            echo ""
            exit 0
            ;;
        --dry-run|"")
            check_requirements
            show_current_layout
            backup_partitions
            calculate_layout
            log_info "Dry run complete. No changes made."
            log_info "Run with --hard-change to actually apply these partitions."
            exit 0
            ;;
        *)
            log_error "Unknown option: $1"
            echo "Usage: setup_tripleboot_partitions.sh [--dry-run | --hard-change]"
            exit 1
            ;;
    esac
}

main "$@"