#!/sbin/sh
# ============================================================================
# Dynamic Multi-Boot Selector for OnePlus 6T (Fajita)
# ============================================================================
#
# Supports both Dual-Boot (Android + Linux) and 
# Tri-Boot (Android + Windows + Linux) by dynamically checking partitions.
#
# ============================================================================

# Configuration
BASE_DIR="/data/boot_options"
IMAGES_DIR="${BASE_DIR}/images"
CONFIG_DIR="${BASE_DIR}/config"
SCRIPTS_DIR="${BASE_DIR}/scripts"

# Boot image paths
BOOT_ANDROID="${IMAGES_DIR}/boot_android.img"
BOOT_WINDOWS="${IMAGES_DIR}/boot_windows.img"
BOOT_LINUX="${IMAGES_DIR}/boot_linux.img"

# DTBO paths (optional, some OSes don't need different DTBO)
DTBO_ANDROID="${IMAGES_DIR}/dtbo_android.img"
DTBO_LINUX="${IMAGES_DIR}/dtbo_linux.img"

# Partition block devices
BOOT_PARTITION="/dev/block/by-name/boot"
BOOT_A="/dev/block/by-name/boot_a"
BOOT_B="/dev/block/by-name/boot_b"
DTBO_PARTITION="/dev/block/by-name/dtbo"
DTBO_A="/dev/block/by-name/dtbo_a"
DTBO_B="/dev/block/by-name/dtbo_b"
VBMETA_A="/dev/block/by-name/vbmeta_a"
VBMETA_B="/dev/block/by-name/vbmeta_b"

# State file to track current OS
CURRENT_OS_FILE="${CONFIG_DIR}/current_os.txt"
LAST_ANDROID_SLOT="${CONFIG_DIR}/last_android_slot.txt"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

# Global state for detected setup
HAS_WINDOWS=false
HAS_LINUX=false
SETUP_TYPE="Single-Boot"

print_banner() {
    echo ""
    echo "${CYAN}╔══════════════════════════════════════════════════════════════╗${NC}"
    echo "${CYAN}║${NC}        ${GREEN}OnePlus 6T${NC} - Dynamic Boot Selector                    ${CYAN}║${NC}"
    echo "${CYAN}║${NC}        Detected Setup: ${YELLOW}${SETUP_TYPE}${NC}                      ${CYAN}║${NC}"
    echo "${CYAN}╚══════════════════════════════════════════════════════════════╝${NC}"
    echo ""
}

log_info() { echo "${GREEN}[INFO]${NC} $1"; }
log_warn() { echo "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo "${RED}[ERROR]${NC} $1"; }
log_step() { echo "${BLUE}[STEP]${NC} $1"; }

# Check if running as root
check_root() {
    if [ "$(id -u)" != "0" ]; then
        log_error "This script must be run as root"
        exit 1
    fi
}

# Initialize directory structure
init_dirs() {
    mkdir -p "${IMAGES_DIR}"
    mkdir -p "${CONFIG_DIR}"
    mkdir -p "${SCRIPTS_DIR}"
}

# ============================================================================
# Detection Logic
# ============================================================================
detect_setup() {
    if [ -e "/dev/block/by-name/win" ] || [ -e "/dev/block/by-name/esp" ]; then
        HAS_WINDOWS=true
    fi
    
    if [ -e "/dev/block/by-name/linux" ]; then
        HAS_LINUX=true
    fi
    
    if [ "$HAS_WINDOWS" = true ] && [ "$HAS_LINUX" = true ]; then
        SETUP_TYPE="Tri-Boot (Android/Win/Linux)"
    elif [ "$HAS_WINDOWS" = true ]; then
        SETUP_TYPE="Dual-Boot (Android/Windows)"
    elif [ "$HAS_LINUX" = true ]; then
        SETUP_TYPE="Dual-Boot (Android/Linux)"
    else
        SETUP_TYPE="Single-Boot (Android Only)"
    fi
}

# Get current active slot (a or b)
get_active_slot() {
    SLOT=$(getprop ro.boot.slot_suffix 2>/dev/null | tr -d '_')
    if [ -z "$SLOT" ]; then
        SLOT=$(bootctl get-current-slot 2>/dev/null)
        case "$SLOT" in
            0) SLOT="a" ;;
            1) SLOT="b" ;;
            *) SLOT="a" ;;
        esac
    fi
    echo "$SLOT"
}

# Set active slot
set_active_slot() {
    local slot="$1"
    log_step "Setting active slot to: $slot"
    
    if command -v bootctl >/dev/null 2>&1; then
        case "$slot" in
            a|A) bootctl set-active-boot-slot 0 ;;
            b|B) bootctl set-active-boot-slot 1 ;;
        esac
    fi
    
    if [ -f /sys/module/kp_common/parameters/slot_suffix ]; then
        echo "_${slot}" > /sys/module/kp_common/parameters/slot_suffix
    fi
}

# Check if boot image exists
check_image() {
    local image="$1"
    local name="$2"
    
    if [ ! -f "$image" ]; then
        log_error "$name boot image not found: $image"
        log_warn "Please copy the boot image to: $image"
        return 1
    fi
    
    if ! head -c 8 "$image" 2>/dev/null | grep -q "ANDROID!"; then
        log_warn "$name image may not be a valid Android/Linux boot image format"
    fi
    return 0
}

# Flash boot image to partition
flash_boot() {
    local image="$1"
    local target="$2"
    
    log_step "Flashing boot image..."
    log_info "Source: $image"
    log_info "Target: $target"
    
    if [ ! -f "$image" ]; then
        log_error "Source image not found: $image"
        return 1
    fi
    if [ ! -e "$target" ]; then
        log_error "Target partition not found: $target"
        return 1
    fi
    
    dd if="$image" of="$target" bs=4M 2>/dev/null
    local result=$?
    
    if [ $result -eq 0 ]; then
        sync
        log_info "Boot image flashed successfully"
        return 0
    else
        log_error "Failed to flash boot image (dd returned $result)"
        return 1
    fi
}

# Flash DTBO if provided
flash_dtbo() {
    local image="$1"
    local target="$2"
    
    if [ ! -f "$image" ]; then
        log_info "No DTBO image provided, skipping"
        return 0
    fi
    
    log_step "Flashing DTBO..."
    dd if="$image" of="$target" bs=4M 2>/dev/null
    local result=$?
    
    if [ $result -eq 0 ]; then
        sync
        log_info "DTBO flashed successfully"
        return 0
    else
        log_warn "Failed to flash DTBO"
        return 1
    fi
}

# Disable AVB verification
disable_avb() {
    log_step "Ensuring AVB is disabled..."
    for vbmeta in "$VBMETA_A" "$VBMETA_B"; do
        if [ -e "$vbmeta" ]; then
            current=$(dd if="$vbmeta" bs=1 skip=123 count=1 2>/dev/null | od -An -tx1 | tr -d ' ')
            if [ "$current" != "02" ] && [ "$current" != "03" ]; then
                log_warn "AVB may not be fully disabled on $vbmeta"
            fi
        fi
    done
    log_info "AVB check complete"
}

save_state() {
    local os="$1"
    echo "$os" > "$CURRENT_OS_FILE"
    log_info "State saved: $os"
}

get_state() {
    if [ -f "$CURRENT_OS_FILE" ]; then
        cat "$CURRENT_OS_FILE"
    else
        echo "unknown"
    fi
}

backup_current_boot() {
    local slot=$(get_active_slot)
    local backup_file="${IMAGES_DIR}/boot_backup_$(date +%Y%m%d_%H%M%S).img"
    
    log_step "Backing up current boot image..."
    case "$slot" in
        a|A) dd if="$BOOT_A" of="$backup_file" bs=4M 2>/dev/null ;;
        b|B) dd if="$BOOT_B" of="$backup_file" bs=4M 2>/dev/null ;;
        *)   dd if="$BOOT_A" of="$backup_file" bs=4M 2>/dev/null ;;
    esac
    
    if [ $? -eq 0 ]; then
        log_info "Backup saved: $backup_file"
        return 0
    else
        log_error "Backup failed"
        return 1
    fi
}

# ============================================================================
# Boot Functions
# ============================================================================

boot_android() {
    print_banner
    log_info "Preparing to boot: ${GREEN}Android${NC}"
    echo ""
    
    if ! check_image "$BOOT_ANDROID" "Android"; then
        log_error "Cannot proceed without Android boot image"
        return 1
    fi
    
    local slot="a"
    if [ -f "$LAST_ANDROID_SLOT" ]; then
        slot=$(cat "$LAST_ANDROID_SLOT")
    fi
    
    local boot_target="$BOOT_A"
    local dtbo_target="$DTBO_A"
    case "$slot" in
        b|B)
            boot_target="$BOOT_B"
            dtbo_target="$DTBO_B"
            ;;
    esac
    
    log_info "Using slot: $slot"
    
    if ! flash_boot "$BOOT_ANDROID" "$boot_target"; then return 1; fi
    if [ -f "$DTBO_ANDROID" ]; then flash_dtbo "$DTBO_ANDROID" "$dtbo_target"; fi
    
    set_active_slot "$slot"
    disable_avb
    save_state "android"
    
    echo ""
    log_info "${GREEN}Ready to boot Android!${NC}"
    log_info "Rebooting in 3 seconds..."
    sleep 3
    reboot
}

boot_windows() {
    if [ "$HAS_WINDOWS" = false ]; then
        log_error "Windows partition not detected. Cannot boot Windows."
        sleep 2
        return 1
    fi

    print_banner
    log_info "Preparing to boot: ${BLUE}Windows ARM${NC}"
    echo ""
    
    if ! check_image "$BOOT_WINDOWS" "Windows UEFI"; then
        log_error "Cannot proceed without Windows UEFI boot image"
        return 1
    fi
    
    local current_slot=$(get_active_slot)
    echo "$current_slot" > "$LAST_ANDROID_SLOT"
    
    local boot_target="$BOOT_A"
    
    if ! flash_boot "$BOOT_WINDOWS" "$boot_target"; then return 1; fi
    
    set_active_slot "a"
    save_state "windows"
    
    echo ""
    log_info "${BLUE}Ready to boot Windows ARM!${NC}"
    log_info "Rebooting in 3 seconds..."
    sleep 3
    reboot
}

boot_linux() {
    if [ "$HAS_LINUX" = false ]; then
        log_error "Linux partition not detected. Cannot boot Linux."
        sleep 2
        return 1
    fi

    print_banner
    log_info "Preparing to boot: ${YELLOW}Linux (postmarketOS/Droidian)${NC}"
    echo ""
    
    if ! check_image "$BOOT_LINUX" "Linux"; then
        log_error "Cannot proceed without Linux boot image"
        return 1
    fi
    
    local current_slot=$(get_active_slot)
    echo "$current_slot" > "$LAST_ANDROID_SLOT"
    
    local boot_target="$BOOT_B"
    local dtbo_target="$DTBO_B"
    
    if ! flash_boot "$BOOT_LINUX" "$boot_target"; then return 1; fi
    if [ -f "$DTBO_LINUX" ]; then flash_dtbo "$DTBO_LINUX" "$dtbo_target"; fi
    
    set_active_slot "b"
    disable_avb
    save_state "linux"
    
    echo ""
    log_info "${YELLOW}Ready to boot Linux!${NC}"
    log_info "Rebooting in 3 seconds..."
    sleep 3
    reboot
}

# ============================================================================
# Interactive Menu
# ============================================================================

show_status() {
    print_banner
    
    echo "${CYAN}Current Status:${NC}"
    echo "────────────────────────────────────────"
    local current=$(get_state)
    echo "  Last booted OS:  ${GREEN}$current${NC}"
    local slot=$(get_active_slot)
    echo "  Active slot:     ${GREEN}$slot${NC}"
    echo ""
    
    echo "${CYAN}Boot Images in ${IMAGES_DIR}:${NC}"
    echo "────────────────────────────────────────"
    if [ -f "$BOOT_ANDROID" ]; then echo "  Android:    ${GREEN}✓ Found${NC}"; else echo "  Android:    ${RED}✗ Not found${NC}"; fi
    if [ -f "$BOOT_WINDOWS" ]; then echo "  Windows:    ${GREEN}✓ Found${NC}"; else echo "  Windows:    ${RED}✗ Not found${NC}"; fi
    if [ -f "$BOOT_LINUX" ]; then echo "  Linux:      ${GREEN}✓ Found${NC}"; else echo "  Linux:      ${RED}✗ Not found${NC}"; fi
    echo ""
    
    echo "${CYAN}Detected Partitions:${NC}"
    echo "────────────────────────────────────────"
    if [ "$HAS_WINDOWS" = true ]; then echo "  Windows (win/esp): ${GREEN}✓ Found${NC}"; else echo "  Windows (win/esp): ${RED}✗ Missing${NC}"; fi
    if [ "$HAS_LINUX" = true ]; then echo "  Linux (linux):     ${GREEN}✓ Found${NC}"; else echo "  Linux (linux):     ${RED}✗ Missing${NC}"; fi
    echo ""
}

show_menu() {
    while true; do
        print_banner
        
        echo "${CYAN}Select an operating system to boot:${NC}"
        echo ""
        echo "  ${GREEN}1)${NC} Boot Android"
        
        if [ "$HAS_WINDOWS" = true ]; then
            echo "  ${BLUE}2)${NC} Boot Windows ARM"
        else
            echo "  ${RED}2) Boot Windows ARM (Unavailable - Partition missing)${NC}"
        fi
        
        if [ "$HAS_LINUX" = true ]; then
            echo "  ${YELLOW}3)${NC} Boot Linux"
        else
            echo "  ${RED}3) Boot Linux (Unavailable - Partition missing)${NC}"
        fi
        
        echo ""
        echo "  ${CYAN}4)${NC} Show Status"
        echo "  ${CYAN}5)${NC} Backup Current Boot Image"
        echo "  ${RED}0)${NC} Exit"
        echo ""
        echo -n "Enter choice [1-5, 0]: "
        
        read choice
        
        case "$choice" in
            1) boot_android && break ;;
            2) boot_windows && break ;;
            3) boot_linux && break ;;
            4) show_status; echo "Press Enter to return to menu..."; read temp ;;
            5) backup_current_boot; sleep 2 ;;
            0) echo ""; log_info "Exiting. No changes made."; exit 0 ;;
            *) log_error "Invalid choice: $choice"; sleep 1 ;;
        esac
    done
}

# ============================================================================
# Main Entry Point
# ============================================================================

main() {
    check_root
    init_dirs
    detect_setup # Run detection logic immediately
    
    case "${1:-}" in
        android) boot_android ;;
        windows|win) boot_windows ;;
        linux|pmos|droidian) boot_linux ;;
        status|info) show_status ;;
        backup) backup_current_boot ;;
        help|--help|-h)
            echo "Usage: boot_selector.sh [COMMAND]"
            echo "Commands: android, windows, linux, status, backup"
            ;;
        "") show_menu ;;
        *)
            log_error "Unknown command: $1"
            exit 1
            ;;
    esac
}

main "$@"