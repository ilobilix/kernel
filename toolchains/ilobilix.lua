-- Copyright (C) 2024-2026  ilobilo

-- clang and lld for bare metal targets
-- only describes the target machine, everything else is set on the targets
toolchain("ilobilix")
    set_kind("standalone")
    set_description("LLVM toolchain for freestanding ilobilix code")

    set_toolset("cc", "clang")
    set_toolset("cxx", "clang++")
    set_toolset("as", "clang")
    set_toolset("ld", "clang++")
    set_toolset("sh", "clang++")
    set_toolset("ar", "llvm-ar")
    set_toolset("ranlib", "llvm-ranlib")
    set_toolset("strip", "llvm-strip")
    set_toolset("nm", "llvm-nm")
    set_toolset("objcopy", "llvm-objcopy")

    on_check(function (toolchain)
        import("lib.detect.find_tool")
        return find_tool("clang") and find_tool("ld.lld") and find_tool("llvm-ar")
    end)

    on_load(function (toolchain)
        local machine = { "--target=" .. toolchain:arch() .. "-elf" }
        local compile = {
            "-ffreestanding",
            "-nostdinc",
            "-mgeneral-regs-only"
        }

        if toolchain:is_arch("x86_64") then
            table.join2(compile, {
                "-march=x86-64",
                "-mcmodel=kernel",
                "-mno-mmx",
                "-mno-sse",
                "-mno-sse2",
                "-mno-80387",
                "-mskip-rax-setup",
                "-mno-red-zone",
                "-mstack-alignment=8"
            })
        elseif toolchain:is_arch("aarch64") then
            table.insert(compile, "-mcmodel=small")
        else
            raise("unsupported architecture: %s", toolchain:arch())
        end

        local link = {
            "-fuse-ld=lld",
            "-nostdlib",
            "-Wl,-znoexecstack",
            "-Wl,-zmax-page-size=0x1000"
        }

        for _, flags in ipairs({ "cxflags", "asflags" }) do
            toolchain:add(flags, machine, compile)
        end
        for _, flags in ipairs({ "ldflags", "shflags" }) do
            toolchain:add(flags, machine, link)
        end
        toolchain:add("ldflags", "-static", "-Wl,-static")
        -- the bare metal driver ignores -shared, so it is given to the linker directly
        toolchain:add("shflags", "-Wl,-shared")
    end)
toolchain_end()
