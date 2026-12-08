#!/bin/sh
# disable-unused.sh - attack-surface reduction candidates for 7.0.14-hardened.
#
# EVERY command below is commented out on purpose. Running this script does
# nothing. Review each line, uncomment only what you really do not use, then
# run it from the ROOT of a Linux kernel source tree (the directory that
# contains scripts/config) and regenerate the config:
#
#     sh disable-unused.sh
#     make olddefconfig
#     diff -u .config.original .config        # inspect what really changed
#
# WARNING 1: this repository's config is a full desktop distro config. Some
#   of these options are selected by other drivers; olddefconfig may turn
#   them back on. Always diff after applying.
# WARNING 2: P4 entries break common desktop features (Flatpak, browser
#   sandboxes, 32-bit apps, hibernation, kdump, ...). Read attack-surface.md
#   section 8 before uncommenting anything from P4.
# WARNING 3: never disable SND, USB, MEDIA or DRM as a whole. Trim them per
#   hardware (lspci/lsusb) instead.
#
# Usage of scripts/config:
#   scripts/config --disable CONFIG_FOO     # sets "is not set"
#   scripts/config --module  CONFIG_FOO     # sets "=m"
#   scripts/config --enable  CONFIG_FOO     # sets "=y"

# ===========================================================================
# P0 - test drivers, fault injection and debug-only features
#      Cost: none unless you use the test tooling.
# ===========================================================================
# scripts/config --disable VIDEO_VIVID
# scripts/config --disable VIDEO_VIM2M
# scripts/config --disable VIDEO_VIMC
# scripts/config --disable VIDEO_VISL
# scripts/config --disable VIDEO_VICODEC
# scripts/config --disable EFI_TEST
# scripts/config --disable BLK_DEV_UBLK            # keep if you use ublk storage
# scripts/config --disable SMB_SERVER              # keep if you share folders over SMB
# scripts/config --disable TEST_BPF
# scripts/config --disable TEST_POWER
# scripts/config --disable NOTIFIER_ERROR_INJECTION
# scripts/config --disable HWPOISON_INJECT
# scripts/config --disable USB_RAW_GADGET
# scripts/config --disable USB_GADGETFS
# scripts/config --disable SND_ALOOP
# scripts/config --disable SND_DUMMY
# scripts/config --disable SND_VIRMIDI
# scripts/config --disable SND_SEQ_DUMMY
# scripts/config --disable SND_SEQ_VIRMIDI
# scripts/config --disable KFENCE                  # debug detector, costs performance
# scripts/config --disable UBSAN                   # debug checks, costs performance

# ===========================================================================
# P1 - legacy or niche protocol families
#      Cost: only apps that speak these protocols stop working.
# ===========================================================================
# scripts/config --disable TIPC
# scripts/config --disable IP_SCTP
# scripts/config --disable RDS
# scripts/config --disable AF_RXRPC
# scripts/config --disable AF_KCM
# scripts/config --disable X25
# scripts/config --disable AX25
# scripts/config --disable NETROM
# scripts/config --disable ROSE
# scripts/config --disable ATM
# scripts/config --disable PHONET
# scripts/config --disable 6LOWPAN
# scripts/config --disable IEEE802154
# scripts/config --disable NFC
# scripts/config --disable HSR
# scripts/config --disable NET_DSA                # keep if you use a managed switch
# scripts/config --disable MPLS
# scripts/config --disable MPTCP
# scripts/config --disable TLS
# scripts/config --disable OPENVSWITCH
# scripts/config --disable VXLAN
# scripts/config --disable GENEVE
# scripts/config --disable L2TP
# scripts/config --disable PPPOE
# scripts/config --disable WIREGUARD               # keep if you use WireGuard VPN

# ===========================================================================
# P2 - hardware/network stacks you may not own
#      Cost: the corresponding hardware or network service stops working.
# ===========================================================================
# scripts/config --disable BT                     # no Bluetooth hardware
# scripts/config --disable CFG80211               # no Wi-Fi
# scripts/config --disable MAC80211               # no Wi-Fi
# scripts/config --disable WLAN                   # no Wi-Fi
# scripts/config --disable CAN                    # no CAN hardware
# scripts/config --disable NFS_FS                 # no NFS client
# scripts/config --disable NFSD                   # no NFS server
# scripts/config --disable SUNRPC                 # no NFS/RPC
# scripts/config --disable CIFS                   # no SMB client
# scripts/config --disable 9P_FS                  # no 9p (virtio-9p / WSL)
# scripts/config --disable NET_9P                 # no 9p transport
# scripts/config --disable CUSE                   # no CUSE
# scripts/config --disable FUSE_FS                # CAREFUL: AppImage, gvfs, ntfs-3g, Flatpak

# ===========================================================================
# P3 - hypervisors/virtualization you do not use
#      Cost: you can no longer run as guest/host of that platform.
# ===========================================================================
# scripts/config --disable XEN                    # not using Xen
# scripts/config --disable XEN_DOM0               # not a Xen dom0
# scripts/config --disable HYPERV                 # not a Hyper-V guest
# scripts/config --disable HYPERV_VMBUS
# scripts/config --disable VMWARE_BALLOON         # not a VMware guest
# scripts/config --disable VMWARE_PVSCSI
# scripts/config --disable VMWARE_VMCI
# scripts/config --disable VMWARE_VMCI_VSOCKETS
# scripts/config --disable VBOXGUEST              # not a VirtualBox guest
# scripts/config --disable VBOXSF_FS
# scripts/config --disable ACRN_GUEST
# scripts/config --disable ACRN_HSM
# scripts/config --disable KVM                    # do not run VMs on this host
# scripts/config --disable KVM_INTEL
# scripts/config --disable KVM_AMD
# scripts/config --disable SEV_GUEST
# scripts/config --disable TDX_GUEST_DRIVER
# scripts/config --disable X86_SGX
# scripts/config --disable X86_SGX_KVM
# scripts/config --disable INTEL_TDX_HOST
# scripts/config --disable USB_GADGET             # not a USB peripheral device
# NOTE: keep VIRTIO_* if this kernel runs inside QEMU/KVM.

# ===========================================================================
# P4 - high CVE history, but real functional cost. Read before enabling.
# ===========================================================================
# scripts/config --disable KEXEC                  # no kdump, no kexec fast reboot
# scripts/config --disable KEXEC_FILE
# scripts/config --disable KEXEC_JUMP
# scripts/config --disable KEXEC_HANDOVER
# scripts/config --disable IO_URING               # apps using io_uring break
# scripts/config --disable USER_NS                # BREAKS Flatpak, browser sandboxes, rootless containers
# scripts/config --disable BPF_SYSCALL            # BREAKS systemd/BPF tooling (unpriv BPF is already off)
# scripts/config --disable N_GSM
# scripts/config --disable HIBERNATION            # no hibernation
# scripts/config --disable IA32_EMULATION         # no 32-bit binaries
# scripts/config --disable COMPAT
# scripts/config --disable MODIFY_LDT_SYSCALL     # breaks Wine/dosemu/legacy apps
# scripts/config --disable USERFAULTFD
# scripts/config --disable CHECKPOINT_RESTORE     # breaks CRIU
# scripts/config --disable KSM
# scripts/config --disable MEM_SOFT_DIRTY
# scripts/config --disable AIO
# scripts/config --disable PROC_KCORE
# scripts/config --disable DEVMEM
# scripts/config --disable DEVPORT
# scripts/config --disable MAGIC_SYSRQ
# scripts/config --disable X86_MSR
# scripts/config --disable X86_CPUID
# scripts/config --disable KGDB
# scripts/config --disable KPROBES
# scripts/config --disable UPROBES
# scripts/config --disable FTRACE
# scripts/config --disable KALLSYMS_ALL
# scripts/config --disable DEBUG_FS
# scripts/config --disable DEBUG_INFO
# scripts/config --disable GDB_SCRIPTS
# scripts/config --disable STAGING
# scripts/config --disable STAGING_MEDIA
# scripts/config --disable BINFMT_MISC
# scripts/config --disable X86_IOPL_IOPERM

# ===========================================================================
# Non-disable hardening follow-ups (uncomment deliberately):
# ===========================================================================
# scripts/config --enable MODULE_SIG_FORCE         # breaks unsigned DKMS modules (e.g. GPU)
