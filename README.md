# QEMU/KVM Setup Script for CachyOS (Arch-based)

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)
[![Arch](https://img.shields.io/badge/Arch-based-1793D1?logo=arch-linux&logoColor=fff)](https://archlinux.org/)
[![QEMU](https://img.shields.io/badge/QEMU-KVM-FF6600?logo=qemu&logoColor=fff)](https://www.qemu.org/)

A comprehensive, one-script setup for QEMU/KVM virtualization on CachyOS and other Arch-based distributions. Includes full support for Windows 11 virtualization with UEFI, TPM 2.0, and automatic UFW firewall configuration.

## Features

- ✅ **Complete QEMU/KVM installation** with all dependencies
- ✅ **Windows 11 ready** (UEFI, TPM 2.0, Secure Boot support)
- ✅ **Network configuration** (NAT, DHCP, bridge networking)
- ✅ **Automatic UFW firewall setup** (if UFW is installed and active)
- ✅ **GUI management tools** (virt-manager, virt-viewer)
- ✅ **Nested virtualization** support
- ✅ **Verification checks** to ensure everything works

## Quick Start

```bash
# Download the script
curl -O https://raw.githubusercontent.com/nickbotr/one-script-kvm/main/setup-kvm.sh

# Or use wget
wget https://raw.githubusercontent.com/nickbotr/one-script-kvm/main/setup-kvm.sh

# Make it executable
chmod +x setup-kvm.sh

# Run it
./setup-kvm.sh

# Log out and back in (or reboot) for group changes to take effect
```

## What Gets Installed

### Core Packages
- `qemu-full` - QEMU virtualization
- `libvirt` - Virtualization API
- `virt-manager` - GUI management tool
- `virt-viewer` - VM console viewer

### Networking
- `dnsmasq` - DHCP and DNS for VMs
- `vde2` - Virtual Distributed Ethernet
- `iproute2` - Network configuration tools (replaces deprecated `bridge-utils` on Arch)
- `openbsd-netcat` - Network utilities
- `ebtables` - Ethernet bridge filtering
- `iptables-nft` - Firewall rules

### Windows 11 Support
- `edk2-ovmf` - UEFI firmware
- `swtpm` - TPM 2.0 emulation

### Utilities
- `dmidecode` - Hardware information
- `qemu-img` - Disk image management

## Requirements

- **CachyOS** or any Arch-based distribution
- **Sudo privileges**
- **CPU with virtualization support** (Intel VT-x or AMD-V)
  - Enable in BIOS if not already enabled
- At least **4GB RAM** (8GB+ recommended for running VMs)
- **Storage space** for VM disk images

## Creating Your First VM

### Using virt-manager (GUI)

1. Launch virt-manager:
   ```bash
   virt-manager
   ```

2. Click "Create a new virtual machine"

3. Follow the wizard:
   - **Step 1**: Choose installation method (ISO image)
   - **Step 2**: Browse to your OS ISO file
   - **Step 3**: Allocate memory and CPUs
   - **Step 4**: Create virtual disk
   - **Step 5**: Name your VM and customize before install

### For Windows 11 Specifically

**Important settings for Windows 11:**

1. **Before installation:**
   - Chipset: **Q35**
   - Firmware: **UEFI x86_64: /usr/share/edk2/x64/OVMF_CODE.fd**
   - Check "Customize configuration before install"

2. **In customization screen:**
   - Add Hardware → TPM → Type: **Emulated**, Model: **TMP 2.0**
   - Overview → Enable **Secure Boot** (under firmware settings)
   - NIC → Device model: **e1000e** (works out of box)
     - Or use **virtio** for better performance (requires VirtIO drivers)

3. **Resources:**
   - Minimum: 4GB RAM, 64GB disk
   - Recommended: 8GB+ RAM, 128GB+ disk

### VirtIO Drivers for Windows

For better performance with Windows guests, use VirtIO devices:

1. Download VirtIO drivers ISO:
   ```
   https://fedorapeople.org/groups/virt/virtio-win/direct-downloads/stable-virtio/virtio-win.iso
   ```

2. Attach the ISO to your VM as a CD-ROM

3. During Windows installation:
   - Load driver → Browse → CD drive → Select appropriate driver

4. After installation:
   - Install remaining drivers from Device Manager

## Networking

### Default NAT Network

VMs use the default NAT network (`virbr0`):
- **VM network**: 192.168.122.0/24
- **Gateway**: 192.168.122.1
- **DHCP range**: 192.168.122.2 - 192.168.122.254

VMs can:
- ✅ Access the internet through the host
- ✅ Communicate with the host
- ✅ Communicate with each other
- ❌ Not directly accessible from outside the host

### Checking Network Status

```bash
# List networks
sudo virsh net-list --all

# Show default network details
sudo virsh net-info default

# View DHCP leases (active VMs)
sudo virsh net-dhcp-leases default
```

## Firewall Configuration (UFW)

The script **automatically configures UFW** if it's installed and active. It adds:

- NAT rules for VM internet access
- DHCP rules for VM IP assignment
- Bridge traffic forwarding rules

### Manual UFW Configuration

If you install UFW after running this script, or if you have issues:

```bash
# The script handles this automatically, but if you need to do it manually:

# 1. Edit /etc/default/ufw
sudo nano /etc/default/ufw
# Change: DEFAULT_FORWARD_POLICY="ACCEPT"

# 2. Add rules to /etc/ufw/before.rules
# (See fix-ufw-kvm-final.sh for complete rules)

# 3. Reload UFW
sudo ufw reload
```

## Troubleshooting

### VM Has No Network Connection

1. **Check if VM got an IP:**
   ```bash
   sudo virsh net-dhcp-leases default
   ```
   If empty, the VM didn't get DHCP.

2. **Check NAT rules exist:**
   ```bash
   sudo iptables -t nat -L -n -v | grep 192.168.122
   ```
   Should show MASQUERADE rules.

3. **Monitor DHCP traffic:**
   ```bash
   # Install tcpdump if needed
   sudo pacman -S tcpdump
   
   # Monitor DHCP requests
   sudo tcpdump -i virbr0 port 67 or port 68
   ```
   Start the VM and you should see DHCP requests.

4. **Check firewall:**
   ```bash
   sudo ufw status verbose
   ```
   Should show `Status: active` with forward policy ACCEPT.

5. **If UFW is blocking:**
   ```bash
   # Temporary test - disable UFW
   sudo ufw disable
   
   # If that fixes it, re-run the setup script
   # or use the fix-ufw-kvm-final.sh script
   ```

### Windows VM Network Issues

1. **Check NIC driver in Windows:**
   - Open Device Manager
   - Look under "Network adapters"
   - Yellow warning? Driver missing.

2. **Use e1000e for quick setup:**
   - Shut down VM
   - Edit VM → NIC → Device model → **e1000e**
   - Start VM
   - Windows will recognize it automatically

3. **For VirtIO performance:**
   - Download VirtIO drivers ISO
   - Attach to VM
   - Install drivers from Device Manager

### Nested Virtualization Not Working

Check if enabled:
```bash
# Intel
cat /sys/module/kvm_intel/parameters/nested

# AMD  
cat /sys/module/kvm_amd/parameters/nested
```

Should show `Y` or `1`. If not:
```bash
# The script enables this, but you can manually verify:
cat /etc/modprobe.d/kvm-nested.conf
```

### Libvirt Service Issues

```bash
# Check service status
systemctl status libvirtd

# View logs
sudo journalctl -u libvirtd -n 50

# Restart service
sudo systemctl restart libvirtd
```

## Useful Commands

### VM Management

```bash
# List all VMs
virsh list --all

# Start a VM
virsh start <vm-name>

# Shutdown a VM
virsh shutdown <vm-name>

# Force stop a VM
virsh destroy <vm-name>

# Delete a VM (keeps disk images)
virsh undefine <vm-name>

# Delete a VM and its storage
virsh undefine <vm-name> --remove-all-storage

# Connect to VM console
virsh console <vm-name>
```

### Network Management

```bash
# List networks
virsh net-list --all

# Start a network
virsh net-start default

# Stop a network
virsh net-destroy default

# Enable autostart
virsh net-autostart default

# View network XML config
virsh net-dumpxml default
```

### Storage Management

```bash
# List storage pools
virsh pool-list --all

# List volumes in a pool
virsh vol-list default

# Create a new disk image
qemu-img create -f qcow2 /var/lib/libvirt/images/newdisk.qcow2 20G

# Check image info
qemu-img info /var/lib/libvirt/images/disk.qcow2

# Convert image formats
qemu-img convert -f raw -O qcow2 input.img output.qcow2
```

## Performance Tips

### CPU Pinning

Pin VM CPUs to host cores for better performance:

```xml
<vcpu placement='static'>4</vcpu>
<cputune>
  <vcpupin vcpu='0' cpuset='0'/>
  <vcpupin vcpu='1' cpuset='1'/>
  <vcpupin vcpu='2' cpuset='2'/>
  <vcpupin vcpu='3' cpuset='3'/>
</cputune>
```

### Hugepages

Enable hugepages for VMs with large RAM:

```bash
# Add to /etc/sysctl.d/hugepages.conf
vm.nr_hugepages = 2048

# Apply
sudo sysctl -p /etc/sysctl.d/hugepages.conf
```

### Storage Performance

- Use **VirtIO** drivers for disks
- Use **qcow2** format with cache=writeback
- Consider **raw** format for maximum performance (but no snapshots)

### Network Performance

- Use **VirtIO** network drivers
- Enable **vhost-net** kernel module (enabled by default)
- Consider **SR-IOV** for near-native network performance (advanced)

## Integration with Tailscale

If you're using Tailscale (like the script author), VMs work fine alongside it:

- VMs use the **virbr0** NAT network (192.168.122.0/24)
- Tailscale uses the **tailscale0** interface (100.x.x.x)
- They don't interfere with each other

### Making VMs Accessible via Tailscale

**Option 1: Subnet routing** (expose VM network to Tailscale)
```bash
tailscale up --advertise-routes=192.168.122.0/24
```

**Option 2: Port forwarding** (expose specific services)
```bash
# Forward host port 8080 to VM port 80
sudo iptables -t nat -A PREROUTING -p tcp --dport 8080 -j DNAT --to-destination 192.168.122.100:80
```

**Option 3: Bridge mode** (VMs on physical network - advanced)

## CachyOS / Arch-Specific Notes

### Package Differences from Other Distros

- **`iproute2` instead of `bridge-utils`**: Arch (and CachyOS) deprecated `bridge-utils` in favor of `iproute2` for network bridge management. This script uses `iproute2` which is already included in the base system.

- **`edk2-ovmf` instead of `ovmf`**: The UEFI firmware package name on Arch/CachyOS.

- **No separate `qemu-kvm` package**: Use `qemu-full` which includes all QEMU components.

### UFW Firewall

CachyOS users often use UFW for firewall management. This script automatically detects and configures UFW if it's active. If you're coming from Ubuntu/Debian, the UFW configuration here is more comprehensive because libvirt's default NAT network needs explicit rules on Arch.

## Additional Resources

- [Arch Wiki - QEMU](https://wiki.archlinux.org/title/QEMU)
- [Arch Wiki - Libvirt](https://wiki.archlinux.org/title/Libvirt)
- [Libvirt Documentation](https://libvirt.org/docs.html)
- [QEMU Documentation](https://www.qemu.org/documentation/)
- [Windows 11 Requirements](https://support.microsoft.com/en-us/windows/windows-11-system-requirements)

## Contributing

Found a bug? Have a suggestion? Open an issue or submit a pull request!

## License

MIT License - feel free to use and modify as needed.

## Acknowledgments

- Built for CachyOS but works on any Arch-based distribution
- Tested with UFW firewall integration
- Special thanks to the QEMU, KVM, and libvirt communities

---

**Note**: This script was battle-tested with actual network troubleshooting, including UFW firewall conflicts. The automatic UFW configuration was added after real-world debugging to save others the headache! 🚀
