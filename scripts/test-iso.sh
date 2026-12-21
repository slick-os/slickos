#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MODE="iso"
CLEAN_DISK=0
ISO_PATH="$ROOT_DIR/out/slickos.iso"
DISK_PATH="${SLICK_DISK:-${XDG_CACHE_HOME:-$HOME/.cache}/slickos/disk.qcow2}"

for arg in "$@"; do
  case "$arg" in
    --disk) MODE="iso+disk" ;;
    --clean-disk) MODE="iso+disk"; CLEAN_DISK=1 ;;
    --boot-disk) MODE="disk" ;;
    *) ISO_PATH="$arg" ;;
  esac
done

OVMF_CODE="/usr/share/edk2/x64/OVMF_CODE.4m.fd"
QEMU_ARGS=(
  -m 2048
  -smp 4
  -device virtio-vga-gl
  -display gtk,gl=on
  -usb
  -device usb-tablet
  -audiodev pipewire,id=snd0
  -device intel-hda
  -device hda-duplex,audiodev=snd0
  -netdev user,id=net0
  -device virtio-net-pci,netdev=net0
)

if [[ "$MODE" == "iso" || "$MODE" == "iso+disk" ]]; then
  if [[ ! -f "$ISO_PATH" ]]; then
    echo "Error: ISO not found at $ISO_PATH. Run ./scripts/build-iso.sh first." >&2
    exit 1
  fi
  QEMU_ARGS+=(-drive "id=cd0,if=none,file=$ISO_PATH,media=cdrom,readonly=on" -device "ide-cd,drive=cd0,bootindex=1")
fi

if [[ "$MODE" == "iso+disk" || "$MODE" == "disk" ]]; then
  if [[ "$CLEAN_DISK" -eq 1 && -f "$DISK_PATH" ]]; then
    echo "Removing old virtual disk $DISK_PATH..."
    rm -f "$DISK_PATH"
  fi
  if [[ ! -f "$DISK_PATH" ]]; then
    mkdir -p "$(dirname "$DISK_PATH")"
    qemu-img create -f qcow2 "$DISK_PATH" 10G
  fi
  DISK_BOOTIDX=2
  [[ "$MODE" == "disk" ]] && DISK_BOOTIDX=1
  QEMU_ARGS+=(-drive "id=hd0,if=none,file=$DISK_PATH,format=qcow2" -device "virtio-blk-pci,drive=hd0,bootindex=$DISK_BOOTIDX")
fi

if [[ -r /dev/kvm && -w /dev/kvm ]]; then
  QEMU_ARGS+=(-enable-kvm -cpu host)
fi

if [[ -f "$OVMF_CODE" ]]; then
  QEMU_ARGS+=(-drive "if=pflash,format=raw,readonly=on,file=$OVMF_CODE")
fi

echo "Booting $ISO_PATH in QEMU..."
exec qemu-system-x86_64 "${QEMU_ARGS[@]}"
