#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK_DIR="$ROOT_DIR/work"
STAGE0_DIR="$WORK_DIR/stage0"
SOURCES_DIR="$WORK_DIR/sources"
ROOTFS_DIR="$WORK_DIR/rootfs"
BOOT_DIR="$WORK_DIR/boot"

BUSYBOX_VERSION="${BUSYBOX_VERSION:-1.37.0}"
LINUX_VERSION="${LINUX_VERSION:-}"

if [[ $EUID -ne 0 ]]; then
  echo "Error: build-base.sh must be run as root (for chroot). Use: sudo $0" >&2
  exit 1
fi

if [[ ! -f "$STAGE0_DIR/.ready" ]]; then
  "$ROOT_DIR/scripts/stage0.sh"
fi

mkdir -p "$SOURCES_DIR" "$ROOTFS_DIR" "$BOOT_DIR"

# 1. Fetch BusyBox sources
BUSYBOX_TAR="busybox-${BUSYBOX_VERSION}.tar.bz2"
if [[ ! -f "$SOURCES_DIR/$BUSYBOX_TAR" ]]; then
  echo "Downloading $BUSYBOX_TAR..."
  curl -fL "https://busybox.net/downloads/$BUSYBOX_TAR" -o "$SOURCES_DIR/$BUSYBOX_TAR"
fi

# 2. Fetch Linux kernel sources (reuse cached tarball if LINUX_VERSION not set)
if [[ -z "$LINUX_VERSION" ]]; then
  CACHED_LINUX="$(ls -1 "$SOURCES_DIR"/linux-*.tar.xz 2>/dev/null | sort -V | tail -n 1 || true)"
  if [[ -n "$CACHED_LINUX" ]]; then
    LINUX_TAR="$(basename "$CACHED_LINUX")"
    LINUX_VERSION="${LINUX_TAR#linux-}"
    LINUX_VERSION="${LINUX_VERSION%.tar.xz}"
  fi
fi

if [[ -z "$LINUX_VERSION" ]]; then
  LINUX_URL="$(curl -fsSL https://www.kernel.org/releases.json | python3 -c '
import json, sys
data = json.load(sys.stdin)
for r in data.get("releases", []):
    if r.get("moniker") == "stable" and r.get("source"):
        print(r["source"])
        break
')"
  LINUX_TAR="$(basename "$LINUX_URL")"
else
  LINUX_MAJOR="${LINUX_VERSION%%.*}"
  LINUX_TAR="linux-${LINUX_VERSION}.tar.xz"
  LINUX_URL="https://cdn.kernel.org/pub/linux/kernel/v${LINUX_MAJOR}.x/${LINUX_TAR}"
fi

if [[ -z "${LINUX_URL:-}" ]]; then
  echo "Error: could not determine Linux kernel source URL." >&2
  exit 1
fi

if [[ ! -f "$SOURCES_DIR/$LINUX_TAR" ]]; then
  echo "Downloading $LINUX_TAR..."
  curl -fL "$LINUX_URL" -o "$SOURCES_DIR/$LINUX_TAR"
fi

# Bind-mount build directories into stage0
mkdir -p "$STAGE0_DIR/build/sources" "$STAGE0_DIR/build/rootfs" "$STAGE0_DIR/build/configs"

cleanup() {
  for mp in build/configs build/rootfs build/sources dev/pts dev proc sys; do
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
mount --bind "$SOURCES_DIR" "$STAGE0_DIR/build/sources"
mount --bind "$ROOTFS_DIR" "$STAGE0_DIR/build/rootfs"
mount --bind "$ROOT_DIR/configs" "$STAGE0_DIR/build/configs"

# 3. Build static BusyBox into /build/rootfs (skip if already built for this version)
FORCE_REBUILD="${FORCE_REBUILD:-0}"
BUSYBOX_STAMP="$ROOTFS_DIR/.busybox-version"
if [[ "$FORCE_REBUILD" != "1" && -x "$ROOTFS_DIR/bin/busybox" && "$(cat "$BUSYBOX_STAMP" 2>/dev/null || true)" == "$BUSYBOX_VERSION" ]]; then
  echo "BusyBox ${BUSYBOX_VERSION} already built, skipping (set FORCE_REBUILD=1 to rebuild)."
else
  echo "Building static BusyBox ${BUSYBOX_VERSION}..."
  chroot "$STAGE0_DIR" /usr/bin/env -i PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin HOME=/root /bin/sh -eu -c "
    mkdir -p /build/src
    if [ ! -d /build/src/busybox-${BUSYBOX_VERSION} ]; then
      tar -xjf /build/sources/${BUSYBOX_TAR} -C /build/src
    fi
    cd /build/src/busybox-${BUSYBOX_VERSION}
    if [ ! -f .config ]; then
      make defconfig
      sed -i 's/^# CONFIG_STATIC is not set/CONFIG_STATIC=y/' .config
      sed -i 's/^CONFIG_TC=y/# CONFIG_TC is not set/' .config
    fi
    make -j\$(nproc)
    make CONFIG_PREFIX=/build/rootfs install
  "
  echo "$BUSYBOX_VERSION" > "$BUSYBOX_STAMP"
fi

# 4. Build Linux kernel (incremental when kernel.fragment changes, skip if unchanged)
LINUX_DIR_NAME="${LINUX_TAR%.tar.xz}"
FRAG_HASH="$(sha256sum "$ROOT_DIR/configs/kernel.fragment" | awk '{print $1}')"
KERNEL_STAMP="$BOOT_DIR/.kernel-fragment.sha256"
KERNEL_DIR_HOST="$STAGE0_DIR/build/src/${LINUX_DIR_NAME}"

if [[ "$FORCE_REBUILD" != "1" && -f "$BOOT_DIR/vmlinuz" && -d "$ROOTFS_DIR/lib/modules" && "$(cat "$KERNEL_STAMP" 2>/dev/null || true)" == "${LINUX_DIR_NAME}:${FRAG_HASH}" ]]; then
  echo "Linux kernel (${LINUX_DIR_NAME}) and modules up to date, skipping (set FORCE_REBUILD=1 to rebuild)."
else
  echo "Building Linux kernel (${LINUX_DIR_NAME})..."
  chroot "$STAGE0_DIR" /usr/bin/env -i PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin HOME=/root FORCE_REBUILD="$FORCE_REBUILD" /bin/sh -eu -c "
    mkdir -p /build/src
    if [ ! -d /build/src/${LINUX_DIR_NAME} ]; then
      tar -xJf /build/sources/${LINUX_TAR} -C /build/src
    fi
    cd /build/src/${LINUX_DIR_NAME}
    if [ ! -f .config ] || [ \"\$FORCE_REBUILD\" = '1' ]; then
      make x86_64_defconfig
    fi
    ./scripts/kconfig/merge_config.sh -m .config /build/configs/kernel.fragment
    make olddefconfig
    find . -type f \\( -name '*.o' -o -name '*.a' \\) -empty -delete
    make -j\$(nproc) bzImage modules
    rm -rf /build/rootfs/lib/modules
    make INSTALL_MOD_PATH=/build/rootfs INSTALL_MOD_STRIP=1 modules_install
  "
  cp "$KERNEL_DIR_HOST/arch/x86/boot/bzImage" "$BOOT_DIR/vmlinuz"
  echo "${LINUX_DIR_NAME}:${FRAG_HASH}" > "$KERNEL_STAMP"
fi

# 5. Populate base rootfs layout and /init
mkdir -p "$ROOTFS_DIR"/{dev,proc,sys,tmp,run,etc,root,usr/bin,usr/sbin}
cp "$ROOT_DIR/configs/init" "$ROOTFS_DIR/init"
chmod 755 "$ROOTFS_DIR/init"

cat > "$ROOTFS_DIR/etc/os-release" <<'EOF'
NAME="SlickOS"
PRETTY_NAME="SlickOS"
ID=slickos
VERSION_ID="0.1"
HOME_URL="https://slickos.org"
EOF

echo "Base build complete:"
echo "  Kernel: $BOOT_DIR/vmlinuz"
echo "  Rootfs: $ROOTFS_DIR"
