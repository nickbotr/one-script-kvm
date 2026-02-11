#!/bin/bash

# QEMU/KVM Complete Setup Script for CachyOS
# Supports Windows 11 virtualization with networking and GUI

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Helper functions
print_success() {
    echo -e "${GREEN}[✓]${NC} $1"
}

print_error() {
    echo -e "${RED}[✗]${NC} $1"
}

print_info() {
    echo -e "${YELLOW}[→]${NC} $1"
}

# Check if running as root
if [ "$EUID" -eq 0 ]; then 
    print_error "Please run this script as a normal user with sudo privileges, not as root"
    exit 1
fi

# Check for sudo privileges
if ! sudo -n true 2>/dev/null; then
    print_error "This script requires sudo privileges. Please run with a user that has sudo access."
    exit 1
fi

print_info "Starting QEMU/KVM setup for CachyOS..."
echo ""

# 1. Check CPU virtualization support
print_info "Checking CPU virtualization support..."
if grep -E -q 'vmx|svm' /proc/cpuinfo; then
    if grep -q vmx /proc/cpuinfo; then
        print_success "Intel VT-x detected"
    else
        print_success "AMD-V detected"
    fi
else
    print_error "CPU virtualization not supported or not enabled in BIOS"
    exit 1
fi

# 2. Install QEMU/KVM packages
print_info "Installing QEMU/KVM and dependencies..."
sudo pacman -S --needed --noconfirm \
    qemu-full \
    libvirt \
    virt-manager \
    virt-viewer \
    dnsmasq \
    vde2 \
    iproute2 \
    openbsd-netcat \
    ebtables \
    iptables-nft \
    dmidecode \
    swtpm \
    qemu-img

print_success "QEMU/KVM packages installed"

# 3. Install OVMF for UEFI support (required for Windows 11)
print_info "Installing OVMF firmware for UEFI support (Windows 11 requirement)..."
sudo pacman -S --needed --noconfirm edk2-ovmf

print_success "OVMF firmware installed"

# 4. Enable and start libvirt service
print_info "Enabling and starting libvirtd service..."
sudo systemctl enable libvirtd.service
sudo systemctl start libvirtd.service
sudo systemctl enable virtlogd.service
sudo systemctl start virtlogd.service

print_success "libvirtd service started"

# 5. Add user to libvirt and kvm groups
print_info "Adding user $USER to libvirt and kvm groups..."
sudo usermod -aG libvirt "$USER"
sudo usermod -aG kvm "$USER"

print_success "User added to libvirt and kvm groups"

# 6. Configure default network
print_info "Setting up default virtual network..."
sudo virsh net-autostart default 2>/dev/null || true
sudo virsh net-start default 2>/dev/null || true

print_success "Default network configured"

# 7. Enable nested virtualization (optional but useful)
print_info "Enabling nested virtualization..."
if grep -q vmx /proc/cpuinfo; then
    # Intel
    echo "options kvm_intel nested=1" | sudo tee /etc/modprobe.d/kvm-nested.conf > /dev/null
    sudo modprobe -r kvm_intel 2>/dev/null || true
    sudo modprobe kvm_intel nested=1 2>/dev/null || true
else
    # AMD
    echo "options kvm_amd nested=1" | sudo tee /etc/modprobe.d/kvm-nested.conf > /dev/null
    sudo modprobe -r kvm_amd 2>/dev/null || true
    sudo modprobe kvm_amd nested=1 2>/dev/null || true
fi

print_success "Nested virtualization enabled"

# 8. Configure libvirt to use UEFI by default
print_info "Configuring UEFI firmware paths..."
sudo mkdir -p /etc/libvirt/qemu.conf.d/
cat << 'EOF' | sudo tee /etc/libvirt/qemu.conf.d/uefi.conf > /dev/null
nvram = [
    "/usr/share/edk2/x64/OVMF_CODE.4m.fd:/usr/share/edk2/x64/OVMF_VARS.4m.fd",
    "/usr/share/edk2/x64/OVMF_CODE.secboot.4m.fd:/usr/share/edk2/x64/OVMF_VARS.4m.fd",
    "/usr/share/edk2/x64/OVMF_CODE.fd:/usr/share/edk2/x64/OVMF_VARS.fd"
]
EOF

sudo systemctl restart libvirtd.service

print_success "UEFI firmware configured"

# 9. Set up TPM emulation (required for Windows 11)
print_info "Configuring TPM emulation support..."
sudo mkdir -p /var/lib/libvirt/swtpm
sudo chown -R libvirt-qemu:libvirt-qemu /var/lib/libvirt/swtpm

print_success "TPM emulation configured"

# 10. Configure default storage pool
print_info "Setting up default storage pool..."
DEFAULT_POOL_DIR="/var/lib/libvirt/images"
sudo mkdir -p "$DEFAULT_POOL_DIR"

# Define and start default pool if it doesn't exist
if ! sudo virsh pool-info default &>/dev/null; then
    sudo virsh pool-define-as default dir --target "$DEFAULT_POOL_DIR"
    sudo virsh pool-build default
    sudo virsh pool-start default
    sudo virsh pool-autostart default
    print_success "Default storage pool created"
else
    print_success "Default storage pool already exists"
fi

# 11. Install VirtIO drivers helper (optional but recommended for Windows)
print_info "Downloading VirtIO drivers info..."
VIRTIO_URL="https://fedorapeople.org/groups/virt/virtio-win/direct-downloads/stable-virtio/virtio-win.iso"
print_info "VirtIO drivers can be downloaded from: $VIRTIO_URL"
print_info "You can download this manually when creating Windows 11 VMs"

# 12. Check for UFW and configure if present
print_info "Checking for UFW firewall..."
if command -v ufw &> /dev/null; then
    if sudo ufw status | grep -q "Status: active"; then
        print_info "UFW is active - configuring for KVM/libvirt..."
        
        # Update before.rules with libvirt support
        print_info "Adding libvirt rules to UFW..."
        sudo tee /etc/ufw/before.rules > /dev/null << 'UFWEOF'
#
# rules.before
#
# Rules that should be run before the ufw command line added rules. Custom
# rules should be added to one of these chains:
#   ufw-before-input
#   ufw-before-output
#   ufw-before-forward
#

# NAT table rules for libvirt
*nat
:POSTROUTING ACCEPT [0:0]

# Forward traffic from libvirt virtual network
-A POSTROUTING -s 192.168.122.0/24 -d 224.0.0.0/24 -j RETURN
-A POSTROUTING -s 192.168.122.0/24 -d 255.255.255.255/32 -j RETURN
-A POSTROUTING -s 192.168.122.0/24 ! -d 192.168.122.0/24 -p tcp -j MASQUERADE --to-ports 1024-65535
-A POSTROUTING -s 192.168.122.0/24 ! -d 192.168.122.0/24 -p udp -j MASQUERADE --to-ports 1024-65535
-A POSTROUTING -s 192.168.122.0/24 ! -d 192.168.122.0/24 -j MASQUERADE

COMMIT

# Don't delete these required lines, otherwise there will be errors
*filter
:ufw-before-input - [0:0]
:ufw-before-output - [0:0]
:ufw-before-forward - [0:0]
:ufw-not-local - [0:0]
# End required lines

# Allow traffic from/to virbr0 (libvirt bridge)
-A ufw-before-input -i virbr0 -j ACCEPT
-A ufw-before-output -o virbr0 -j ACCEPT
-A ufw-before-forward -i virbr0 -j ACCEPT
-A ufw-before-forward -o virbr0 -j ACCEPT

# allow all on loopback
-A ufw-before-input -i lo -j ACCEPT
-A ufw-before-output -o lo -j ACCEPT

# quickly process packets for which we already have a connection
-A ufw-before-input -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
-A ufw-before-output -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
-A ufw-before-forward -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT

# drop INVALID packets (logs these in loglevel medium and higher)
-A ufw-before-input -m conntrack --ctstate INVALID -j ufw-logging-deny
-A ufw-before-input -m conntrack --ctstate INVALID -j DROP

# ok icmp codes for INPUT
-A ufw-before-input -p icmp --icmp-type destination-unreachable -j ACCEPT
-A ufw-before-input -p icmp --icmp-type time-exceeded -j ACCEPT
-A ufw-before-input -p icmp --icmp-type parameter-problem -j ACCEPT
-A ufw-before-input -p icmp --icmp-type echo-request -j ACCEPT

# ok icmp code for FORWARD
-A ufw-before-forward -p icmp --icmp-type destination-unreachable -j ACCEPT
-A ufw-before-forward -p icmp --icmp-type time-exceeded -j ACCEPT
-A ufw-before-forward -p icmp --icmp-type parameter-problem -j ACCEPT
-A ufw-before-forward -p icmp --icmp-type echo-request -j ACCEPT

# allow dhcp client to work
-A ufw-before-input -p udp --sport 67 --dport 68 -j ACCEPT

# allow DHCP from dnsmasq to VMs (CRITICAL for libvirt)
-A ufw-before-input -i virbr0 -p udp --dport 67 -j ACCEPT
-A ufw-before-output -o virbr0 -p udp --sport 67 -j ACCEPT

#
# ufw-not-local
#
-A ufw-before-input -j ufw-not-local

# if LOCAL, RETURN
-A ufw-not-local -m addrtype --dst-type LOCAL -j RETURN

# if MULTICAST, RETURN
-A ufw-not-local -m addrtype --dst-type MULTICAST -j RETURN

# if BROADCAST, RETURN
-A ufw-not-local -m addrtype --dst-type BROADCAST -j RETURN

# all other non-local packets are dropped
-A ufw-not-local -m limit --limit 3/min --limit-burst 10 -j ufw-logging-deny
-A ufw-not-local -j DROP

# allow MULTICAST mDNS for service discovery (be sure the MULTICAST line above
# is uncommented)
-A ufw-before-input -p udp -d 224.0.0.251 --dport 5353 -j ACCEPT

# allow MULTICAST UPnP for service discovery (be sure the MULTICAST line above
# is uncommented)
-A ufw-before-input -p udp -d 239.255.255.250 --dport 1900 -j ACCEPT

# don't delete the 'COMMIT' line or these rules won't be processed
COMMIT
UFWEOF

        # Set forward policy to ACCEPT
        sudo sed -i 's/DEFAULT_FORWARD_POLICY="DROP"/DEFAULT_FORWARD_POLICY="ACCEPT"/' /etc/default/ufw
        
        # Reload UFW
        sudo ufw reload
        
        print_success "UFW configured for KVM/libvirt"
    else
        print_info "UFW is installed but not active"
    fi
else
    print_info "UFW not detected - skipping firewall configuration"
fi

# 13. Verify installation
print_info "Verifying installation..."
echo ""

# Check if KVM module is loaded
if lsmod | grep -q kvm; then
    print_success "KVM kernel module loaded"
else
    print_error "KVM kernel module not loaded"
fi

# Check libvirtd status
if systemctl is-active --quiet libvirtd; then
    print_success "libvirtd service is running"
else
    print_error "libvirtd service is not running"
fi

# Check default network
if sudo virsh net-info default &>/dev/null; then
    print_success "Default network is active"
else
    print_error "Default network is not active"
fi

# Summary
echo ""
echo "════════════════════════════════════════════════════════════════"
print_success "QEMU/KVM setup complete!"
echo "════════════════════════════════════════════════════════════════"
echo ""
print_info "Next steps:"
echo "  1. Log out and log back in (or reboot) for group changes to take effect"
echo "  2. Launch virt-manager to create VMs: virt-manager"
echo "  3. For Windows 11, ensure VM has:"
echo "     - UEFI firmware (Q35 chipset)"
echo "     - TPM 2.0 device"
echo "     - Secure Boot enabled"
echo "     - At least 4GB RAM and 64GB disk"
echo "     - Network device: e1000e (works out of box) or virtio (needs drivers)"
echo ""
print_info "VirtIO drivers for Windows: $VIRTIO_URL"
echo ""
print_info "Useful commands:"
echo "  - List VMs: virsh list --all"
echo "  - Start VM: virsh start <vm-name>"
echo "  - Stop VM: virsh shutdown <vm-name>"
echo "  - GUI manager: virt-manager"
echo ""
if command -v ufw &> /dev/null && sudo ufw status | grep -q "Status: active"; then
    print_info "UFW Firewall: Configured for KVM ✓"
fi
echo ""
print_info "Troubleshooting VM network issues:"
echo "  1. Check if VM got an IP: sudo virsh net-dhcp-leases default"
echo "  2. Verify NAT rules: sudo iptables -t nat -L -n -v | grep 192.168.122"
echo "  3. Test DHCP traffic: sudo tcpdump -i virbr0 port 67 or port 68"
echo "  4. Check firewall: sudo ufw status verbose"
echo "  5. If UFW blocks network, this script should have fixed it automatically"
echo ""
print_success "Happy virtualizing! 🚀"
echo ""
