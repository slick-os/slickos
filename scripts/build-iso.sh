#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK_DIR="$ROOT_DIR/work"
ROOTFS_DIR="$WORK_DIR/rootfs"
BOOT_DIR="$WORK_DIR/boot"
INITRAMFS_DIR="$WORK_DIR/initramfs"
ISO_DIR="$WORK_DIR/iso"
OUT_DIR="$ROOT_DIR/out"
ISO_PATH="$OUT_DIR/slickos.iso"

if [[ ! -f "$BOOT_DIR/vmlinuz" || ! -x "$ROOTFS_DIR/bin/busybox" ]]; then
  echo "Error: missing kernel or busybox. Run: sudo ./scripts/build-base.sh" >&2
  exit 1
fi

rm -rf "$ISO_DIR" "$INITRAMFS_DIR"
mkdir -p "$ISO_DIR/boot/limine" "$ISO_DIR/EFI/BOOT" "$OUT_DIR"

# Sync runtime configs into rootfs
mkdir -p \
  "$ROOTFS_DIR/etc/systemd/system/multi-user.target.wants" \
  "$ROOTFS_DIR/etc/systemd/system/getty@tty1.service.d" \
  "$ROOTFS_DIR/etc/systemd/scripts" \
  "$ROOTFS_DIR/etc/profile.d" \
  "$ROOTFS_DIR/etc/yoink" \
  "$ROOTFS_DIR/usr/bin" \
  "$ROOTFS_DIR/var/log"

cp "$ROOT_DIR/configs/systemd/"*.service "$ROOTFS_DIR/etc/systemd/system/"
cp "$ROOT_DIR/configs/systemd/getty@tty1.service.d/autologin.conf" "$ROOTFS_DIR/etc/systemd/system/getty@tty1.service.d/autologin.conf"
cp "$ROOT_DIR/configs/systemd/scripts/net.sh" "$ROOTFS_DIR/etc/systemd/scripts/net.sh"
chmod 755 "$ROOTFS_DIR/etc/systemd/scripts/net.sh"

mkdir -p "$ROOTFS_DIR/etc/systemd/logind.conf.d"
cat > "$ROOTFS_DIR/etc/systemd/logind.conf.d/slick-lid.conf" <<'EOF'
[Login]
HandleLidSwitch=suspend
HandleLidSwitchExternalPower=suspend
HandleLidSwitchDocked=ignore
LidSwitchIgnoreInhibited=no
EOF

ln -sf /usr/lib/systemd/system/multi-user.target "$ROOTFS_DIR/etc/systemd/system/default.target"
for svc in slick-net.service iwd.service bluetooth.service; do
  ln -sf "/etc/systemd/system/$svc" "$ROOTFS_DIR/etc/systemd/system/multi-user.target.wants/$svc"
done
ln -sf /usr/lib/systemd/system/dbus-broker.service "$ROOTFS_DIR/etc/systemd/system/multi-user.target.wants/dbus-broker.service"
ln -sf /usr/lib/systemd/system/getty@.service "$ROOTFS_DIR/etc/systemd/system/multi-user.target.wants/getty@tty1.service"

: > "$ROOTFS_DIR/etc/machine-id"
printf 'slickos\n' > "$ROOTFS_DIR/etc/hostname"
cat > "$ROOTFS_DIR/etc/shells" <<'EOF'
/bin/sh
/bin/bash
/usr/bin/sh
/usr/bin/bash
EOF

cp "$ROOT_DIR/configs/systemd/slick-profile.sh" "$ROOTFS_DIR/etc/profile.d/slickos.sh"
chmod 644 "$ROOTFS_DIR/etc/profile.d/slickos.sh"
cat > "$ROOTFS_DIR/etc/profile" <<'EOF'
for p in /etc/profile.d/*.sh; do
  [ -r "$p" ] && . "$p"
done
EOF

cp "$ROOT_DIR/configs/udhcpc.script" "$ROOTFS_DIR/etc/udhcpc.script"
chmod 755 "$ROOTFS_DIR/etc/udhcpc.script"

mkdir -p "$ROOTFS_DIR/usr/share/slickos/wallpapers/thumbs" "$ROOTFS_DIR/etc/xdg/fastfetch"
cp "$ROOT_DIR/configs/fastfetch/logo.txt" "$ROOTFS_DIR/usr/share/slickos/logo.txt"
cp "$ROOT_DIR/configs/wallpaper.png" "$ROOTFS_DIR/usr/share/slickos/wallpaper.png"
cp "$ROOT_DIR/configs/wallpapers/"*.png "$ROOTFS_DIR/usr/share/slickos/wallpapers/"
cp "$ROOT_DIR/configs/wallpapers/thumbs/"*.png "$ROOTFS_DIR/usr/share/slickos/wallpapers/thumbs/"
cp "$ROOT_DIR/configs/fastfetch/config.jsonc" "$ROOTFS_DIR/etc/xdg/fastfetch/config.jsonc"

cat > "$ROOTFS_DIR/etc/os-release" <<'EOF'
NAME="SlickOS"
PRETTY_NAME="SlickOS"
ID=slickos
VERSION_ID="0.1"
HOME_URL="https://slickos.org"
EOF

cp "$ROOT_DIR/configs/doas.conf" "$ROOTFS_DIR/etc/doas.conf"
chmod 600 "$ROOTFS_DIR/etc/doas.conf"

cat > "$ROOTFS_DIR/etc/passwd" <<'EOF'
root:x:0:0:root:/root:/bin/sh
dbus:x:81:81:D-Bus:/run/dbus:/sbin/nologin
slick:x:1000:1000:SlickOS User:/home/slick:/bin/sh
EOF

cat > "$ROOTFS_DIR/etc/group" <<'EOF'
root:x:0:root
wheel:x:10:slick
audio:x:18:slick
video:x:27:slick
dbus:x:81:
input:x:97:slick
slick:x:1000:
EOF

cat > "$ROOTFS_DIR/etc/shadow" <<'EOF'
root::19000:0:99999:7:::
slick::19000:0:99999:7:::
EOF
chmod 600 "$ROOTFS_DIR/etc/shadow"

mkdir -p "$ROOTFS_DIR/home/slick/.config/foot" "$ROOTFS_DIR/home/slick/.config/slickos"
cp "$ROOT_DIR/configs/wayfire.ini" "$ROOTFS_DIR/home/slick/.config/wayfire.ini"
cp "$ROOT_DIR/configs/foot.ini" "$ROOTFS_DIR/home/slick/.config/foot/foot.ini"
printf 'dark\n' > "$ROOTFS_DIR/home/slick/.config/slickos/theme"
cat > "$ROOTFS_DIR/home/slick/.config/foot/theme.ini" <<'EOF'
[main]
initial-color-theme=dark
EOF
mkdir -p "$ROOTFS_DIR/home/slick/Desktop" \
  "$ROOTFS_DIR/home/slick/Downloads" \
  "$ROOTFS_DIR/home/slick/Templates" \
  "$ROOTFS_DIR/home/slick/Public" \
  "$ROOTFS_DIR/home/slick/Documents" \
  "$ROOTFS_DIR/home/slick/Music" \
  "$ROOTFS_DIR/home/slick/Pictures" \
  "$ROOTFS_DIR/home/slick/Videos" \
  "$ROOTFS_DIR/home/slick/Projects"
cat > "$ROOTFS_DIR/home/slick/.config/user-dirs.dirs" <<'EOF'
XDG_DESKTOP_DIR="$HOME/Desktop"
XDG_DOWNLOAD_DIR="$HOME/Downloads"
XDG_TEMPLATES_DIR="$HOME/Templates"
XDG_PUBLICSHARE_DIR="$HOME/Public"
XDG_DOCUMENTS_DIR="$HOME/Documents"
XDG_MUSIC_DIR="$HOME/Music"
XDG_PICTURES_DIR="$HOME/Pictures"
XDG_VIDEOS_DIR="$HOME/Videos"
XDG_PROJECTS_DIR="$HOME/Projects"
EOF
chown -R 1000:1000 "$ROOTFS_DIR/home/slick"
chmod 700 "$ROOTFS_DIR/home/slick"

cat > "$ROOTFS_DIR/usr/bin/slick-flathub-init" <<'EOF'
#!/bin/sh
set -eu
if ! command -v flatpak >/dev/null 2>&1; then
  echo "flatpak is not installed yet (install via: sudo yoink install flatpak)" >&2
  exit 1
fi
flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
EOF
chmod 755 "$ROOTFS_DIR/usr/bin/slick-flathub-init"
mkdir -p "$ROOTFS_DIR/var/lib/flatpak/exports/share/applications"

YOINK_BIN="$ROOT_DIR/yoink/target/release/yoink"
if [[ -f "$YOINK_BIN" ]]; then
  cp "$YOINK_BIN" "$ROOTFS_DIR/usr/bin/yoink"
  chmod 755 "$ROOTFS_DIR/usr/bin/yoink"
  cat > "$ROOTFS_DIR/etc/yoink/repo.conf" <<'EOF'
# SlickOS default package repository
https://repo.slickos.org/repo.json
EOF

  echo "Syncing yoink repository and installing base packages into rootfs..."
  mkdir -p "$ROOTFS_DIR/var/lib/yoink"
  curl -fsSL "https://repo.slickos.org/repo.json?t=$(date +%s)" -o "$ROOTFS_DIR/var/lib/yoink/repo.json"
  for pkg in glibc gcc-libs libcap libxcrypt libglvnd lcms2 libtiff libthai brotli lzo lm-sensors spirv-tools systemd-libs libunwind libgudev readline xz bzip2 lz4 libseccomp util-linux-libs libintl opendoas ca-certificates tzdata openssl curl git bash dbus file fastfetch xkeyboard-config noto-fonts-emoji adwaita-icon-theme librsvg wayfire foot swaybg wl-clipboard ncurses nano htop libjpeg-turbo gtk4 gtk4-layer-shell alsa-lib alsa-utils lua pipewire wireplumber xdg-desktop-portal xdg-desktop-portal-wlr e2fsprogs btrfs-progs dosfstools efivar efibootmgr grub linux-firmware-wireless linux-firmware-gpu wireless-regdb sof-firmware iwd bluez systemd; do
    "$YOINK_BIN" --yes --root "$ROOTFS_DIR" --out-dir "$OUT_DIR/pkgs" --work-dir "$WORK_DIR/yoink" install --force "$pkg"
  done
  ln -sfn /lib/firmware "$ROOTFS_DIR/usr/lib/firmware"
  if [[ -x "$ROOTFS_DIR/usr/bin/gdk-pixbuf-query-loaders" ]]; then
    chroot "$ROOTFS_DIR" /usr/bin/gdk-pixbuf-query-loaders --update-cache || true
  fi
  mkdir -p "$ROOTFS_DIR/etc/iwd"
  cat > "$ROOTFS_DIR/etc/iwd/main.conf" <<'EOF'
[General]
EnableNetworkConfiguration=true

[Network]
NameResolvingService=resolvconf
EOF
  cat > "$ROOTFS_DIR/usr/bin/resolvconf" <<'EOF'
#!/bin/sh
# Minimal resolvconf shim for iwd when systemd-resolved is not used
case "$1" in
  -a)
    tmp="/etc/resolv.conf.tmp.$$"
    grep -E '^(nameserver|search|domain) ' > "$tmp" 2>/dev/null || true
    if [ -s "$tmp" ]; then
      mv "$tmp" /etc/resolv.conf
    else
      rm -f "$tmp"
    fi
    ;;
  -d)
    ;;
esac
exit 0
EOF
  chmod 755 "$ROOTFS_DIR/usr/bin/resolvconf"
  ln -sf /usr/bin/resolvconf "$ROOTFS_DIR/usr/sbin/resolvconf"
  mkdir -p "$ROOTFS_DIR/etc/systemd/user/sockets.target.wants" "$ROOTFS_DIR/etc/systemd/user/pipewire.service.wants" "$ROOTFS_DIR/usr/share/xdg-desktop-portal/portals" "$ROOTFS_DIR/usr/share/dbus-1/services"
  ln -sf /usr/lib/systemd/user/pipewire.socket "$ROOTFS_DIR/etc/systemd/user/sockets.target.wants/pipewire.socket"
  ln -sf /usr/lib/systemd/user/pipewire-pulse.socket "$ROOTFS_DIR/etc/systemd/user/sockets.target.wants/pipewire-pulse.socket"
  ln -sf /usr/lib/systemd/user/wireplumber.service "$ROOTFS_DIR/etc/systemd/user/pipewire.service.wants/wireplumber.service"
  cat > "$ROOTFS_DIR/usr/share/xdg-desktop-portal/portals/slick.portal" <<'PORTALEOF'
[portal]
DBusName=org.freedesktop.impl.portal.desktop.slick
Interfaces=org.freedesktop.impl.portal.FileChooser;
UseIn=wayfire;
PORTALEOF
  cat > "$ROOTFS_DIR/usr/share/dbus-1/services/org.freedesktop.impl.portal.desktop.slick.service" <<'SERVICEEOF'
[D-BUS Service]
Name=org.freedesktop.impl.portal.desktop.slick
Exec=/usr/bin/slick-portal
SERVICEEOF
  cat > "$ROOTFS_DIR/usr/share/xdg-desktop-portal/wayfire-portals.conf" <<'PORTALEOF'
[preferred]
default=slick;wlr
org.freedesktop.impl.portal.ScreenCast=wlr
org.freedesktop.impl.portal.Screenshot=wlr
org.freedesktop.impl.portal.FileChooser=slick
PORTALEOF
  rm -f "$ROOTFS_DIR/etc/systemd/system/dbus.socket" "$ROOTFS_DIR/etc/systemd/system/dbus.service"
  rm -rf "$ROOTFS_DIR/etc/dinit.d" "$ROOTFS_DIR/sbin/dinit" "$ROOTFS_DIR/usr/bin/dinit" "$ROOTFS_DIR/usr/bin/dinitctl"
  mkdir -p "$ROOTFS_DIR/lib64"
  ln -sf /usr/lib/ld-linux-x86-64.so.2 "$ROOTFS_DIR/lib64/ld-linux-x86-64.so.2"
else
  echo "Warning: static yoink binary not found at $YOINK_BIN (skipping)." >&2
fi

if [[ -f "$OUT_DIR/slick-shell" ]]; then
  cp "$OUT_DIR/slick-shell" "$ROOTFS_DIR/usr/bin/slick-shell"
  chmod 755 "$ROOTFS_DIR/usr/bin/slick-shell"
fi

if [[ -f "$OUT_DIR/slick-lock" ]]; then
  cp "$OUT_DIR/slick-lock" "$ROOTFS_DIR/usr/bin/slick-lock"
  chmod 755 "$ROOTFS_DIR/usr/bin/slick-lock"
fi

if [[ -f "$OUT_DIR/slick-check-pw" ]]; then
  cp "$OUT_DIR/slick-check-pw" "$ROOTFS_DIR/usr/bin/slick-check-pw"
  chmod 755 "$ROOTFS_DIR/usr/bin/slick-check-pw"
fi

if [[ -f "$OUT_DIR/slick-install-gui" ]]; then
  cp "$OUT_DIR/slick-install-gui" "$ROOTFS_DIR/usr/bin/slick-install-gui"
  chmod 755 "$ROOTFS_DIR/usr/bin/slick-install-gui"
fi

if [[ -f "$OUT_DIR/slick-settings" ]]; then
  cp "$OUT_DIR/slick-settings" "$ROOTFS_DIR/usr/bin/slick-settings"
  chmod 755 "$ROOTFS_DIR/usr/bin/slick-settings"
fi

if [[ -f "$OUT_DIR/slick-files" ]]; then
  cp "$OUT_DIR/slick-files" "$ROOTFS_DIR/usr/bin/slick-files"
  chmod 755 "$ROOTFS_DIR/usr/bin/slick-files"
fi

if [[ -f "$OUT_DIR/slick-portal" ]]; then
  cp "$OUT_DIR/slick-portal" "$ROOTFS_DIR/usr/bin/slick-portal"
  chmod 755 "$ROOTFS_DIR/usr/bin/slick-portal"
fi

if [[ -f "$OUT_DIR/slick-store" ]]; then
  cp "$OUT_DIR/slick-store" "$ROOTFS_DIR/usr/bin/slick-store"
  chmod 755 "$ROOTFS_DIR/usr/bin/slick-store"
fi

if [[ -f "$OUT_DIR/slick-notify" ]]; then
  cp "$OUT_DIR/slick-notify" "$ROOTFS_DIR/usr/bin/slick-notify"
  chmod 755 "$ROOTFS_DIR/usr/bin/slick-notify"
fi

if [[ -f "$OUT_DIR/slick-shot" ]]; then
  cp "$OUT_DIR/slick-shot" "$ROOTFS_DIR/usr/bin/slick-shot"
  chmod 755 "$ROOTFS_DIR/usr/bin/slick-shot"
fi

if [[ -f "$OUT_DIR/slick-idle" ]]; then
  cp "$OUT_DIR/slick-idle" "$ROOTFS_DIR/usr/bin/slick-idle"
  chmod 755 "$ROOTFS_DIR/usr/bin/slick-idle"
fi

if [[ -f "$OUT_DIR/slick-media" ]]; then
  cp "$OUT_DIR/slick-media" "$ROOTFS_DIR/usr/bin/slick-media"
  chmod 755 "$ROOTFS_DIR/usr/bin/slick-media"
fi

if [[ -d "$ROOT_DIR/slick-theme/themes" ]]; then
  mkdir -p "$ROOTFS_DIR/usr/share/slickos/themes"
  cp "$ROOT_DIR/slick-theme/themes/"*.css "$ROOTFS_DIR/usr/share/slickos/themes/"
fi

if [[ -f "$ROOT_DIR/configs/slick-osd" ]]; then
  cp "$ROOT_DIR/configs/slick-osd" "$ROOTFS_DIR/usr/bin/slick-osd"
  chmod 755 "$ROOTFS_DIR/usr/bin/slick-osd"
fi

SLICK_INSTALL_BIN="$ROOT_DIR/slick-install/target/x86_64-unknown-linux-musl/release/slick-install"
if [[ -f "$SLICK_INSTALL_BIN" ]]; then
  cp "$SLICK_INSTALL_BIN" "$ROOTFS_DIR/usr/bin/slick-install"
  chmod 755 "$ROOTFS_DIR/usr/bin/slick-install"
fi

if [[ ! -f "$OUT_DIR/libslick-decor.so" && -f "$ROOTFS_DIR/usr/lib/pkgconfig/wayfire.pc" && -x "$ROOT_DIR/scripts/build-decor.sh" ]]; then
  "$ROOT_DIR/scripts/build-decor.sh"
fi

if [[ -f "$OUT_DIR/libslick-decor.so" ]]; then
  mkdir -p "$ROOTFS_DIR/usr/lib/wayfire" "$ROOTFS_DIR/usr/share/wayfire/metadata"
  cp "$OUT_DIR/libslick-decor.so" "$ROOTFS_DIR/usr/lib/wayfire/libslick-decor.so"
  chmod 755 "$ROOTFS_DIR/usr/lib/wayfire/libslick-decor.so"
  cp "$ROOT_DIR/slick-decor/metadata/slick-decor.xml" "$ROOTFS_DIR/usr/share/wayfire/metadata/slick-decor.xml"
fi

if [[ -d "$ROOTFS_DIR/usr/share/zoneinfo" ]]; then
  ln -sf /usr/share/zoneinfo/Europe/Warsaw "$ROOTFS_DIR/etc/localtime"
fi

if [[ -d "$ROOTFS_DIR/usr/share/glib-2.0/schemas" ]] && command -v glib-compile-schemas >/dev/null 2>&1; then
  glib-compile-schemas "$ROOTFS_DIR/usr/share/glib-2.0/schemas"
fi

# 1. Pack rootfs into SquashFS
echo "Packing SquashFS image from $ROOTFS_DIR..."
mksquashfs "$ROOTFS_DIR" "$ISO_DIR/boot/rootfs.sfs" -comp zstd -noappend

# 2. Build minimal micro-initramfs for switch_root
echo "Packing micro-initramfs..."
mkdir -p "$INITRAMFS_DIR"/{bin,sbin,dev,proc,sys,mnt/media,mnt/lower,mnt/ram,mnt/newroot}
cp "$ROOTFS_DIR/bin/busybox" "$INITRAMFS_DIR/bin/busybox"
chmod 755 "$INITRAMFS_DIR/bin/busybox"
for cmd in sh mount umount mkdir sleep switch_root echo cat blkid grep; do
  ln -sf busybox "$INITRAMFS_DIR/bin/$cmd"
done
cp "$ROOT_DIR/configs/initramfs-init" "$INITRAMFS_DIR/init"
chmod 755 "$INITRAMFS_DIR/init"

(
  cd "$INITRAMFS_DIR"
  find . -print0 | cpio --null -ov --format=newc 2>/dev/null | gzip -9 > "$ISO_DIR/boot/initramfs.cpio.gz"
)

# 3. Assemble Limine ISO
cp "$BOOT_DIR/vmlinuz" "$ISO_DIR/boot/vmlinuz"
cp "$ROOT_DIR/configs/limine.conf" "$ISO_DIR/boot/limine/limine.conf"
cp /usr/share/limine/limine-bios.sys "$ISO_DIR/boot/limine/"
cp /usr/share/limine/limine-bios-cd.bin "$ISO_DIR/boot/limine/"
cp /usr/share/limine/limine-uefi-cd.bin "$ISO_DIR/boot/limine/"
cp /usr/share/limine/BOOTX64.EFI "$ISO_DIR/EFI/BOOT/"

echo "Creating bootable ISO at $ISO_PATH..."
xorriso -as mkisofs \
  -R -r -J \
  -b boot/limine/limine-bios-cd.bin \
  -no-emul-boot -boot-load-size 4 -boot-info-table -hfsplus \
  -apm-block-size 2048 --efi-boot boot/limine/limine-uefi-cd.bin \
  -efi-boot-part --efi-boot-image --protective-msdos-label \
  "$ISO_DIR" -o "$ISO_PATH"

limine bios-install "$ISO_PATH"
echo "ISO built successfully: $ISO_PATH"
