#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK_DIR="$ROOT_DIR/work"
STAGE0_DIR="$WORK_DIR/stage0"
ROOTFS_DIR="$WORK_DIR/rootfs"
OUT_DIR="$ROOT_DIR/out"
DECOR_DIR="$ROOT_DIR/slick-decor"

if [[ $EUID -ne 0 ]]; then
  echo "Error: build-decor.sh must be run as root (for chroot). Use: sudo $0" >&2
  exit 1
fi

if [[ ! -f "$STAGE0_DIR/.ready" ]]; then
  "$ROOT_DIR/scripts/stage0.sh"
fi

if [[ ! -f "$ROOTFS_DIR/usr/lib/pkgconfig/wayfire.pc" ]]; then
  echo "Error: wayfire headers not found in $ROOTFS_DIR. Run: sudo ./scripts/build-iso.sh first." >&2
  exit 1
fi

mkdir -p "$OUT_DIR" "$ROOTFS_DIR/usr/lib/wayfire" "$ROOTFS_DIR/usr/share/wayfire/metadata" \
  "$STAGE0_DIR/build/slick-decor" "$STAGE0_DIR/build/rootfs" "$STAGE0_DIR/build/out"
cp /etc/resolv.conf "$STAGE0_DIR/etc/resolv.conf"

cleanup() {
  for mp in build/out build/rootfs build/slick-decor dev/pts dev proc sys; do
    if mountpoint -q "$STAGE0_DIR/$mp"; then
      umount -lf "$STAGE0_DIR/$mp" || true
    fi
  done
}
trap cleanup EXIT

mount --bind /dev "$STAGE0_DIR/dev"
mount --make-rslave "$STAGE0_DIR/dev"
mount --bind /dev/pts "$STAGE0_DIR/dev/pts"
mount --make-rslave "$STAGE0_DIR/dev/pts"
mount -t proc proc "$STAGE0_DIR/proc"
mount -t sysfs sysfs "$STAGE0_DIR/sys"
mount --bind "$DECOR_DIR" "$STAGE0_DIR/build/slick-decor"
mount --bind "$ROOTFS_DIR" "$STAGE0_DIR/build/rootfs"
mount --bind "$OUT_DIR" "$STAGE0_DIR/build/out"

echo "Building slick-decor Wayfire plugin in Arch glibc chroot..."
chroot "$STAGE0_DIR" /usr/bin/env -i \
  PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
  HOME=/root \
  /bin/sh -eu -c '
    PKG_CONFIG_PATH=/build/rootfs/usr/lib/pkgconfig:/usr/lib/pkgconfig
    export PKG_CONFIG_PATH
    g++ -std=c++17 -O2 -shared -fPIC \
      -isystem /build/rootfs/usr/include \
      -isystem /build/rootfs/usr/include/wlroots-0.20 \
      $(pkg-config --cflags cairo pangocairo wayland-server pixman-1 libdrm xkbcommon libinput) \
      /build/slick-decor/src/slick-decor.cpp \
      -o /build/out/libslick-decor.so \
      $(pkg-config --libs cairo pangocairo gobject-2.0)
    chmod 755 /build/out/libslick-decor.so
  '

cp "$OUT_DIR/libslick-decor.so" "$ROOTFS_DIR/usr/lib/wayfire/libslick-decor.so"
cp "$DECOR_DIR/metadata/slick-decor.xml" "$ROOTFS_DIR/usr/share/wayfire/metadata/slick-decor.xml"
echo "slick-decor built at $OUT_DIR/libslick-decor.so"
