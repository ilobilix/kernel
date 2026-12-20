// Copyright (C) 2024-2026  ilobilo

export module lib:time;

import std;

import :math;
import :types;

namespace
{
    constexpr std::uint64_t ns_max = std::numeric_limits<std::int64_t>::max();
    constexpr time_t sec_max = ns_max / 1'000'000'000ul;
} // namespace

export
{
    struct timeval
    {
        time_t tv_sec;
        suseconds_t tv_usec;

        static constexpr timeval from_ns(std::uint64_t ns)
        {
            return timeval {
                .tv_sec = static_cast<time_t>(ns / 1'000'000'000ul),
                .tv_usec = static_cast<suseconds_t>((ns % 1'000'000'000ul) / 1'000ul)
            };
        }

        constexpr bool valid(bool check_max = false) const
        {
            return tv_sec >= 0 && tv_usec >= 0 && tv_usec < 1'000'000l &&
                (!check_max || tv_sec < sec_max);
        }

        constexpr std::uint64_t to_ns() const
        {
            if (tv_sec >= sec_max)
                return ns_max;
            return (static_cast<std::uint64_t>(tv_sec) * 1'000'000'000ul) + (tv_usec * 1'000);
        }

        constexpr std::uint64_t to_ms() const
        {
            if (tv_sec >= sec_max)
                return ns_max / 1'000'000ul;
            return (static_cast<std::uint64_t>(tv_sec) * 1000ul) + (tv_usec / 1'000);
        }
    };

    struct itimerval
    {
        timeval it_interval;
        timeval it_value;

        constexpr bool valid(bool check_max = false) const
        {
            return it_value.valid(check_max) && it_interval.valid(check_max);
        }
    };

    struct timezone
    {
        int tz_minuteswest;
        int tz_dsttime;
    };

    struct timespec
    {
        time_t tv_sec;
        long tv_nsec;

        constexpr timespec() : tv_sec { 0 }, tv_nsec { 0 } { }

        constexpr timespec(time_t sec, long nsec)
            : tv_sec { sec }, tv_nsec { nsec } { }

        constexpr timespec(std::uint64_t ns)
            : tv_sec { static_cast<time_t>(ns / 1'000'000'000ul) },
              tv_nsec { static_cast<long>(ns % 1'000'000'000ul) } { }

        constexpr timespec(const timespec &other) = default;
        constexpr timespec(timespec &&other) = default;

        static constexpr timespec from_timeval(const timeval &tv)
        {
            return timespec { tv.tv_sec, static_cast<long>(tv.tv_usec) * 1'000 };
        }

        constexpr timespec &operator=(const timespec &other) = default;
        constexpr timespec &operator=(timespec &&other) = default;

        constexpr timespec &operator+=(const timespec &other)
        {
            tv_sec += other.tv_sec;
            tv_nsec += other.tv_nsec;
            if (tv_nsec >= 1'000'000'000)
            {
                tv_sec += tv_nsec / 1'000'000'000ul;
                tv_nsec = tv_nsec % 1'000'000'000ul;
            }
            return *this;
        }

        constexpr timespec &operator-=(const timespec &other)
        {
            tv_sec -= other.tv_sec;
            tv_nsec -= other.tv_nsec;
            if (tv_nsec < 0)
            {
                tv_sec -= 1 + ((-tv_nsec) / 1'000'000'000ul);
                tv_nsec = 1'000'000'000ul - ((-tv_nsec) % 1'000'000'000ul);
            }
            return *this;
        }

        constexpr timespec operator+(const timespec &other) const
        {
            timespec result = *this;
            result += other;
            return result;
        }

        constexpr timespec operator-(const timespec &other) const
        {
            timespec result = *this;
            result -= other;
            return result;
        }

        constexpr auto operator<=>(const timespec &other) const
        {
            if (tv_sec != other.tv_sec)
                return tv_sec <=> other.tv_sec;
            return tv_nsec <=> other.tv_nsec;
        }

        constexpr bool valid(bool check_max = false) const
        {
            return tv_sec >= 0 && tv_nsec >= 0 && tv_nsec < 1'000'000'000l &&
                (!check_max || tv_sec < sec_max);
        }

        constexpr std::uint64_t to_ns() const
        {
            if (tv_sec >= sec_max)
                return ns_max;
            return (static_cast<std::uint64_t>(tv_sec) * 1'000'000'000ul) + tv_nsec;
        }

        constexpr std::uint64_t to_ms() const
        {
            if (tv_sec >= sec_max)
                return ns_max / 1'000'000ul;
            return (static_cast<std::uint64_t>(tv_sec) * 1000ul) + (tv_nsec / 1'000'000);
        }

        constexpr timeval to_timeval() const
        {
            return timeval {
                .tv_sec = tv_sec,
                .tv_usec = static_cast<suseconds_t>(
                    lib::div_roundup(
                        static_cast<std::uint64_t>(tv_nsec), 1'000
                    )
                )
            };
        }
    };

    struct itimerspec
    {
        timespec interval; // period
        timespec value;    // expiration

        constexpr bool valid(bool check_max = false) const
        {
            return value.valid(check_max) && interval.valid(check_max);
        }
    };
} // export
