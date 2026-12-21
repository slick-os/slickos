#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
STAGE0_DIR="$ROOT_DIR/work/stage0"
SOURCES_DIR="$ROOT_DIR/work/sources"

if [[ $EUID -ne 0 ]]; then
  echo "Error: stage0.sh must be run as root (for chroot). Use: sudo $0" >&2
  exit 1
fi

if [[ -f "$STAGE0_DIR/.ready" && "${1:-}" != "--clean" ]]; then
  echo "stage0 is already ready at $STAGE0_DIR (use --clean to rebuild)."
  exit 0
fi

if [[ "${1:-}" == "--clean" ]]; then
  echo "Cleaning $STAGE0_DIR..."
  rm -rf "$STAGE0_DIR"
fi

mkdir -p "$STAGE0_DIR" "$SOURCES_DIR"

TARBALL_NAME="archlinux-bootstrap-x86_64.tar.zst"
BASE_URL="https://geo.mirror.pkgbuild.com/iso/latest/$TARBALL_NAME"

if [[ ! -f "$SOURCES_DIR/$TARBALL_NAME" ]]; then
  echo "Downloading $TARBALL_NAME..."
  curl -fL "$BASE_URL" -o "$SOURCES_DIR/$TARBALL_NAME"
fi

echo "Extracting $TARBALL_NAME into $STAGE0_DIR..."
tar --zstd -xf "$SOURCES_DIR/$TARBALL_NAME" --strip-components=1 -C "$STAGE0_DIR"

cp -L /etc/resolv.conf "$STAGE0_DIR/etc/resolv.conf"
echo 'Server = https://geo.mirror.pkgbuild.com/$repo/os/$arch' > "$STAGE0_DIR/etc/pacman.d/mirrorlist"

cleanup() {
  for mp in dev/pts dev proc sys; do
    if mountpoint -q "$STAGE0_DIR/$mp"; then
      umount -lf "$STAGE0_DIR/$mp" || true
    fi
  done
}
trap cleanup EXIT

mount --bind /dev "$STAGE0_DIR/dev"
mount --bind /dev/pts "$STAGE0_DIR/dev/pts"
mount -t proc proc "$STAGE0_DIR/proc"
mount -t sysfs sysfs "$STAGE0_DIR/sys"

echo "Installing Arch glibc build toolchain inside stage0..."
chroot "$STAGE0_DIR" /usr/bin/env -i PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin HOME=/root /bin/sh -eu -c '
  sed -i "s/^CheckSpace/#CheckSpace/" /etc/pacman.conf
  sed -i "s/^#DisableSandbox/DisableSandbox/" /etc/pacman.conf
  pacman-key --init
  pacman-key --populate archlinux
  pacman -Syu --noconfirm
  pacman -S --noconfirm --needed \
    base-devel bc bison flex elfutils linux-headers ncurses openssl perl zstd \
    rust pkgconf glib2-devel gtk4 gtk4-layer-shell cairo pango wayland pixman libdrm mesa \
    libxkbcommon libinput glm
'

touch "$STAGE0_DIR/.ready"
echo "stage0 (Arch glibc) ready at $STAGE0_DIR"
