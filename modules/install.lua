-- Copyright (C) 2024-2026  ilobilo

-- Installs loadable modules to <installdir>/usr/lib/modules/<release>,
-- together with the files that depmod and modprobe expect to find there.

import("version", { rootdir = path.join(os.projectdir(), "kernel") })

-- where the modules of this kernel are looked for
function directory(target)
    return path.join(target:installdir(), "usr", "lib", "modules", version.release())
end

function main(target)
    local installdir = directory(target)
    os.tryrm(installdir)
    os.mkdir(installdir)

    local order = { }
    for _, dep in ipairs(target:orderdeps()) do
        if dep:is_shared() and dep:values("module.name") then
            os.cp(dep:targetfile(), path.join(installdir, dep:filename()))
            table.insert(order, dep:filename() .. "\n")
        end
    end
    table.sort(order)
    io.writefile(path.join(installdir, "modules.order"), table.concat(order))

    local kernel = target:dep("kernel")
    os.cp(path.join(kernel:targetdir(), "modules.builtin"), path.join(installdir, "modules.builtin"))
    os.cp(path.join(kernel:targetdir(), "modules.builtin.modinfo"), path.join(installdir, "modules.builtin.modinfo"))
end
