// Copyright (C) 2024-2026  ilobilo

export module lib:trace;

import std;

import :log;

export namespace lib
{
    void trace(log::level prefix, std::uintptr_t fp, std::uintptr_t ip);
} // export namespace lib
