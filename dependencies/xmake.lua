-- Copyright (C) 2024-2026  ilobilo

-- Third-party code.
--
-- Every dependency is described once, in the list at the end of this file,
-- and xmake fetches it at the pinned commit when the project is configured.
-- Nothing is built by the packages: the sources that the kernel needs are
-- compiled by the targets below with the same flags as the rest of the kernel.
--
--   url          git repository
--   commit       revision to check out
--   path         use this local checkout instead of fetching anything, which
--                is handy when working on a dependency. relative to the kernel
--   includedirs  header search directories, exported to all kernel code
--   defines      macros that configure it, exported to all kernel code
--   files        sources compiled into the `dependencies` library
--   modules      c++ module interfaces compiled into the `interfaces` library
--
-- Other paths are relative to the root of the repository of the dependency.

local manifest = { }

-- adds one kind of entries (includedirs, files or modules) of all dependencies to a target
rule("dependency.use")
    on_load(function (target)
        import("core.project.project")

        local kind = target:extraconf("rules", "dependency.use", "kind")
        for _, name in ipairs(table.orderkeys(manifest)) do
            local info = manifest[name]
            local sourcedir = info.path and path.absolute(info.path, os.projectdir())
                or project.required_package(name):installdir()
            assert(os.isdir(sourcedir), "dependency %s: %s does not exist", name, sourcedir)
            for _, entry in ipairs(info[kind]) do
                -- values added by scripts do not get their $(variables) expanded
                local entry = path.join(sourcedir, vformat(entry))
                if kind == "includedirs" then
                    -- not as system headers: the compiler does not report
                    -- dependencies on anything that a system header includes,
                    -- and these include the configuration headers of the kernel
                    target:add("includedirs", entry, { public = true })
                else
                    target:add("files", entry, { public = kind == "modules" })
                end
            end
        end
    end)
rule_end()

-- host tool that generates the kernel symbol table
target("kallsyms")
    set_kind("binary")
    set_default(false)
    set_plat(os.host())
    set_arch(os.arch())
    set_toolchains("clang")
    add_files("kallsyms/kallsyms.c")

-- this target is defined in kernel/xmake.lua
target("freestanding")
    add_rules("dependency.use", { kind = "includedirs" })

    -- miniz_export.h, which miniz expects its build system to generate
    add_includedirs("miniz/include", { public = true })

target("dependencies")
    set_kind("static")
    set_default(false)
    add_deps("freestanding")
    add_rules("dependency.use", { kind = "files" })

    -- mainly for lwip
    add_cxflags(
        "-Wno-unused-but-set-variable",
        "-Wno-unused-parameter",
        "-Wno-tautological-constant-out-of-range-compare"
    )
target_end()

local function dependency(name, info)
    manifest[name] = info

    target("freestanding")
        add_defines(info.defines or { }, { public = true })
    target_end()

    if info.path then
        return
    end

    -- the package is nothing more than a copy of the sources
    package(name)
        set_kind("library", { headeronly = true })
        set_urls(info.url, { submodules = false })

        on_install(function (package)
            for _, entry in ipairs(os.filedirs("*")) do
                if not entry:startswith(".") then
                    os.cp(entry, package:installdir())
                end
            end
        end)
    package_end()

    -- never substitute a version that happens to be installed on the host
    add_requires(name .. " " .. info.commit, { system = false })
end

dependency("compiler-rt-builtins", {
    url = "https://github.com/ilobilo/compiler-rt-builtins.git",
    commit = "c0c56bf5cfd0ffbc9ce14074e4410b1d40bea6ed",
    files = {
        "builtins/absvdi2.c", "builtins/absvsi2.c", "builtins/absvti2.c",
        "builtins/addvdi3.c", "builtins/addvsi3.c", "builtins/addvti3.c",
        "builtins/apple_versioning.c",
        "builtins/ashldi3.c", "builtins/ashlti3.c",
        "builtins/ashrdi3.c", "builtins/ashrti3.c",
        "builtins/atomic.c",
        "builtins/bswapdi2.c", "builtins/bswapsi2.c",
        "builtins/clear_cache.c",
        "builtins/clzdi2.c", "builtins/clzsi2.c", "builtins/clzti2.c",
        "builtins/cmpdi2.c", "builtins/cmpti2.c",
        "builtins/ctzdi2.c", "builtins/ctzsi2.c", "builtins/ctzti2.c",
        "builtins/divdi3.c", "builtins/divmoddi4.c", "builtins/divmodsi4.c",
        "builtins/divsi3.c", "builtins/divti3.c",
        "builtins/int_util.c",
        "builtins/lshrdi3.c", "builtins/lshrti3.c",
        "builtins/moddi3.c", "builtins/modsi3.c", "builtins/modti3.c",
        "builtins/muldi3.c", "builtins/mulodi4.c", "builtins/mulosi4.c",
        "builtins/muloti4.c", "builtins/multi3.c",
        "builtins/mulvdi3.c", "builtins/mulvsi3.c", "builtins/mulvti3.c",
        "builtins/negdi2.c", "builtins/negti2.c",
        "builtins/negvdi2.c", "builtins/negvsi2.c", "builtins/negvti2.c",
        "builtins/paritydi2.c", "builtins/paritysi2.c", "builtins/parityti2.c",
        "builtins/popcountdi2.c", "builtins/popcountsi2.c", "builtins/popcountti2.c",
        "builtins/subvdi3.c", "builtins/subvsi3.c", "builtins/subvti3.c",
        "builtins/trampoline_setup.c",
        "builtins/ucmpdi2.c", "builtins/ucmpti2.c",
        "builtins/udivdi3.c", "builtins/udivmoddi4.c", "builtins/udivmodsi4.c",
        "builtins/udivmodti4.c", "builtins/udivsi3.c", "builtins/udivti3.c",
        "builtins/umoddi3.c", "builtins/umodsi3.c", "builtins/umodti3.c"
        -- "builtins/gcc_personality_v0.c"
    }
})

dependency("cwalk", {
    url = "https://github.com/likle/cwalk.git",
    commit = "e98d23f68807208952c179b49e4fd1813f31298d",
    includedirs = "include",
    files = "src/cwalk.c"
})

dependency("demangler", {
    url = "https://github.com/ilobilo/demangler.git",
    commit = "d452c87d02374c6725024cccd9198720acc5a698",
    includedirs = "include",
    files = "source/demangler.cpp"
})

dependency("flanterm", {
    url = "https://github.com/Mintsuki/Flanterm.git",
    commit = "3e311fe2ce4f663273c22d1a229745bc53afa930",
    includedirs = "src",
    files = { "src/flanterm.c", "src/flanterm_backends/fb.c" }
})

dependency("fmt", {
    url = "https://github.com/ilobilo/fmt.git",
    commit = "eff44aa5e3469f552d2170ab17bfe0f13f7418b5",
    includedirs = "include",
    defines = {
        "FMT_THROW(x)=abort()",
        "FMT_USE_CONSTEVAL=1",
        "FMT_USE_CONSTEXPR_STRING=1",
        -- "FMT_USE_LOCALE=0",
        "FMT_OPTIMIZE_SIZE=2",
        "FMT_BUILTIN_TYPES=0",
        "FMT_FULLY_FREESTANDING=1"
    },
    files = "src/format.cc"
})

dependency("freestnd-c-hdrs", {
    url = "https://github.com/osdev0/freestnd-c-hdrs.git",
    commit = "7082a7596238932f20cf0013e8448f74b53e814c",
    includedirs = "$(arch)/include"
})

dependency("frigg", {
    url = "https://github.com/managarm/frigg.git",
    commit = "175d8d827e847b21ba16bc6b38101089c6d347fb",
    includedirs = "include"
})

dependency("libarch", {
    url = "https://github.com/managarm/libarch.git",
    commit = "500881ab8b1af38b67202ab8437a49b88eb60945",
    includedirs = "include"
})

dependency("libstdcxx-headers", {
    url = "https://github.com/ilobilo/libstdcxx-headers.git",
    commit = "534dfeb8d9f50f940c26bd94e42ce3d1d9da8d88",
    includedirs = "include",
    defines = "_GLIBCXX_SYSHDR",
    modules = { "src/std.cc", "src/std.compat.cc" }
})

dependency("limine-protocol", {
    url = "https://github.com/Limine-Bootloader/limine-protocol.git",
    commit = "4e1587972c148d43b2f397e4e5983bdd6c2a55a0",
    includedirs = "include",
    defines = "LIMINE_API_REVISION=2"
})

dependency("lwip", {
    url = "https://github.com/lwip-tcpip/lwip.git",
    commit = "3d896ba0a37ff3ce73270ca5e230707fe47f60e3",
    -- lwipopts.h and arch/ are in kernel/include/kernel/lwip
    includedirs = "src/include",
    files = {
        "src/core/init.c", "src/core/def.c", "src/core/dns.c",
        "src/core/inet_chksum.c", "src/core/ip.c", "src/core/mem.c",
        "src/core/memp.c", "src/core/netif.c", "src/core/pbuf.c",
        "src/core/raw.c", "src/core/stats.c", "src/core/sys.c",
        "src/core/altcp.c", "src/core/altcp_alloc.c", "src/core/altcp_tcp.c",
        "src/core/tcp.c", "src/core/tcp_in.c", "src/core/tcp_out.c",
        "src/core/timeouts.c", "src/core/udp.c",

        "src/core/ipv4/acd.c", "src/core/ipv4/autoip.c",
        -- "src/core/ipv4/dhcp.c",
        "src/core/ipv4/etharp.c", "src/core/ipv4/icmp.c", "src/core/ipv4/igmp.c",
        "src/core/ipv4/ip4_frag.c", "src/core/ipv4/ip4.c", "src/core/ipv4/ip4_addr.c",

        -- "src/core/ipv6/dhcp6.c",
        "src/core/ipv6/ethip6.c", "src/core/ipv6/icmp6.c", "src/core/ipv6/inet6.c",
        "src/core/ipv6/ip6.c", "src/core/ipv6/ip6_addr.c", "src/core/ipv6/ip6_frag.c",
        "src/core/ipv6/mld6.c", "src/core/ipv6/nd6.c",

        -- sequential and socket api
        "src/api/api_lib.c", "src/api/api_msg.c", "src/api/err.c",
        "src/api/netbuf.c", "src/api/netifapi.c", "src/api/tcpip.c",
        -- "src/api/if_api.c", "src/api/netdb.c", "src/api/sockets.c",

        "src/netif/ethernet.c"
        -- "src/netif/bridgeif.c", "src/netif/bridgeif_fdb.c", "src/netif/slipif.c"
    }
})

dependency("lz4", {
    url = "https://github.com/lz4/lz4.git",
    commit = "0774d05537f9762f838f7ab541b7765f1a729cb5",
    includedirs = "lib",
    defines = {
        "LZ4_FREESTANDING=1",
        "LZ4_memcpy=__builtin_memcpy",
        "LZ4_memmove=__builtin_memmove",
        "LZ4_memset=__builtin_memset"
    },
    files = "lib/lz4.c"
})

dependency("magic_enum", {
    url = "https://github.com/Neargye/magic_enum.git",
    commit = "591b64351ea8442f8b8fa044ff335d6943e8e6e0",
    includedirs = "include/magic_enum",
    defines = { "MAGIC_ENUM_NO_STREAMS=1", "MAGIC_ENUM_ENABLE_HASH=1" }
})

dependency("miniz", {
    url = "https://github.com/richgel999/miniz.git",
    commit = "77d0dce8627735138c51770d1799a1ef48f2117d",
    -- miniz_export.h is in dependencies/miniz/include
    includedirs = ".",
    defines = {
        "MINIZ_NO_STDIO",
        "MINIZ_NO_TIME",
        "MINIZ_NO_MALLOC",
        "MINIZ_NO_DEFLATE_APIS",
        "MINIZ_NO_ARCHIVE_APIS",
        "MINIZ_NO_ZLIB_APIS"
    },
    files = "miniz_tinfl.c"
})

dependency("parallel-hashmap", {
    url = "https://github.com/ilobilo/parallel-hashmap.git",
    commit = "e5a3541c77176edc530b489059cf94d517e7a858",
    includedirs = "."
})

dependency("string", {
    url = "https://github.com/ilobilo/string.git",
    commit = "305ad58267c31d6846e3e5f0f66d5507a22d0aa4",
    includedirs = "include"
})

dependency("uacpi", {
    url = "https://github.com/uACPI/uACPI.git",
    commit = "45f2505e7f8c38c0c4429a28234b00cd1f0ae300",
    includedirs = "include",
    defines = { "UACPI_OVERRIDE_LIBC", "UACPI_OVERRIDE_ARCH_HELPERS" },
    files = {
        "source/tables.c", "source/types.c", "source/uacpi.c",
        "source/utilities.c", "source/interpreter.c", "source/opcodes.c",
        "source/namespace.c", "source/stdlib.c", "source/shareable.c",
        "source/opregion.c", "source/default_handlers.c", "source/io.c",
        "source/notify.c", "source/sleep.c", "source/registers.c",
        "source/resources.c", "source/event.c", "source/mutex.c",
        "source/osi.c"
    }
})

dependency("veque", {
    url = "https://github.com/ilobilo/veque.git",
    commit = "051652bcdd3aaacc713c060097a85e064adce241",
    includedirs = "include"
})
