# SlickOS

Independent x86_64 Linux distribution built around a custom Linux kernel, `systemd`, `Wayfire`, and GTK4 desktop applications.

## Building & Running

1. Prepare the `stage0` build environment (Arch Linux glibc chroot + toolchain):
   ```bash
   sudo ./scripts/stage0.sh
   ```
2. Build static `busybox` and the Linux kernel into `work/rootfs/` and `work/boot/vmlinuz`:
   ```bash
   sudo ./scripts/build-base.sh
   ```
3. Build desktop applications (`slick-shell`, `slick-install-gui`, `slick-settings`, `slick-files`, `slick-store`) and the Wayfire decoration plugin (`slick-decor`):
   ```bash
   ./scripts/build-shell.sh
   sudo ./scripts/build-decor.sh
   ```
4. Sync packages from `https://repo.slickos.org/repo.json` via `yoink` and pack `out/slickos.iso`:
   ```bash
   sudo ./scripts/build-iso.sh
   ```
5. Boot in QEMU:
   ```bash
   ./scripts/test-iso.sh --clean-disk
   ```
