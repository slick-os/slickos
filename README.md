# SlickOS

Independent x86_64 Linux distribution built around a custom Linux kernel, `systemd`, `Wayfire`, and GTK4 desktop applications.

## Building & Running

1. Clone with submodules and check out `main` in each submodule:
   ```bash
   git clone --recurse-submodules https://github.com/slick-os/slickos
   cd slickos
   ./scripts/submodules.sh init
   ```
2. Prepare the `stage0` build environment (Arch Linux glibc chroot + toolchain):
   ```bash
   sudo ./scripts/stage0.sh
   ```
3. Build static `busybox` and the Linux kernel into `work/rootfs/` and `work/boot/vmlinuz`:
   ```bash
   sudo ./scripts/build-base.sh
   ```
4. Build static `yoink` and `slick-install`:
   ```bash
   cargo build --release --target x86_64-unknown-linux-musl --manifest-path yoink/Cargo.toml
   cargo build --release --target x86_64-unknown-linux-musl --manifest-path slick-install/Cargo.toml
   ```
5. Build desktop applications (`slick-shell`, `slick-install-gui`, `slick-settings`, `slick-files`, `slick-store`) and the Wayfire decoration plugin (`slick-decor`):
   ```bash
   sudo ./scripts/build-shell.sh
   sudo ./scripts/build-decor.sh
   ```
6. Sync packages from `https://repo.slickos.org/repo.json` via `yoink` (including `systemd`, `dbus-broker`, `wayfire`, `pipewire`, `linux-firmware-*`) and pack `out/slickos.iso`:
   ```bash
   sudo ./scripts/build-iso.sh
   ```
7. Boot in QEMU:
   ```bash
   ./scripts/test-iso.sh --clean-disk
   ```
