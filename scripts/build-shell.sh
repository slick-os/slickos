#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK_DIR="$ROOT_DIR/work"
STAGE0_DIR="$WORK_DIR/stage0"
ROOTFS_DIR="$WORK_DIR/rootfs"
OUT_DIR="$ROOT_DIR/out"
SHELL_DIR="$ROOT_DIR/slick-shell"
INSTALLER_GUI_DIR="$ROOT_DIR/slick-install-gui"
SETTINGS_DIR="$ROOT_DIR/slick-settings"
FILES_DIR="$ROOT_DIR/slick-files"
STORE_DIR="$ROOT_DIR/slick-store"
NOTIFY_DIR="$ROOT_DIR/slick-notify"
SHOT_DIR="$ROOT_DIR/slick-shot"
IDLE_DIR="$ROOT_DIR/slick-idle"
MEDIA_DIR="$ROOT_DIR/slick-media"
THEME_DIR="$ROOT_DIR/slick-theme"

if [[ $EUID -ne 0 ]]; then
  echo "Error: build-shell.sh must be run as root (for chroot). Use: sudo $0" >&2
  exit 1
fi

if [[ ! -f "$STAGE0_DIR/.ready" ]]; then
  "$ROOT_DIR/scripts/stage0.sh"
fi

mkdir -p "$OUT_DIR" "$ROOTFS_DIR/usr/bin" "$STAGE0_DIR/build/slick-shell" "$STAGE0_DIR/build/slick-install-gui" "$STAGE0_DIR/build/slick-settings" "$STAGE0_DIR/build/slick-files" "$STAGE0_DIR/build/slick-store" "$STAGE0_DIR/build/slick-notify" "$STAGE0_DIR/build/slick-shot" "$STAGE0_DIR/build/slick-idle" "$STAGE0_DIR/build/slick-media" "$STAGE0_DIR/build/slick-theme" "$STAGE0_DIR/build/out"
cp /etc/resolv.conf "$STAGE0_DIR/etc/resolv.conf"

cleanup() {
  for mp in build/out build/slick-theme build/slick-media build/slick-idle build/slick-shot build/slick-notify build/slick-store build/slick-files build/slick-settings build/slick-install-gui build/slick-shell dev/pts dev proc sys; do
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
mount --bind "$SHELL_DIR" "$STAGE0_DIR/build/slick-shell"
mount --bind "$INSTALLER_GUI_DIR" "$STAGE0_DIR/build/slick-install-gui"
mount --bind "$SETTINGS_DIR" "$STAGE0_DIR/build/slick-settings"
mount --bind "$FILES_DIR" "$STAGE0_DIR/build/slick-files"
mount --bind "$STORE_DIR" "$STAGE0_DIR/build/slick-store"
mount --bind "$NOTIFY_DIR" "$STAGE0_DIR/build/slick-notify"
mount --bind "$SHOT_DIR" "$STAGE0_DIR/build/slick-shot"
mount --bind "$IDLE_DIR" "$STAGE0_DIR/build/slick-idle"
mount --bind "$MEDIA_DIR" "$STAGE0_DIR/build/slick-media"
mount --bind "$THEME_DIR" "$STAGE0_DIR/build/slick-theme"
mount --bind "$OUT_DIR" "$STAGE0_DIR/build/out"

echo "Building slick-shell, slick-install-gui, slick-settings, slick-files, and slick-store (Rust + GTK4) in Arch glibc chroot..."
chroot "$STAGE0_DIR" /usr/bin/env -i \
  PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
  HOME=/root \
  /bin/sh -eu -c '
    cd /build/slick-shell
    cargo build --release
    cp target/release/slick-shell /build/out/slick-shell
    chmod 755 /build/out/slick-shell
    cp target/release/slick-lock /build/out/slick-lock
    chmod 755 /build/out/slick-lock
    gcc -O2 src/check_pw.c -lcrypt -o /build/out/slick-check-pw
    chmod 755 /build/out/slick-check-pw

    cd /build/slick-install-gui
    cargo build --release
    cp target/release/slick-install-gui /build/out/slick-install-gui
    chmod 755 /build/out/slick-install-gui

    cd /build/slick-settings
    cargo build --release
    cp target/release/slick-settings /build/out/slick-settings
    chmod 755 /build/out/slick-settings

    cd /build/slick-files
    cargo build --release
    cp target/release/slick-files /build/out/slick-files
    chmod 755 /build/out/slick-files
    cp target/release/slick-portal /build/out/slick-portal
    chmod 755 /build/out/slick-portal

    cd /build/slick-store
    cargo build --release
    cp target/release/slick-store /build/out/slick-store
    chmod 755 /build/out/slick-store

    cd /build/slick-notify
    cargo build --release
    cp target/release/slick-notify /build/out/slick-notify
    chmod 755 /build/out/slick-notify

    cd /build/slick-shot
    cargo build --release
    cp target/release/slick-shot /build/out/slick-shot
    chmod 755 /build/out/slick-shot

    cd /build/slick-idle
    cargo build --release
    cp target/release/slick-idle /build/out/slick-idle
    chmod 755 /build/out/slick-idle

    cd /build/slick-media
    cargo build --release
    cp target/release/slick-media /build/out/slick-media
    chmod 755 /build/out/slick-media
  '

cp "$OUT_DIR/slick-shell" "$ROOTFS_DIR/usr/bin/slick-shell"
chmod 755 "$ROOTFS_DIR/usr/bin/slick-shell"
cp "$OUT_DIR/slick-lock" "$ROOTFS_DIR/usr/bin/slick-lock"
chmod 755 "$ROOTFS_DIR/usr/bin/slick-lock"
cp "$OUT_DIR/slick-check-pw" "$ROOTFS_DIR/usr/bin/slick-check-pw"
chmod 755 "$ROOTFS_DIR/usr/bin/slick-check-pw"
cp "$OUT_DIR/slick-install-gui" "$ROOTFS_DIR/usr/bin/slick-install-gui"
chmod 755 "$ROOTFS_DIR/usr/bin/slick-install-gui"
cp "$OUT_DIR/slick-settings" "$ROOTFS_DIR/usr/bin/slick-settings"
chmod 755 "$ROOTFS_DIR/usr/bin/slick-settings"
cp "$OUT_DIR/slick-files" "$ROOTFS_DIR/usr/bin/slick-files"
chmod 755 "$ROOTFS_DIR/usr/bin/slick-files"
cp "$OUT_DIR/slick-portal" "$ROOTFS_DIR/usr/bin/slick-portal"
chmod 755 "$ROOTFS_DIR/usr/bin/slick-portal"
cp "$OUT_DIR/slick-store" "$ROOTFS_DIR/usr/bin/slick-store"
chmod 755 "$ROOTFS_DIR/usr/bin/slick-store"
cp "$OUT_DIR/slick-notify" "$ROOTFS_DIR/usr/bin/slick-notify"
chmod 755 "$ROOTFS_DIR/usr/bin/slick-notify"
cp "$OUT_DIR/slick-shot" "$ROOTFS_DIR/usr/bin/slick-shot"
chmod 755 "$ROOTFS_DIR/usr/bin/slick-shot"
cp "$OUT_DIR/slick-idle" "$ROOTFS_DIR/usr/bin/slick-idle"
chmod 755 "$ROOTFS_DIR/usr/bin/slick-idle"
cp "$OUT_DIR/slick-media" "$ROOTFS_DIR/usr/bin/slick-media"
chmod 755 "$ROOTFS_DIR/usr/bin/slick-media"
echo "GTK4 apps built at $OUT_DIR"
