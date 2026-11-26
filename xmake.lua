-- Copyright (C) 2024-2026  ilobilo

set_project("ilobilix")
set_version("0.0.1")
set_license("EUPL-1.2")

set_xmakever("3.1.2")

-- platform -->

-- "ilobilix" is not a platform xmake knows, so it is treated as a generic
-- cross-compilation target and everything about it comes from our toolchain
set_allowedplats("ilobilix")
set_defaultplat("ilobilix")

set_allowedarchs("x86_64", "aarch64")
set_defaultarchs("x86_64")

set_allowedmodes("debug", "releasedbg", "release")
set_defaultmode("releasedbg")

-- everything except for host tools is built with toolchains/ilobilix.lua
includes("toolchains/ilobilix.lua")
set_config("toolchain", "ilobilix")

-- <-- platform

-- options -->

-- an on/off option. xmake keeps anything other than y and n as a string,
-- and a string counts as enabled, so OFF would silently turn an option on
local function switch(name, default, description, check)
    option(name)
        set_default(default)
        set_category("ilobilix")
        set_description(description)
        after_check(function (option)
            if type(option:value()) ~= "boolean" then
                raise("--%s=%s: expected y or n", option:name(), tostring(option:value()))
            end
            if check then
                check(option)
            end
        end)
    option_end()
end

switch("lto", false, "Enable link-time optimisation (requires release mode)", function (option)
    if option:enabled() and not is_mode("release") then
        print("warning: lto is only applied in release mode, ignoring it")
    end
end)
switch("limine_mp", true, "Start secondary processors through the Limine MP request")
switch("ubsan", false, "Build the kernel and modules with UBSanitizer")

-- <-- options

-- policies -->

-- flags are meant for the cross toolchain, do not test them against the host
set_policy("check.auto_ignore_flags", false)

-- the kernel builds its own std module out of libstdcxx-headers
set_policy("build.c++.modules.std", false)
-- compile an interface and its object in one step. going through the compiled
-- interface instead loses unreferenced internal definitions such as the limine
-- request markers, even if they are marked as used
set_policy("build.c++.modules.two_phases", false)
-- interfaces are compiled once and imported by code that is built with other
-- flags (position independent modules for example), which clang allows
set_policy("build.c++.modules.reuse.nocheck", true)

-- show compiler warnings without having to pass -w
set_policy("build.warning", true)

-- the compile cache of xmake compiles preprocessed sources, for which clang
-- reports warnings in expanded macros that it normally keeps quiet about.
-- it only helps the dependencies anyway, so it is opt-in: xmake f --ccache=y
set_config("ccache", false)

-- all packages are defined in dependencies/xmake.lua, so there is no need to
-- fetch the official package index, and they are kept inside the build directory
set_policy("network.mode", "private")
set_policy("package.install_locally", true)

add_rules("plugin.compile_commands.autoupdate", { outputdir = "$(builddir)", lsp = "clangd" })

-- <-- policies

-- build modes -->

if is_mode("debug") then
    set_symbols("debug")
    set_optimize("none")
elseif is_mode("releasedbg") then
    set_symbols("debug")
    set_optimize("fastest")
elseif is_mode("release") then
    set_optimize("fastest")
    set_strip("debug")
end

set_languages("gnu23", "c++26")

-- shared between the kernel and the host tool that generates its symbol table
add_defines("KSYM_NAME_LEN=" .. ((is_mode("debug") or has_config("ubsan")) and 4096 or 2048))

-- <-- build modes

-- nothing here belongs in /usr/local, which is where xmake installs to by
-- default. use `xmake install -o <sysroot>`
set_installdir("$(builddir)/install")

includes("dependencies")
includes("kernel")
includes("modules")
