# Copyright (C) 2024-2026  ilobilo

cmake_minimum_required(VERSION 3.28)

project(ilobilix
    VERSION 0.0.1
    LANGUAGES CXX C ASM
)

set(CMAKE_PROJECT_LICENSE "EUPL-1.2")

set(CMAKE_EXPORT_COMPILE_COMMANDS ON)
# workaround to make modules and compile_commands.json work with clangd
set(CMAKE_CXX_COMPILE_OBJECT "${CMAKE_CXX_COMPILE_OBJECT} @<OBJECT>.modmap")

set(CMAKE_COLOR_DIAGNOSTICS ON)

set(CMAKE_CXX_STANDARD 26)
set(CMAKE_CXX_EXTENSIONS OFF)

if(CMAKE_VERSION VERSION_GREATER_EQUAL "4.5")
    set(ILOBILIX_AUTO_STD_MODULES ON)
    set(CMAKE_CXX_STDLIB_MODULES_JSON "${CMAKE_BINARY_DIR}/libstdc++.modules.json")
else()
    set(ILOBILIX_AUTO_STD_MODULES OFF)
endif()

set(CMAKE_C_STANDARD 23)
set(CMAKE_C_EXTENSIONS ON)

set(INTERNAL_MODULE_TARGETS)
set(INTERNAL_MODULE_OBJECTS)

set(EXTERNAL_MODULE_TARGETS)
set(EXTERNAL_MODULE_OBJECTS)

add_subdirectory("${CMAKE_CURRENT_SOURCE_DIR}/dependencies/kallsyms")
add_subdirectory("${CMAKE_CURRENT_SOURCE_DIR}/dependencies")

if(ILOBILIX_AUTO_STD_MODULES)
    foreach(_inc IN LISTS DEPENDENCY_INCLUDES)
        add_compile_options("$<$<COMPILE_LANGUAGE:CXX>:-isystem${_inc}>")
    endforeach()
endif()

add_subdirectory("${CMAKE_CURRENT_SOURCE_DIR}/kernel/interfaces")

add_custom_target(
    generate_git_version
    ALL
    COMMAND ${CMAKE_COMMAND}
        -DSRC_DIR=${CMAKE_SOURCE_DIR}
        -DBIN_DIR=${CMAKE_BINARY_DIR}
        -DPROJECT_VERSION=${PROJECT_VERSION}
        -P ${CMAKE_SOURCE_DIR}/cmake/git-version.cmake
    BYPRODUCTS ${CMAKE_BINARY_DIR}/generated/version.h
)

add_subdirectory("${CMAKE_CURRENT_SOURCE_DIR}/modules")
add_subdirectory("${CMAKE_CURRENT_SOURCE_DIR}/kernel/source")
