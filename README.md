# Ilobilix Kernel

Monolithic hobby kernel written in modern C++26 with modules. It aims for Linux ABI compatibility in userspace. This is a second rewrite started in 2024. Looking for contributors.

It has been tested with Gentoo (OpenRC), Void Linux and Alpine.

See [ilobilix/ilobilix](https://github.com/ilobilix/ilobilix) for more information and instructions on building and running the OS.

## Building

The kernel is built with [xmake](https://xmake.io) and needs clang, lld, llvm and git:

```sh
xmake -y                             # fetch dependencies and build for x86_64
xmake f -a aarch64 && xmake -y       # build for aarch64
xmake f -m release --lto=y && xmake  # optimised build with lto
xmake install -o <directory>         # install the kernel and its modules
```

The kernel and its modules are in `build/ilobilix/<arch>/<mode>`. See [docs/building.md](docs/building.md) for all options, how to add modules and dependencies, and how the build works.

## License: [EUPL v1.2](LICENSE)

## Some Features
- C++ modules everywhere
- x86_64 and aarch64
- Loadable kernel modules
- Initgraph (from managarm)
- SMP, CFS-style scheduler
- Buddy PMM, UVM inspired VMM, ASIDs
- ACPI via uACPI
- Linux compatible syscalls, input subsystem, procfs, sysfs, etc
- UNIX sockets, netlink, inet, pipes, ttys, ptys, VTs
- Networking via lwIP
- EXT2, SquashFS, TMPFS, USTAR and CPIO initrd
- NVMe, Virtio pci, input, net, entropy
- And more
