-- Copyright (C) 2024-2026  ilobilo

-- Links the kernel image.
--
-- The image contains a table of its own symbols (kallsyms). The table can
-- only be generated from a linked image, and embedding it moves the symbols
-- that are placed after it, so the kernel is linked several times, each time
-- with the table of the previous image, until the table matches the image
-- it is in. That normally takes three links.

import("core.base.option")
import("core.project.depend")
import("core.tool.compiler")
import("core.tool.linker")
import("utils.progress")

-- more passes than this means that the symbol table never settles
local max_passes = 6

function _tool(target, kind)
    return assert(target:tool(kind), "%s not found", kind)
end

-- loadable modules, which are not part of the image
function _loadable_modules(target)
    local modules = { }
    for _, dep in ipairs(target:orderdeps()) do
        if dep:is_shared() and dep:values("module.name") then
            table.insert(modules, dep)
        end
    end
    return modules
end

-- built-in modules, whose objects are linked into the image
function _builtin_modules(target)
    local modules = { }
    for _, dep in ipairs(target:orderdeps()) do
        if dep:is_object() and dep:values("module.name") then
            table.insert(modules, dep)
        end
    end
    return modules
end

-- Loadable modules are resolved against the symbols of the running kernel, so
-- everything that they need has to be in the image, even if the kernel itself
-- does not use it: an unused member of a static library is not linked, and
-- unused code is removed when lto is enabled.
-- Returns the linker flags that keep those symbols.
function _retain_symbols(target, modules, workdir)
    if #modules == 0 then
        return { }
    end

    local files = { }
    for _, module in ipairs(modules) do
        table.insert(files, module:targetfile())
    end

    local needed = { }
    local output = os.iorunv(_tool(target, "nm"), table.join("--undefined-only", "--format=posix", files))
    for _, line in ipairs(output:split("\n", { plain = true })) do
        local name = line:match("^(%S+) U")
        if name then
            needed[name] = true
        end
    end

    local lines = { }
    for _, name in ipairs(table.orderkeys(needed)) do
        table.insert(lines, "--undefined=" .. name)
    end

    local responsefile = path.join(workdir, "retain.rsp")
    io.writefile(responsefile, table.concat(lines, "\n") .. "\n")
    return { "-Wl,@" .. responsefile }
end

-- write the sorted list of symbols of an image, System.map style
function _symbol_map(target, image, mapfile)
    local listing = mapfile .. ".nm"
    os.vrunv(_tool(target, "nm"), { "-n", image }, { stdout = listing })
    os.vrunv("sed", { "-f", path.join(os.projectdir(), "misc", "mksysmap"), listing }, { stdout = mapfile })
    os.rm(listing)
end

-- compile the symbol table that describes the given symbol map
function _symbol_table(target, mapfile, objectfile)
    local sourcefile = objectfile:gsub("%.o$", ".S")
    os.vrunv(target:dep("kallsyms"):targetfile(), { "--all-symbols", mapfile }, { stdout = sourcefile })
    compiler.compile(sourcefile, objectfile, { target = target })
end

function _link(target, linkinst, linkflags, objectfiles, workdir)
    local image = path.join(workdir, "image")
    local map = path.join(workdir, "symbols.0")
    io.writefile(map, "")

    for pass = 1, max_passes do
        local table_object = path.join(workdir, "kallsyms." .. pass .. ".o")
        _symbol_table(target, map, table_object)

        local objects = table.join(objectfiles, table_object)
        if option.get("verbose") then
            print(linkinst:linkcmd(objects, image, { linkflags = linkflags, rawargs = true }))
        end
        assert(linkinst:link(objects, image, { linkflags = linkflags }))

        local previous = map
        map = path.join(workdir, "symbols." .. pass)
        _symbol_map(target, image, map)

        if io.readfile(map) == io.readfile(previous) then
            vprint("symbol table settled after %d passes", pass)
            return image, map
        end
    end
    raise("the symbol table of %s did not settle in %d passes", target:filename(), max_passes)
end

-- modules.builtin and modules.builtin.modinfo, which depmod and modprobe use
-- to tell that a module is already part of the kernel
function _describe_builtin_modules(target, modules)
    local names = { }
    for _, module in ipairs(modules) do
        table.insert(names, module:values("module.name") .. ".ko\n")
    end
    table.sort(names)
    io.writefile(path.join(target:targetdir(), "modules.builtin"), table.concat(names))

    local modinfo = path.join(target:targetdir(), "modules.builtin.modinfo")
    if #modules > 0 then
        os.vrunv(_tool(target, "objcopy"), { "--dump-section", ".modinfo=" .. modinfo, target:targetfile() })
    else
        io.writefile(modinfo, "")
    end
end

function main(target, opt)
    local loadable = _loadable_modules(target)
    local builtin = _builtin_modules(target)

    local linkinst = linker.load(target:kind(), target:sourcekinds(), { target = target })
    local linkflags = linkinst:linkflags({ target = target })
    local objectfiles = target:objectfiles()

    -- everything that the image is made of
    local depfiles = table.join(
        objectfiles,
        target:data("linkdepfiles") or { },
        target:dep("kallsyms"):targetfile(),
        path.join(os.projectdir(), "misc", "mksysmap")
    )
    for _, dep in ipairs(target:orderdeps()) do
        if dep:is_static() or (dep:is_shared() and dep:values("module.name")) then
            table.insert(depfiles, dep:targetfile())
        end
    end

    depend.on_changed(function ()
        progress.show(opt.progress, "${color.build.target}linking.$(mode) %s", target:filename())

        local workdir = path.join(target:autogendir(), "link")
        os.tryrm(workdir)
        os.mkdir(workdir)
        os.mkdir(target:targetdir())

        local flags = table.join(linkflags, _retain_symbols(target, loadable, workdir))
        local image, map = _link(target, linkinst, flags, objectfiles, workdir)

        os.mv(image, target:targetfile())
        os.cp(map, path.join(target:targetdir(), target:basename() .. ".syms"))
        _describe_builtin_modules(target, builtin)
    end, {
        dependfile = target:dependfile(),
        lastmtime = os.mtime(target:targetfile()),
        changed = target:is_rebuilt(),
        files = depfiles,
        values = { linkinst:program(), linkflags }
    })
end
