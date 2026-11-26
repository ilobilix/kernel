-- Copyright (C) 2024-2026  ilobilo

-- settings shared by everything that runs in kernel space:
-- dependencies, the kernel and its modules
target("freestanding")
    set_kind("phony")
    set_default(false)

    add_includedirs(
        "include",
        "include/std",
        "include/std/stubs",
        "include/libc",
        "include/kernel",
        "include/kernel/uacpi",
        "include/kernel/lwip",
        { public = true }
    )

    -- version.h
    on_config("version")
    add_includedirs("$(builddir)/generated", { public = true })

    add_defines(
        "ILOBILIX_ARCH=\"$(arch)\"",
        "ILOBILIX_DEBUG=" .. (is_mode("release") and 0 or 1),
        "ILOBILIX_LIMINE_MP=" .. (has_config("limine_mp") and 1 or 0),

        "offsetof=__builtin_offsetof",
        "__user=__attribute__((address_space(1)))",
        "__force=__attribute__((force))",
        { public = true }
    )
    if is_mode("release") then
        add_defines("NDEBUG=1", { public = true })
    end
    if is_arch("aarch64") then
        add_defines("UACPI_REDUCED_HARDWARE", { public = true })
    end

    local flags = {
        "-fmacro-prefix-map=$(projectdir)/=",

        -- TODO: remove me when cfi unwinding is implemented
        "-fno-omit-frame-pointer",

        "-fno-stack-protector",
        "-fstrict-vtable-pointers",
        "-funsigned-char",

        "-Wall", "-Wextra",
        "-Wno-c23-extensions",
        "-Wno-c99-designator",
        "-Wno-unknown-attributes",
        "-Wno-unused-command-line-argument",
        "-Wno-deprecated-declarations"
    }

    if has_config("ubsan") then
        -- the handlers in misc/ubsan.cpp are only compiled when this is defined
        add_defines("ILOBILIX_UBSAN=1", { public = true })
        table.insert(flags, "-fsanitize=undefined")
    end

    if has_config("lto") and is_mode("release") then
        table.join2(flags, { "-flto=full", "-funified-lto", "-ffunction-sections", "-fdata-sections" })
        add_cxxflags("-fwhole-program-vtables", { public = true })
        add_ldflags("-flto=full", "-funified-lto", "-Wl,--lto=full", "-Wl,--gc-sections", { public = true })
        add_shflags("-flto=full", "-funified-lto", "-Wl,--lto=full", "-Wl,--gc-sections", { public = true })
    end

    add_cxflags(flags, { public = true })
    add_asflags(flags, { public = true })

    add_cxxflags(
        "-fno-rtti",
        "-fno-exceptions",
        "-fsized-deallocation",
        "-fcheck-new",
        "-D__cpp_lib_ranges_to_container=202202L",
        "-D__glibcxx_ranges_to_container=202202L",
        "-D__cpp_lib_constexpr_string=201907L",
        { public = true }
    )

-- links the right objects in the right order, see objects.lua
rule("link.objects")
    before_link("objects")
rule_end()

-- c++ module interfaces of the kernel and the standard library
target("interfaces")
    set_kind("static")
    set_default(false)
    add_deps("freestanding")
    add_rules("link.objects")
    add_rules("dependency.use", { kind = "modules" })

    add_files("interfaces/**.cppm|arch/**.cppm", { public = true })
    add_files("interfaces/arch/arch.cppm", "interfaces/arch/$(arch)/**.cppm", { public = true })

    -- everything that is linked into the kernel image is built with these.
    -- loadable modules import the interfaces without inheriting them
    add_cxflags("-fno-pic", "-fno-pie", { public = true })
    add_asflags("-fno-pic", "-fno-pie", { public = true })
    if is_arch("x86_64") then
        add_cxflags("-masm=intel", { public = true })
        add_asflags("-masm=intel", { public = true })
    end

    add_defines(
        "cpu_local(Type, name, ...)=" ..
            "[[gnu::section(\".percpu\"), gnu::used]] " ..
            "::cpu::local::storage<Type> name; " ..
            "[[gnu::used]] " ..
            "void (*name ## _init_func__)(std::uintptr_t) = [](std::uintptr_t base) { " ..
                "name.initialise(base __VA_OPT__(,) __VA_ARGS__); " ..
            "}; " ..
            "[[gnu::section(\".percpu_init\"), gnu::used]] " ..
            "const auto name ## _init_ptr__ = name ## _init_func__",
        { public = true }
    )

target("kernel")
    set_kind("binary")
    set_filename("kernel.elf")

    add_deps("interfaces", "dependencies")
    add_deps("kallsyms", { inherit = false })

    add_files("source/**.cpp|arch/**.cpp")
    add_files("source/arch/$(arch)/**.cpp", "source/arch/$(arch)/**.S")
    add_files("linker-$(arch).ld")

    -- links in several passes to embed the symbol table, see link.lua
    add_rules("link.objects")
    on_link("link")

    after_clean(function (target)
        os.tryrm(path.join(target:targetdir(), "kernel.syms"))
        os.tryrm(path.join(target:targetdir(), "modules.builtin"))
        os.tryrm(path.join(target:targetdir(), "modules.builtin.modinfo"))
    end)

    on_install(function (target)
        local bootdir = path.join(target:installdir(), "boot")
        os.cp(target:targetfile(), path.join(bootdir, target:filename()))
        os.cp(path.join(target:targetdir(), "kernel.syms"), path.join(bootdir, "kernel.syms"))
    end)

    on_uninstall(function (target)
        local bootdir = path.join(target:installdir(), "boot")
        os.tryrm(path.join(bootdir, target:filename()))
        os.tryrm(path.join(bootdir, "kernel.syms"))
    end)
