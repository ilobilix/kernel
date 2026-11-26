-- Copyright (C) 2024-2026  ilobilo

-- removes loadable modules that are not built anymore, because the module
-- was deleted or because it became built-in
function main(target)
    local built = { }
    for _, dep in ipairs(target:orderdeps()) do
        if dep:values("module.name") then
            built[path.absolute(dep:targetfile())] = true
        end
    end

    local kernel = target:dep("kernel")
    for _, file in ipairs(os.files(path.join(kernel:targetdir(), "modules", "**.ko"))) do
        if not built[path.absolute(file)] then
            os.rm(file)
        end
    end
end
