#!/bin/bash

################################################################################
# Setup script for GSConnect/KDEConnect with Flatpak browsers
# Supports multiple browsers with automatic detection and installation/uninstallation
# Author: GSConnect-Bypass
# License: MIT
################################################################################

set -o pipefail

# Color definitions
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

USER_HOME=$HOME

# Dictionary of supported Flatpak browsers
declare -A BROWSERS=(
    ["LibreWolf"]="io.gitlab.librewolf-community"
    ["Firefox"]="org.mozilla.firefox"
    ["Chromium"]="org.chromium.Chromium"
    ["Google Chrome"]="com.google.Chrome"
    ["Microsoft Edge"]="com.microsoft.Edge"
    ["Brave"]="com.brave.Browser"
    ["Vivaldi"]="com.vivaldi.Vivaldi"
    ["Opera"]="com.opera.Opera"
)

################################################################################
# UTILITY FUNCTIONS
################################################################################

print_header() {
    echo -e "\n${BLUE}╔════════════════════════════════════════════════════════════╗${NC}"
    echo -e "${BLUE}║${NC}  $1"
    echo -e "${BLUE}╚════════════════════════════════════════════════════════════╝${NC}\n"
}

print_info() {
    echo -e "${BLUE}ℹ${NC}  $1"
}

print_success() {
    echo -e "${GREEN}✓${NC}  $1"
}

print_warning() {
    echo -e "${YELLOW}⚠${NC}  $1"
}

print_error() {
    echo -e "${RED}✗${NC}  $1"
}

# Check if flatpak is installed
check_flatpak() {
    if ! command -v flatpak &> /dev/null; then
        print_error "Flatpak is not installed or not in PATH."
        exit 1
    fi
    print_success "Flatpak is installed"
}

# Check if a flatpak app is installed
is_flatpak_installed() {
    local app_id=$1
    flatpak list --app --columns=application 2>/dev/null | grep -q "^$app_id$"
}

# Get installed browsers
get_installed_browsers() {
    local installed=()
    for browser_name in "${!BROWSERS[@]}"; do
        local app_id="${BROWSERS[$browser_name]}"
        if is_flatpak_installed "$app_id"; then
            installed+=("$browser_name:$app_id")
        fi
    done
    printf '%s\n' "${installed[@]}"
}

# Check if GSConnect is installed
check_gsconnect() {
    local gsconnect_path="$USER_HOME/.local/share/gnome-shell/extensions/gsconnect@andyholmes.github.io/service/nativeMessagingHost.js"
    if [ -f "$gsconnect_path" ]; then
        echo "$gsconnect_path"
        return 0
    fi
    return 1
}

# Check if KDEConnect is installed
check_kdeconnect() {
    if command -v kdeconnect-cli &> /dev/null || command -v kdeconnect-handler &> /dev/null; then
        return 0
    fi
    return 1
}

################################################################################
# INSTALLATION FUNCTIONS
################################################################################

setup_gsconnect() {
    local app_id=$1
    local app_name=$2
    local gsconnect_path
    
    print_info "Configuring GSConnect for $app_name ($app_id)..."
    
    # Verify GSConnect is installed
    if ! gsconnect_path=$(check_gsconnect); then
        print_error "GSConnect extension not found. Please install it first:"
        echo "  1. Install GNOME Shell Extension (gsconnect) from extensions.gnome.org"
        echo "  2. Enable it in GNOME Settings"
        return 1
    fi
    
    # Grant Flatpak D-Bus permissions
    print_info "Granting Flatpak D-Bus permissions to $app_name..."
    if ! flatpak override --user --talk-name=org.freedesktop.Flatpak "$app_id" 2>/dev/null; then
        print_error "Failed to grant Flatpak permissions"
        return 1
    fi
    print_success "Flatpak permissions granted"
    
    # Create necessary directories and files
    local bin_dir="$USER_HOME/.var/app/$app_id/data/bin"
    local manifest_dir="$USER_HOME/.var/app/$app_id/.librewolf/native-messaging-hosts"
    
    mkdir -p "$bin_dir" "$manifest_dir"
    print_success "Directories created"
    
    # Create wrapper script
    local wrapper_script="$bin_dir/gsconnect-wrapper.sh"
    cat << WRAPPER_EOF > "$wrapper_script"
#!/bin/bash
# Auto-generated wrapper script for GSConnect
# This script uses flatpak-spawn to execute the native messaging host on the host system
exec flatpak-spawn --host "$gsconnect_path" "\$@"
WRAPPER_EOF
    chmod +x "$wrapper_script"
    print_success "Wrapper script created: $wrapper_script"
    
    # Create manifest JSON
    local manifest_file="$manifest_dir/org.gnome.shell.extensions.gsconnect.json"
    cat << MANIFEST_EOF > "$manifest_file"
{
  "name": "org.gnome.shell.extensions.gsconnect",
  "description": "GSConnect Native Messaging Host",
  "path": "$wrapper_script",
  "type": "stdio",
  "allowed_extensions": [
    "gsconnect@andyholmes.github.io"
  ]
}
MANIFEST_EOF
    print_success "Manifest file created: $manifest_file"
    
    print_success "GSConnect setup completed for $app_name"
    echo -e "  ${YELLOW}→${NC} You may need to restart $app_name for changes to take effect"
    return 0
}

setup_kdeconnect() {
    local app_id=$1
    local app_name=$2
    
    print_info "Configuring KDEConnect for $app_name ($app_id)..."
    
    # Verify KDEConnect is installed
    if ! check_kdeconnect; then
        print_error "KDEConnect is not installed. Please install it first:"
        echo "  sudo apt install kdeconnect  # Debian/Ubuntu"
        echo "  sudo dnf install kdeconnect  # Fedora"
        echo "  sudo pacman -S kdeconnect    # Arch"
        return 1
    fi
    
    # Grant Flatpak D-Bus permissions for KDEConnect
    print_info "Granting Flatpak D-Bus permissions for KDEConnect..."
    if ! flatpak override --user --talk-name=org.kde.kdeconnect.service "$app_id" 2>/dev/null; then
        print_error "Failed to grant KDEConnect D-Bus permissions"
        return 1
    fi
    
    # Also grant access to other relevant D-Bus services
    flatpak override --user --talk-name=org.freedesktop.DBus.Properties "$app_id" 2>/dev/null
    
    print_success "KDEConnect permissions granted for $app_name"
    echo -e "  ${YELLOW}→${NC} You may need to restart $app_name for changes to take effect"
    return 0
}

################################################################################
# UNINSTALLATION FUNCTIONS
################################################################################

uninstall_gsconnect() {
    local app_id=$1
    local app_name=$2
    
    print_info "Removing GSConnect setup for $app_name..."
    
    # Remove directories and files
    local bin_dir="$USER_HOME/.var/app/$app_id/data/bin"
    local manifest_dir="$USER_HOME/.var/app/$app_id/.librewolf/native-messaging-hosts"
    
    if [ -d "$bin_dir" ]; then
        rm -rf "$bin_dir"
        print_success "Wrapper directory removed"
    fi
    
    if [ -d "$manifest_dir" ]; then
        rm -rf "$manifest_dir"
        print_success "Manifest directory removed"
    fi
    
    # Revoke Flatpak D-Bus permissions (SECURITY FIX)
    print_info "Revoking Flatpak D-Bus permissions..."
    if flatpak override --user --remove --talk-name=org.freedesktop.Flatpak "$app_id" 2>/dev/null; then
        print_success "Flatpak permissions revoked (security vulnerability closed)"
    fi
    
    print_success "GSConnect removed from $app_name"
}

uninstall_kdeconnect() {
    local app_id=$1
    local app_name=$2
    
    print_info "Removing KDEConnect setup for $app_name..."
    
    # Revoke Flatpak D-Bus permissions (SECURITY FIX)
    print_info "Revoking Flatpak D-Bus permissions..."
    flatpak override --user --remove --talk-name=org.kde.kdeconnect.service "$app_id" 2>/dev/null
    flatpak override --user --remove --talk-name=org.freedesktop.DBus.Properties "$app_id" 2>/dev/null
    
    print_success "KDEConnect permissions revoked for $app_name (security vulnerability closed)"
}

################################################################################
# INTERACTIVE MENU
################################################################################

show_main_menu() {
    print_header "GSConnect/KDEConnect Setup for Flatpak Browsers"
    
    echo "What would you like to do?"
    echo ""
    echo "1) Install GSConnect/KDEConnect"
    echo "2) Uninstall GSConnect/KDEConnect"
    echo "3) Exit"
    echo ""
    read -p "Choose an option (1-3): " choice
    echo ""
    
    case $choice in
        1) install_menu ;;
        2) uninstall_menu ;;
        3) print_info "Exiting..."; exit 0 ;;
        *) print_error "Invalid option"; show_main_menu ;;
    esac
}

install_menu() {
    print_header "Installation Setup"
    
    # Check for installed browsers
    local installed_browsers=()
    while IFS=: read -r name app_id; do
        installed_browsers+=("$name:$app_id")
    done < <(get_installed_browsers)
    
    if [ ${#installed_browsers[@]} -eq 0 ]; then
        print_error "No supported Flatpak browsers detected."
        echo "Please install one of these browsers first:"
        for browser in "${!BROWSERS[@]}"; do
            echo "  • $browser"
        done
        show_main_menu
        return
    fi
    
    # Select browser
    print_info "Detected installed browsers:"
    echo ""
    local i=1
    for entry in "${installed_browsers[@]}"; do
        IFS=: read -r name app_id <<< "$entry"
        echo "$i) $name ($app_id)"
        ((i++))
    done
    echo ""
    read -p "Select a browser (1-${#installed_browsers[@]}): " browser_choice
    
    if ! [[ "$browser_choice" =~ ^[0-9]+$ ]] || [ "$browser_choice" -lt 1 ] || [ "$browser_choice" -gt ${#installed_browsers[@]} ]; then
        print_error "Invalid choice"
        show_main_menu
        return
    fi
    
    local selected_browser="${installed_browsers[$((browser_choice-1))]}"
    IFS=: read -r browser_name app_id <<< "$selected_browser"
    
    # Check for available apps
    echo ""
    print_info "Available applications:"
    echo ""
    
    local available_apps=()
    local app_count=1
    
    if gsconnect_path=$(check_gsconnect); then
        available_apps+=("GSConnect")
        echo "$app_count) GSConnect - GNOME Shell Extension"
        ((app_count++))
    else
        print_warning "GSConnect not found (install GNOME Shell Extension)"
    fi
    
    if check_kdeconnect; then
        available_apps+=("KDEConnect")
        echo "$app_count) KDEConnect - KDE Remote Connectivity"
        ((app_count++))
    else
        print_warning "KDEConnect not found (install kdeconnect package)"
    fi
    
    if [ ${#available_apps[@]} -eq 0 ]; then
        print_error "Neither GSConnect nor KDEConnect is installed."
        show_main_menu
        return
    fi
    
    echo ""
    read -p "Select an application (1-${#available_apps[@]}): " app_choice
    
    if ! [[ "$app_choice" =~ ^[0-9]+$ ]] || [ "$app_choice" -lt 1 ] || [ "$app_choice" -gt ${#available_apps[@]} ]; then
        print_error "Invalid choice"
        show_main_menu
        return
    fi
    
    echo ""
    local selected_app="${available_apps[$((app_choice-1))]}"
    
    # SECURITY WARNING
    echo -e "${RED}╔════════════════════════════════════════════════════════════╗${NC}"
    echo -e "${RED}║${NC}  ${RED}SECURITY WARNING${NC}"
    echo -e "${RED}║${NC}  This setup grants $selected_app D-Bus access to Flatpak,"
    echo -e "${RED}║${NC}  allowing it to execute commands on the host system."
    echo -e "${RED}║${NC}  Only proceed if you trust this application."
    echo -e "${RED}╚════════════════════════════════════════════════════════════╝${NC}"
    echo ""
    read -p "Do you want to proceed? (yes/no): " confirm
    
    if [ "$confirm" != "yes" ]; then
        print_info "Installation cancelled"
        show_main_menu
        return
    fi
    
    echo ""
    
    # Perform installation
    case $selected_app in
        "GSConnect") setup_gsconnect "$app_id" "$browser_name" ;;
        "KDEConnect") setup_kdeconnect "$app_id" "$browser_name" ;;
    esac
    
    echo ""
    read -p "Press Enter to return to main menu..."
    show_main_menu
}

uninstall_menu() {
    print_header "Uninstallation Setup"
    
    # Check for installed browsers
    local installed_browsers=()
    while IFS=: read -r name app_id; do
        installed_browsers+=("$name:$app_id")
    done < <(get_installed_browsers)
    
    if [ ${#installed_browsers[@]} -eq 0 ]; then
        print_error "No supported Flatpak browsers detected."
        show_main_menu
        return
    fi
    
    # Select browser
    print_info "Detected installed browsers:"
    echo ""
    local i=1
    for entry in "${installed_browsers[@]}"; do
        IFS=: read -r name app_id <<< "$entry"
        echo "$i) $name ($app_id)"
        ((i++))
    done
    echo ""
    read -p "Select a browser (1-${#installed_browsers[@]}): " browser_choice
    
    if ! [[ "$browser_choice" =~ ^[0-9]+$ ]] || [ "$browser_choice" -lt 1 ] || [ "$browser_choice" -gt ${#installed_browsers[@]} ]; then
        print_error "Invalid choice"
        show_main_menu
        return
    fi
    
    local selected_browser="${installed_browsers[$((browser_choice-1))]}"
    IFS=: read -r browser_name app_id <<< "$selected_browser"
    
    # Check what was installed
    echo ""
    print_info "Checking current setup for $browser_name..."
    echo ""
    
    local bin_dir="$USER_HOME/.var/app/$app_id/data/bin"
    local manifest_dir="$USER_HOME/.var/app/$app_id/.librewolf/native-messaging-hosts"
    
    local setup_options=()
    local option_count=1
    
    if [ -d "$bin_dir" ] && [ -f "$bin_dir/gsconnect-wrapper.sh" ]; then
        setup_options+=("GSConnect")
        echo "$option_count) GSConnect (remove)"
        ((option_count++))
    fi
    
    if [ -d "$manifest_dir" ] || [ -d "$USER_HOME/.var/app/$app_id/data/bin" ]; then
        # Check for KDEConnect markers (D-Bus permissions)
        if flatpak override --user --show "$app_id" 2>/dev/null | grep -q "org.kde.kdeconnect.service"; then
            setup_options+=("KDEConnect")
            echo "$option_count) KDEConnect (revoke permissions)"
            ((option_count++))
        fi
    fi
    
    if [ ${#setup_options[@]} -eq 0 ]; then
        print_info "No GSConnect/KDEConnect setup found for $browser_name"
        show_main_menu
        return
    fi
    
    echo ""
    echo "$option_count) Remove all"
    echo ""
    read -p "Select an option (1-$option_count): " removal_choice
    
    if ! [[ "$removal_choice" =~ ^[0-9]+$ ]] || [ "$removal_choice" -lt 1 ] || [ "$removal_choice" -gt $option_count ]; then
        print_error "Invalid choice"
        show_main_menu
        return
    fi
    
    echo ""
    print_warning "This will revoke Flatpak D-Bus permissions and remove files."
    read -p "Are you sure? (yes/no): " confirm
    
    if [ "$confirm" != "yes" ]; then
        print_info "Uninstallation cancelled"
        show_main_menu
        return
    fi
    
    echo ""
    
    if [ "$removal_choice" -eq "$option_count" ]; then
        # Remove all
        for option in "${setup_options[@]}"; do
            case $option in
                "GSConnect") uninstall_gsconnect "$app_id" "$browser_name" ;;
                "KDEConnect") uninstall_kdeconnect "$app_id" "$browser_name" ;;
            esac
        done
    else
        # Remove selected
        local selected_option="${setup_options[$((removal_choice-1))]}"
        case $selected_option in
            "GSConnect") uninstall_gsconnect "$app_id" "$browser_name" ;;
            "KDEConnect") uninstall_kdeconnect "$app_id" "$browser_name" ;;
        esac
    fi
    
    echo ""
    read -p "Press Enter to return to main menu..."
    show_main_menu
}

################################################################################
# MAIN EXECUTION
################################################################################

main() {
    check_flatpak
    show_main_menu
}

main
