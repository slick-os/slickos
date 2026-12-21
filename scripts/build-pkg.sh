#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 1 ]]; then
  echo "Usage: sudo $0 <path-to-pkg.toml> [out-dir]" >&2
  exit 1
fi

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
STAGE0_DIR="$ROOT_DIR/work/stage0"
YOINK_BIN="$ROOT_DIR/yoink/target/x86_64-unknown-linux-musl/release/yoink"

RECIPE_PATH="$(realpath "$1")"
OUT_DIR="$(realpath -m "${2:-$ROOT_DIR/out/pkgs}")"

if [[ $EUID -ne 0 ]]; then
  echo "Error: build-pkg.sh must be run as root (for chroot). Use: sudo $0 $*" >&2
  exit 1
fi

if [[ ! -f "$STAGE0_DIR/.ready" ]]; then
  "$ROOT_DIR/scripts/stage0.sh"
fi

if [[ ! -f "$YOINK_BIN" ]]; then
  echo "Error: static yoink binary not found at $YOINK_BIN" >&2
  exit 1
fi

mkdir -p "$OUT_DIR" "$STAGE0_DIR/build/pkg_out" "$STAGE0_DIR/build/pkg_work"
cp "$YOINK_BIN" "$STAGE0_DIR/build/yoink"
chmod 755 "$STAGE0_DIR/build/yoink"
cp "$RECIPE_PATH" "$STAGE0_DIR/build/pkg.toml"

cleanup() {
  for mp in build/pkg_out dev/pts dev proc sys; do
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
mount --bind "$OUT_DIR" "$STAGE0_DIR/build/pkg_out"

chroot "$STAGE0_DIR" /usr/bin/env -i \
  PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
  HOME=/root \
  /build/yoink --out-dir /build/pkg_out --work-dir /build/pkg_work build /build/pkg.toml
