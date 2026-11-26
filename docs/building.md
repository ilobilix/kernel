# Building the kernel

The kernel is built with [xmake](https://xmake.io). This document covers how to
use the build, how it is put together, and how to extend it.

To build a complete, bootable system (bootloader, initramfs, disk image), see
[ilobilix/ilobilix](https://github.com/ilobilix/ilobilix). This repository only
produces the kernel image and its modules.

## Quick start

```sh
xmake -y
```

That is all. The first run downloads the dependencies and then builds the
kernel and all modules for x86_64 with optimisations and debug information.
The results are in `build/ilobilix/x86_64/releasedbg`.

`-y` answers the "install these packages?" question that xmake asks whenever
dependencies have to be fetched. Without it, press enter at the prompt.

## Requirements

| Tool | Notes |
| --- | --- |
| xmake | 3.1.2 or newer |
| clang, clang++ | 21 or newer, with `clang-scan-deps` (in `clang-tools-extra` on some distributions) |
| lld | |
| llvm-ar, llvm-nm, llvm-objcopy | |
| git | fetches dependencies and provides the commit for the kernel release string |
| sed | |

On Arch Linux: `pacman -S clang lld llvm xmake git`.

xmake refuses to run as root unless `XMAKE_ROOT=y` is set, which is needed in
most containers.

## Configuring

Configuration is done with `xmake config` (short: `xmake f`), and is remembered
until it is changed again. Options that are not passed keep their value.

```sh
xmake f -a aarch64             # build for aarch64
xmake f -m release --lto=y     # optimised build without debug information, with lto
xmake f --ubsan=y              # enable the undefined behaviour sanitizer
xmake f -c                     # forget everything and go back to the defaults
```

| Option | Values | Default | |
| --- | --- | --- | --- |
| `-a`, `--arch` | `x86_64`, `aarch64` | `x86_64` | Target architecture |
| `-m`, `--mode` | `debug`, `releasedbg`, `release` | `releasedbg` | See below |
| `--lto` | `y`, `n` | `n` | Link-time optimisation. Only applied in `release` mode |
| `--limine_mp` | `y`, `n` | `y` | Start secondary processors through the Limine MP request |
| `--ubsan` | `y`, `n` | `n` | Build everything with UBSanitizer |
| `--ccache` | `y`, `n` | `n` | Cache compiled dependencies, see [Compile cache](#compile-cache) |
| `-o`, `--builddir` | path | `build` | Where everything is built |

On/off options only accept `y` and `n` (or `yes`/`no`, `true`/`false`).

| Mode | Optimisation | Debug information | `ILOBILIX_DEBUG` | `NDEBUG` |
| --- | --- | --- | --- | --- |
| `debug` | `-O0` | yes | 1 | |
| `releasedbg` | `-O3` | yes | 1 | |
| `release` | `-O3` | no, stripped | 0 | 1 |

`xmake f --help` lists every option, and `xmake f --menu` is a menu based
interface to them.

Builds for different architectures and modes go to different directories, so
switching back and forth does not rebuild anything.

## Building

```sh
xmake                      # build the kernel and all modules
xmake build module.nvme    # build one target
xmake build -g modules     # build all kernel modules
xmake -r                   # rebuild everything
xmake -v                   # show the commands that are run
xmake clean                # remove what was built
```

### Targets

| Target | Kind | |
| --- | --- | --- |
| `kernel` | binary | The kernel image, `kernel.elf` |
| `modules` | phony | All loadable modules |
| `module.<name>` | shared or object | One module, loadable (`<name>.ko`) or built into the kernel |
| `interfaces` | static library | C++ module interfaces of the kernel and the standard library |
| `dependencies` | static library | Sources of third-party code |
| `freestanding` | phony | Compile settings shared by all of the above |
| `kallsyms` | host binary | Tool that generates the kernel symbol table |

`xmake` builds `kernel` and `modules`, and with them everything else.

### Output

In `build/ilobilix/<arch>/<mode>`:

| File | |
| --- | --- |
| `kernel.elf` | The kernel |
| `kernel.syms` | Addresses of all of its symbols, in the format of `System.map` |
| `modules/noarch/<name>.ko`, `modules/<arch>/<name>.ko` | Loadable modules |
| `modules.builtin` | Names of the modules that are built into the kernel |
| `modules.builtin.modinfo` | Their module information |

`build/compile_commands.json` is kept up to date for clangd and other tools.

## Installing

```sh
xmake install -o <directory>
```

lays the results out the way a running system expects them:

```
<directory>/boot/kernel.elf
<directory>/boot/kernel.syms
<directory>/usr/lib/modules/<release>/<name>.ko
<directory>/usr/lib/modules/<release>/modules.builtin
<directory>/usr/lib/modules/<release>/modules.builtin.modinfo
<directory>/usr/lib/modules/<release>/modules.order
```

`<release>` is what the kernel reports as its release: the version from
`xmake.lua` followed by the commit that was built, for example `0.0.1-d79625ec`.
The module directory is replaced as a whole, so modules that no longer exist
do not linger. Run `depmod -b <directory> <release>` afterwards to generate
the files that `modprobe` needs.

Without `-o`, the files go to `build/install`. `xmake uninstall` removes them.

## Kernel modules

Every directory in `modules/noarch` and `modules/<arch>` that contains sources
(`.cpp`, `.cppm`, `.c`, `.S`) is a module named after the directory. Nothing
has to be registered: create the directory and build.

A module is linked into the kernel image by default. If its directory contains
a file called `EXTERNAL`, it is built as a loadable `<name>.ko` instead.
Adding or removing that file is all it takes to switch.

`modules/module.h`, which defines `device_module()` and its relatives, is
included automatically. `modules/noarch/example` is a module to start from.

Loadable modules import the interfaces of the kernel but do not contain any
kernel code. Everything that they use is resolved against the kernel when they
are loaded. The kernel link makes sure that all of it is present in the image,
see [Linking the kernel](#linking-the-kernel).

## Dependencies

Third-party code is described in [`dependencies/xmake.lua`](../dependencies/xmake.lua),
one entry each:

```lua
dependency("flanterm", {
    url = "https://github.com/Mintsuki/Flanterm.git",
    commit = "3e311fe2ce4f663273c22d1a229745bc53afa930",
    includedirs = "src",
    files = { "src/flanterm.c", "src/flanterm_backends/fb.c" }
})
```

| Field | |
| --- | --- |
| `url` | Git repository |
| `commit` | Revision to check out |
| `path` | Use this local directory instead of fetching, see below |
| `includedirs` | Header directories, visible to all kernel code |
| `defines` | Macros that configure the dependency, visible to all kernel code |
| `files` | Sources that are compiled into the `dependencies` library |
| `modules` | C++ module interfaces that are compiled into the `interfaces` library |

xmake fetches each repository at the pinned commit when the project is
configured, and keeps a copy of the sources in `build/.packages`. The download
itself is cached in `~/.xmake`, so removing the build directory or building for
another architecture does not download anything again. Nothing is built by
xmake's package manager: the listed sources are compiled as part of the kernel,
with the same flags as the rest of it.

**Updating a dependency:** change its `commit` and run `xmake -y`.

**Adding a dependency:** add an entry. If the kernel has to provide
configuration headers for it, put them into `kernel/include`.

**Working on a dependency:** point `path` at a local checkout. Relative paths
are relative to the root of the kernel repository.

```lua
dependency("flanterm", {
    path = "../Flanterm",
    ...
```

The sources are then used in place and changes to them are picked up like
changes to any other source file. `url` and `commit` are ignored while `path`
is set.

Two pieces of third-party code are in the repository itself:
`dependencies/kallsyms` (from Linux) and `dependencies/miniz/include`, a header
that miniz expects its own build system to generate.

### Compile cache

`xmake f --ccache=y` enables xmake's compile cache for the `dependencies`
library. It is off by default because xmake caches by compiling preprocessed
sources, and clang reports warnings in expanded macros (in lwip, mostly) that
it stays quiet about in a normal build. Code that uses C++ modules is never
cached.

## How it works

| File | |
| --- | --- |
| [`xmake.lua`](../xmake.lua) | Project, options, policies, build modes |
| [`toolchains/ilobilix.lua`](../toolchains/ilobilix.lua) | The cross toolchain |
| [`dependencies/xmake.lua`](../dependencies/xmake.lua) | Third-party code, the `dependencies` library and the `kallsyms` tool |
| [`kernel/xmake.lua`](../kernel/xmake.lua) | Common settings, the `interfaces` library and the kernel |
| [`kernel/version.lua`](../kernel/version.lua) | Generates `version.h` |
| [`kernel/objects.lua`](../kernel/objects.lua) | Decides what is linked and in which order |
| [`kernel/link.lua`](../kernel/link.lua) | Links the kernel |
| [`modules/xmake.lua`](../modules/xmake.lua) | Finds modules and defines a target for each |
| [`modules/cleanup.lua`](../modules/cleanup.lua) | Removes stale `.ko` files |
| [`modules/install.lua`](../modules/install.lua) | Installs modules |

### Toolchain and common settings

The platform is called `ilobilix`, which xmake does not know and therefore
treats as a generic cross-compilation target. The `ilobilix` toolchain is
clang, lld and the llvm binutils for `<arch>-elf`. It only describes the
machine: target triple, code model, which instruction set extensions are off.

Everything else that kernel code has in common (include directories, macros,
warnings, language options, the headers and configuration of dependencies) is
set on the `freestanding` target and marked as public. Targets get all of it by
depending on `freestanding`, directly or through `interfaces`.

`interfaces` in turn exports the settings for code that is linked into the
kernel image: not position independent, intel syntax for assembly on x86_64,
and the `cpu_local` macro. The kernel and built-in modules inherit them.
Loadable modules depend on `interfaces` with `{ inherit = false }`: they see
its C++ modules, but are compiled as position independent code and do not link
the library.

The `kallsyms` tool runs on the machine that builds the kernel, so it is the
one target that is built for the host with the host's clang.

### C++ modules

xmake scans all sources for module dependencies and builds them in the right
order. Three policies in `xmake.lua` adapt that to the kernel:

- `build.c++.modules.std` is off. The `std` module comes from libstdcxx-headers
  and is built like any other interface.
- `build.c++.modules.two_phases` is off, so an interface and its object file
  come from one compiler invocation. Compiling the object file from the
  precompiled interface drops internal definitions that nothing references,
  even if they are marked as used. The Limine request markers are such
  definitions.
- `build.c++.modules.reuse.nocheck` is on. Interfaces are compiled once, in
  `interfaces`, and imported by code that is compiled with different flags
  (modules are position independent, the kernel is not). Without it xmake
  would compile all interfaces again for every target that imports them.

### `version.h`

`kernel/version.lua` runs when the project is configured and at the start of
every build. It writes `build/generated/version.h` with the commit and the
release string, but only if they changed, so that building after a new commit
recompiles what includes the header and nothing happens otherwise. Outside of
a git checkout the release is just the version.

### Link order

Static constructors run in the order in which their object files are linked,
and they register [initgraph](../kernel/interfaces/lib/initgraph.cppm) tasks.
Tasks that do not depend on each other run in the order of registration. The
link order therefore decides how the kernel boots, and the kernel relies on
the one it has always had:

1. generic sources
2. sources for the target architecture
3. remaining sources (`arch/arch.cppm`)
4. sources of dependencies (the `std` module)
5. built-in modules, generic ones first, then by name

sorted by path inside of each group, with C++ module interfaces after other
sources. `kernel/objects.lua` puts the objects of every target that is linked
into this order, comparing paths bytewise so that the locale of the user does
not matter.

It also removes the objects of the `std` module from targets that merely
import it. xmake adds them to every such target, which would give each
loadable module its own copy.

### Linking the kernel

`kernel/link.lua` replaces the link step of the `kernel` target.

**Symbols for loadable modules.** A loadable module refers to code and data of
the kernel by name. A static library only contributes the members that
something refers to, and with lto unused code is removed, so the kernel would
lack whatever only modules use. The undefined symbols of all loadable modules
are therefore collected and passed to the linker as `--undefined`, which keeps
them in the image. This is why the kernel is linked after the modules.

**Symbol table.** The kernel contains a compressed table of its own symbols
(kallsyms), used for backtraces and for resolving the symbols of modules. The
table can only be generated from a linked kernel, and adding it to the kernel
moves the symbols behind it. So the kernel is linked repeatedly, each time
with the table generated from the previous link, until a link produces the
same symbols as the one before. That takes three links. The final symbol list
is saved as `kernel.syms`.

**Built-in modules.** `modules.builtin` and `modules.builtin.modinfo` are
written after the link, the latter being the `.modinfo` section of the kernel.

The kernel is linked again whenever an object, a library, a loadable module,
the linker script, the `kallsyms` tool or `misc/mksysmap` changes.

## Differences from the CMake build

| CMake | xmake |
| --- | --- |
| `cmake -S . -B build` | `xmake f` (or nothing, `xmake` configures with the defaults) |
| `cmake --build build` | `xmake` |
| `git submodule update --init` | Not needed, dependencies are fetched by `xmake f` |
| `-DILOBILIX_ARCH=aarch64` | `-a aarch64` |
| `-DCMAKE_BUILD_TYPE=Debug\|ReleaseDbg\|Release` | `-m debug\|releasedbg\|release` |
| `-DILOBILIX_LTO=ON` | `--lto=y` |
| `-DILOBILIX_LIMINE_MP=OFF` | `--limine_mp=n` |
| `-DILOBILIX_UBSAN=ON` | `--ubsan=y` |
| `-DILOBILIX_SCCACHE=ON` | `--ccache=y`, which uses xmake's own cache instead of sccache |
| `build/kernel/source/kernel_elf` | `build/ilobilix/<arch>/<mode>/kernel.elf` |
| `build/kernel/source/kernel_elf.syms` | `build/ilobilix/<arch>/<mode>/kernel.syms` |
| `build/modules/modules/<group>/<name>.ko` | `build/ilobilix/<arch>/<mode>/modules/<group>/<name>.ko` |
| `build/modules.builtin` | `build/ilobilix/<arch>/<mode>/modules.builtin` |
| `build/kernel/source/modules.builtin.modinfo` | `build/ilobilix/<arch>/<mode>/modules.builtin.modinfo` |

Behaviour that changed on purpose:

- **Loadable modules no longer contain a copy of the kernel's interfaces.**
  They used to be linked against the `interfaces` library, which gave every
  `.ko` its own copy of all kernel code and variables that are defined in
  module interfaces (`rcu::ready`, `cpu::smap::supported`, the initgraph
  engines, ...). The module loader prefers a symbol that a module defines
  itself, so modules worked on their own copies instead of on the kernel's.
- **`ILOBILIX_UBSAN` is only defined when the sanitizer is enabled.** It used
  to be defined as 0 or 1, but `misc/ubsan.cpp` tests it with `#ifdef`, so the
  handlers were always compiled.
- **Interfaces and built-in modules are not position independent anymore.**
  They only ever end up in the kernel image. Built-in modules can also use
  `cpu_local` now.
- **Changing a linker script or `misc/mksysmap` relinks**, which it did not.
- **Sources are found relative to the project.** In a checkout below a
  directory called `arch`, all generic sources used to be left out without
  an error.

## Using the build from another build system

Configure with an absolute build directory and take the results from an
install directory, which has a fixed layout:

```make
KERNEL_MODE := releasedbg

setup-kernel:
	cd $(KERNEL_SOURCE_DIR) && xmake config --yes \
		--builddir=$(KERNEL_BUILD_DIR) \
		--arch=$(ILOBILIX_ARCH) --mode=$(KERNEL_MODE) \
		--lto=n --limine_mp=y --ubsan=n

build-kernel: setup-kernel
	cd $(KERNEL_SOURCE_DIR) && xmake build
	cd $(KERNEL_SOURCE_DIR) && xmake install --installdir=$(KERNEL_INSTALL_DIR)
```

The kernel is then `$(KERNEL_INSTALL_DIR)/boot/kernel.elf` and the modules are
in `$(KERNEL_INSTALL_DIR)/usr/lib/modules/<release>`. The version that the
release string starts with is the argument of `set_version` in `xmake.lua`.

xmake keeps its configuration in `.xmake` inside of the kernel repository, so
one checkout is configured for one architecture and mode at a time.
Reconfiguring is quick and does not invalidate what was built before.

## Troubleshooting

**`packages(...): must be installed!`** xmake asked whether it may fetch
dependencies and did not get an answer, usually because it was not started
from a terminal. Pass `-y`.

**A dependency is broken or half downloaded.** `xmake require --force` fetches
and unpacks all of them again. `rm -rf build ~/.xmake/cache` starts from zero.

**Something is not rebuilt, or rebuilt for no reason.** `xmake -r` rebuilds
everything. `xmake f -c` additionally drops the cached configuration.
`xmake -vD` prints diagnostics, including a backtrace if a build script fails.
