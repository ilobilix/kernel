-- Copyright (C) 2024-2026  ilobilo

-- Decides what a target is linked from, and in which order.
--
-- Static constructors run in link order, and they register initgraph tasks.
-- Tasks that do not depend on each other run in the order that they were
-- registered in, so the link order decides how the kernel boots. It has
-- always been the one below and the kernel relies on it, which is why it is
-- spelled out here instead of being whatever order the files were found in:
--
--   1. generic sources
--   2. sources for the target architecture
--   3. remaining sources of the project (arch/arch.cppm)
--   4. sources of dependencies (the std module)
--   5. built-in modules: generic ones first, then by name
--
-- In every group c++ module interfaces come after other sources, and files
-- of the same kind are sorted by path.

import("core.project.config")

-- the < operator compares strings by the rules of the locale of the user
function _bytes_less(a, b)
    for i = 1, math.min(#a, #b) do
        local x, y = a:byte(i), b:byte(i)
        if x ~= y then
            return x < y
        end
    end
    return #a < #b
end

function _less(a, b)
    for i = 1, #a do
        if a[i] ~= b[i] then
            if type(a[i]) == "string" then
                return _bytes_less(a[i], b[i])
            end
            return a[i] < b[i]
        end
    end
    return false
end

function _is_inside(file, dir)
    return not path.relative(path.absolute(file), path.absolute(dir)):startswith("..")
end

-- sort key of a source file: { group, is interface, path }
function _source_key(target, sourcefile)
    local file = path.unix(path.relative(path.absolute(sourcefile), os.projectdir()))
    local group
    if _is_inside(sourcefile, config.builddir()) or not _is_inside(sourcefile, os.projectdir()) then
        group = 4
    elseif file:find("/arch/" .. target:arch() .. "/", 1, true) then
        group = 2
    elseif file:find("/arch/", 1, true) then
        group = 3
    else
        group = 1
    end
    return { group, path.extension(file) == ".cppm" and 1 or 0, file }
end

function _add_keys(keys, target, prefix)
    for _, sourcefile in ipairs(target:sourcefiles()) do
        local key = table.join(prefix, _source_key(target, sourcefile))
        -- the same file can be known by its absolute or its relative path
        keys[target:objectfile(sourcefile)] = key
        keys[target:objectfile(path.relative(path.absolute(sourcefile), os.projectdir()))] = key
    end
end

function main(target)
    local keys = { }
    _add_keys(keys, target, { 0, "" })

    -- objects of built-in modules are linked into the kernel
    local foreign = { }
    for _, dep in ipairs(target:orderdeps()) do
        if dep:is_object() and dep:values("module.name") then
            local generic = dep:values("module.group") == "noarch"
            _add_keys(keys, dep, { generic and 1 or 2, dep:values("module.name") })
        else
            table.insert(foreign, dep:objectdir())
        end
    end

    -- xmake adds the objects of the std module to everything that imports
    -- it. they are part of the interfaces library, which the kernel links,
    -- and nothing else should get a second copy of them
    local objectfiles = target:objectfiles()
    table.remove_if(objectfiles, function (_, objectfile)
        if keys[objectfile] then
            return false
        end
        for _, objectdir in ipairs(foreign) do
            if _is_inside(objectfile, objectdir) then
                return true
            end
        end
        raise("%s: do not know where to link %s", target:name(), objectfile)
    end)

    table.sort(objectfiles, function (a, b)
        return _less(keys[a], keys[b])
    end)
end
