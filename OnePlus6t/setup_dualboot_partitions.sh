#!/sbin/sh
# ============================================================================
# Dual-Boot Partition Setup Script for OnePlus 6T (Fajita)
# ============================================================================
#
# This script creates a clean DUAL-BOOT layout:
# 1. Android (userdata) - Resized to fit remaining space
# 2. Linux (linux) - Fixed size specified below
#
# WARNING: THIS WILL WIPE ALL INTERNAL STORAGE DATA!
# Run this ONLY from TWRP recovery terminal.
# ============================================================================

# ============================================================================
# CONFIGURATION MACROS
# ============================================================================

# How much space (in GB) do you want for Linux?
# The remaining space will be automatically assigned to Android.
# Example: If you have 128GB and set this to 32, Android gets ~90GB.
LINUX_SIZE_GB=32

# ============================================================================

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
    echo "${CYAN}║${NC}      OnePlus 6T Dual-Boot Setup (Android + Linux)            ${CYAN}║${NC}"
    echo "${CYAN}╚══════════════════════════════════════════════════════════════╝${NC}"
    echo ""
}

check_requirements() {
    log_info "Checking requirements..."
    
    # Check if running in TWRP
    if [ ! -d "/twres" ] && [ ! -f "/sbin/recovery" ]; then
        log_warn "This script is designed for TWRP recovery"
    fi
    
    # Check parted
    if ! command -v parted >/dev/null 2>&1; then
        log_error "parted not found. Please use a TWRP with parted support."
        exit 1
    fi
    
    # Check disk
    if [ ! -b "$DISK" ]; then
        log_error "Disk not found: $DISK"
        exit 1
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

calculate_layout() {
    echo ""
    log_info "Calculating new partition layout..."
    
    # Get disk size details
    SECTOR_SIZE=$(cat /sys/block/sda/queue/hw_sector_size 2>/dev/null || echo 4096)
    
    # Find current userdata partition to get boundaries
    USERDATA_INFO=$(parted $DISK unit s print | grep -i "userdata")
    USERDATA_NUM=$(echo "$USERDATA_INFO" | awk '{print $1}')
    USERDATA_START=$(echo "$USERDATA_INFO" | awk '{print $2}' | tr -d 's')
    USERDATA_END=$(echo "$USERDATA_INFO" | awk '{print $3}' | tr -d 's')
    
    if [ -z "$USERDATA_NUM" ]; then
        log_error "Cannot find userdata partition! Is the device encrypted or corrupted?"
        exit 1
    fi
    
    log_info "Original Userdata: Partition $USERDATA_NUM"
    log_info "  Start: ${USERDATA_START}s"
    log_info "  End:   ${USERDATA_END}s"
    
    # Calculate Sectors
    SECTORS_PER_GB=$((1024 * 1024 * 1024 / SECTOR_SIZE))
    LINUX_SECTORS=$((LINUX_SIZE_GB * SECTORS_PER_GB))
    
    # --- Layout Strategy ---
    # We carve Linux from the END of the available space to keep Android at the front.
    # Layout: [ ... System ... ] [ Userdata (Android) ] [ Linux ]
    
    # New Userdata (Android) starts where old one started
    USERDATA_NEW_START=$USERDATA_START
    
    # Linux Ends where old userdata ended
    LINUX_END=$USERDATA_END
    
    # Linux Starts = End - Size
    LINUX_START=$((LINUX_END - LINUX_SECTORS))
    
    # New Userdata Ends right before Linux starts
    USERDATA_NEW_END=$((LINUX_START - 1))
    
    # Calculate resulting sizes for display
    USERDATA_NEW_SIZE_SECTORS=$((USERDATA_NEW_END - USERDATA_NEW_START))
    USERDATA_NEW_SIZE_GB=$((USERDATA_NEW_SIZE_SECTORS * SECTOR_SIZE / 1024 / 1024 / 1024))
    
    echo ""
    echo "${CYAN}Proposed New Layout:${NC}"
    echo "────────────────────────────────────────────────────────────────"
    printf "  %-12s  %-12s  %-12s  %s\n" "Partition" "Start" "End" "Size"
    echo "────────────────────────────────────────────────────────────────"
    printf "  %-12s  %-12s  %-12s  ~%s\n" "userdata" "${USERDATA_NEW_START}s" "${USERDATA_NEW_END}s" "${USERDATA_NEW_SIZE_GB}GB (Android)"
    printf "  %-12s  %-12s  %-12s  %s\n" "linux" "${LINUX_START}s" "${LINUX_END}s" "${LINUX_SIZE_GB}GB (Linux)"
    echo "────────────────────────────────────────────────────────────────"
    echo ""
    
    if [ "$USERDATA_NEW_SIZE_GB" -lt 10 ]; then
        log_error "Error: Remaining space for Android is too small (${USERDATA_NEW_SIZE_GB}GB)."
        log_error "Please reduce LINUX_SIZE_GB in the script configuration."
        exit 1
    fi
    
    # Export for next steps
    export USERDATA_NUM LINUX_START LINUX_END USERDATA_NEW_START USERDATA_NEW_END
}

create_partitions() {
    echo ""
    log_warn "!!! FINAL WARNING !!!"
    log_warn "This will DELETE your current 'userdata' partition."
    log_warn "All photos, apps, and files on Internal Storage will be LOST."
    echo ""
    echo -n "Type 'YES' to wipe data and partition: "
    read confirm
    
    if [ "$confirm" != "YES" ]; then
        log_info "Aborted. No changes made."
        exit 0
    fi
    
    echo ""
    log_info "Applying changes..."
    
    # 1. Remove old userdata
    log_info "Removing old userdata partition..."
    parted $DISK rm $USERDATA_NUM
    
    # 2. Create new userdata (Android)
    log_info "Creating new Android userdata partition..."
    parted $DISK mkpart userdata ext4 ${USERDATA_NEW_START}s ${USERDATA_NEW_END}s
    
    # 3. Create Linux partition
    log_info "Creating Linux partition..."
    parted $DISK mkpart linux ext4 ${LINUX_START}s ${LINUX_END}s
    
    log_info "Partition table updated."
}

format_partitions() {
    echo ""
    log_info "Formatting partitions..."
    
    # Sync disk
    partprobe $DISK 2>/dev/null || true
    sleep 2
    
    # Format Linux (ext4)
    # Most OP6T Linux distros (Mobian/Droidian) expect ext4
    if [ -e /dev/block/by-name/linux ]; then
        log_info "Formatting Linux partition (ext4)..."
        mkfs.ext4 -L linux /dev/block/by-name/linux
    else
        log_error "Could not find linux partition to format!"
    fi
    
    # Format Android Userdata (f2fs)
    # OnePlus uses F2FS for userdata
    if [ -e /dev/block/by-name/userdata ]; then
        log_info "Formatting Android userdata (f2fs)..."
        mkfs.f2fs -f -l data /dev/block/by-name/userdata
    else
        log_error "Could not find userdata partition to format!"
    fi
    
    log_info "Formatting complete."
}

main() {
    print_banner
    
    case "${1:-}" in
        --help|-h)
            echo "Usage: setup_dualboot_partitions.sh [--dry-run | --hard-change]"
            echo "Edit the file to change LINUX_SIZE_GB (Current: ${LINUX_SIZE_GB}GB)"
            echo ""
            echo "Options:"
            echo "  --dry-run      Show proposed layout without making changes (Default)"
            echo "  --hard-change  Actually modify partition table and format partitions"
            echo "  --help         Show this help"
            exit 0
            ;;
        --hard-change)
            check_requirements
            show_current_layout
            calculate_layout
            
            echo ""
            echo -n "Proceed with partitioning? (y/N): "
            read proceed
            
            if [ "$proceed" != "y" ] && [ "$proceed" != "Y" ]; then
                log_info "Aborted."
                exit 0
            fi
            
            create_partitions
            format_partitions
            
            echo ""
            log_info "${GREEN}Dual-Boot Setup Complete!${NC}"
            log_info "1. Android Userdata is formatted and ready."
            log_info "2. 'linux' partition is ready for rootfs flashing."
            echo ""
            exit 0
            ;;
        --dry-run|"")
            check_requirements
            show_current_layout
            calculate_layout
            log_info "Dry run complete. No changes made."
            log_info "Run with --hard-change to actually apply these partitions."
            exit 0
            ;;
        *)
            log_error "Unknown option: $1"
            echo "Usage: setup_dualboot_partitions.sh [--dry-run | --hard-change]"
            exit 1
            ;;
    esac
}

main "$@"