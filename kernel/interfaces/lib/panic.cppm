// Copyright (C) 2024-2026  ilobilo

export module lib:panic;

import system.cpu.regs;
import fmt;
import std;

import :string;

namespace lib
{
    constexpr std::string_view def_panic_msg {
        "an unfortunate occurrence, which was definitively supposed to have been avoided "
        "or precluded, has regrettably come to fruition in the present temporal reality."
    };

    [[noreturn]]
    void vpanic(
        std::size_t len, std::string_view fmt, fmt::format_args args,
        cpu::registers *regs, std::source_location location
    );

    template<typename ...Args>
    [[noreturn, gnu::cold, gnu::noinline]] void do_panic(
        cpu::registers *regs, fmt::format_string<Args...> fmt,
        std::source_location location, Args &&...args
    )
    {
        const auto len = fmt::formatted_size(fmt, std::forward<Args>(args)...);
        const std::string_view view { fmt.get().data(), fmt.get().size() };
        vpanic(len, view, fmt::make_format_args(args...), regs, location);
    }
} // namespace lib

export namespace lib
{
    void check_if_panicking(cpu::registers *regs);

    template<typename ...Args>
    [[gnu::always_inline]] constexpr void panic_if(
        bool cond, cpu::registers *regs,
        fmt_string_loc<Args...> fmt = def_panic_msg, Args &&...args
    )
    {
        if (cond) [[unlikely]]
            do_panic<Args...>(regs, fmt.fmt, fmt.location, std::forward<Args>(args)...);
    }

    template<typename ...Args>
    [[gnu::always_inline]] constexpr void panic_if(
        bool cond, fmt_string_loc<Args...> fmt = def_panic_msg, Args &&...args
    )
    {
        if (cond) [[unlikely]]
            do_panic<Args...>(nullptr, fmt.fmt, fmt.location, std::forward<Args>(args)...);
    }

    template<typename ...Args>
    [[noreturn, gnu::always_inline]] inline void panic(
        fmt_string_loc<Args...> fmt = def_panic_msg, Args &&...args
    )
    {
        do_panic<Args...>(nullptr, fmt.fmt, fmt.location, std::forward<Args>(args)...);
    }

    template<typename ...Args>
    [[noreturn, gnu::always_inline]] inline void panic(
        cpu::registers *regs, fmt_string_loc<Args...> fmt = def_panic_msg, Args &&...args
    )
    {
        do_panic<Args...>(regs, fmt.fmt, fmt.location, std::forward<Args>(args)...);
    }
} // export namespace lib
