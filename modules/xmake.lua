-- Copyright (C) 2024-2026  ilobilo

-- Kernel modules (not to be confused with c++ modules).
--
-- Every directory in modules/noarch and modules/<arch> that has sources in
-- it is a module, named after the directory. No registration is needed.
--
-- A module is built into the kernel image, unless its directory contains a
-- file called EXTERNAL. Then it becomes a loadable <name>.ko instead.

local arch = get_config("arch") or "x86_64"

-- all loadable modules
target("modules")
    set_kind("phony")
    -- the kernel describes the modules that are built into it
    add_deps("kernel", { inherit = false })

    -- a module that was removed or became built-in leaves its .ko behind
    on_build("cleanup")

    on_install("install")
    on_uninstall(function (target)
        import("install")
        os.tryrm(install.directory(target))
    end)
target_end()

for _, group in ipairs({ "noarch", arch }) do
    for _, dir in ipairs(os.dirs(path.join(os.scriptdir(), group, "*"))) do
        local name = path.filename(dir)
        local sources = { }
        for _, extension in ipairs({ "cpp", "cppm", "c", "S" }) do
            table.join2(sources, os.files(path.join(dir, "**." .. extension)))
        end

        if #sources > 0 then
            local loadable = os.isfile(path.join(dir, "EXTERNAL"))

            target("module." .. name)
                set_default(false)
                set_group("modules")
                set_values("module.name", name)
                set_values("module.group", group)
                add_rules("link.objects")

                add_files(sources)
                add_forceincludes(path.join(os.scriptdir(), "module.h"), { sourcekinds = "cxx" })
                add_defines("__ILOBILIX_MODULE__=" .. name:gsub("[^%w_]", "_"))

                if loadable then
                    set_kind("shared")
                    set_filename(name .. ".ko")
                    set_targetdir("$(builddir)/$(plat)/$(arch)/$(mode)/modules/" .. group)

                    -- only the interfaces are imported. the code behind them
                    -- is in the kernel and is resolved when the module is loaded
                    add_deps("freestanding")
                    add_deps("interfaces", { inherit = false })

                    add_defines("__ILOBILIX_EXTERNAL_MODULE__=1")
                    add_cxflags("-fno-plt")
                    if is_arch("x86_64") then
                        add_cxflags("-masm=intel")
                        add_asflags("-masm=intel")
                    end
                    add_files("module.ld")
                else
                    set_kind("object")
                    add_deps("interfaces")
                end
            target_end()

            -- the kernel waits for loadable modules to know what they need from it
            target("kernel")
                add_deps("module." .. name, { inherit = not loadable })
            target_end()

            if loadable then
                target("modules")
                    add_deps("module." .. name, { inherit = false })
                target_end()
            end
        end
    end
end
