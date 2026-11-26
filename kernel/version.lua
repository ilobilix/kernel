-- Copyright (C) 2024-2026  ilobilo

import("core.project.config")
import("core.project.project")

-- commit that is being built, or an empty string outside of a git checkout
function commit()
    local hash = try { function ()
        return os.iorunv("git", { "rev-parse", "--short", "HEAD" }, { curdir = os.projectdir() })
    end }
    return hash and hash:trim() or ""
end

-- what the kernel reports as its release, and where it looks for its modules
function release()
    local hash = commit()
    return project.version() .. (#hash > 0 and ("-" .. hash) or "")
end

-- generates version.h. it is checked on every build, but only written when
-- it changes, to not recompile everything that includes it for nothing
function main(target)
    local header = path.join(config.builddir(), "generated", "version.h")
    local content = format(
        "#pragma once\n#define ILOBILIX_COMMIT \"%s\"\n#define ILOBILIX_RELEASE \"%s\"\n",
        commit(), release()
    )
    if not os.isfile(header) or io.readfile(header) ~= content then
        print("updating version.h: %s", release())
        io.writefile(header, content)
    end
end
