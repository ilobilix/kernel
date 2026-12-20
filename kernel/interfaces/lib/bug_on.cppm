// Copyright (C) 2024-2026  ilobilo

export module lib:bug_on;

import std;

import :unused;
import :panic;

namespace lib
{
    constexpr std::string_view def_bug_on_msg { "BUG BUG BUG!!!!!" };
} // namespace lib

export namespace lib
{
    template<typename ...Args>
    [[gnu::always_inline]] inline constexpr void bug_on(
        bool cond, fmt_string_loc<Args...> fmt = def_bug_on_msg, Args &&...args
    )
    {
#if ILOBILIX_DEBUG
        panic_if(cond, nullptr, std::move(fmt), std::forward<Args>(args)...);
#else
        unused(cond, std::move(fmt), std::forward<Args>(args)...);
#endif
    }
} // export namespace lib
