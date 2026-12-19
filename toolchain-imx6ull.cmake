#
# CMake toolchain file for NXP i.MX6ULL (Cortex-A7) embedded Linux.
#
# Author: wjian
# Date: 2026-01-16
# Version: v1.1
#

cmake_minimum_required(VERSION 3.16)

# ===========================================================================
# Include Guard (prevent multiple inclusions)
# ===========================================================================
# Toolchain files may be processed multiple times during CMake configuration.
# This guard ensures one-time initialization of cached variables.
include_guard(GLOBAL)

# ===========================================================================
# Section 1: Basic System Configuration
# ===========================================================================
set(CMAKE_SYSTEM_NAME Linux)
set(CMAKE_SYSTEM_PROCESSOR arm)
set(CMAKE_SYSTEM_VERSION 1)

# ===========================================================================
# Section 2: SDK Path Detection (Environment Variable Priority)
# ===========================================================================
# Priority: ENV{IMX6ULL_SDK_ROOT} > ENV{SDK_ROOT} > Hardcoded Default

if (DEFINED ENV{IMX6ULL_SDK_ROOT})
    set(SDK_ROOT_PATH "$ENV{IMX6ULL_SDK_ROOT}")
else ()
    set(SDK_ROOT_PATH "/opt/fsl-imx-fb/6.1-mickledore/sysroots")
endif ()

set(HOST_SYSROOT "${SDK_ROOT_PATH}/x86_64-pokysdk-linux")
set(TARGET_SYSROOT "${SDK_ROOT_PATH}/cortexa7t2hf-neon-poky-linux-gnueabi")

# ===========================================================================
# Section 3: Sysroot Integrity Validation
# ===========================================================================
# Check SDK root exists
if (NOT EXISTS "${SDK_ROOT_PATH}")
    message(FATAL_ERROR "[Toolchain] SDK root not found! Path: ${SDK_ROOT_PATH}
   Suggested fixes:
   1. Install the Yocto SDK: ./fsl-imx-fb-*.sh
   2. Set environment variable: export IMX6ULL_SDK_ROOT=/path/to/sysroots
   3. Source the SDK environment: source /opt/fsl-imx-fb/*/environment-setup-*
")
endif ()

# Check target sysroot
if (NOT EXISTS "${TARGET_SYSROOT}")
    # Try to find alternative sysroot (different FPU configurations)
    file(GLOB POSSIBLE_SYSROOTS "${SDK_ROOT_PATH}/cortexa7*")
    if (POSSIBLE_SYSROOTS)
        list(GET POSSIBLE_SYSROOTS 0 FOUND_SYSROOT)
        message(WARNING "[Toolchain] Expected sysroot not found, but found alternative:
   Expected: ${TARGET_SYSROOT}
   Found:    ${FOUND_SYSROOT}
   
   Consider updating TARGET_SYSROOT or using the found path.")
    endif ()
    message(FATAL_ERROR "[Toolchain] Target sysroot not found: ${TARGET_SYSROOT}")
endif ()

# Check host sysroot
if (NOT EXISTS "${HOST_SYSROOT}")
    message(FATAL_ERROR "[Toolchain] Host sysroot not found: ${HOST_SYSROOT}")
endif ()

# Verify essential sysroot components
set(_SYSROOT_CHECK_PATHS
        "${TARGET_SYSROOT}/usr/include"
        "${TARGET_SYSROOT}/usr/lib"
        "${HOST_SYSROOT}/usr/bin"
)
foreach (_check_path IN LISTS _SYSROOT_CHECK_PATHS)
    if (NOT EXISTS "${_check_path}")
        message(WARNING "[Toolchain] Sysroot may be incomplete, missing: ${_check_path}")
    endif ()
endforeach ()

set(CMAKE_SYSROOT "${TARGET_SYSROOT}")

# ===========================================================================
# Section 4: Compiler Discovery and Validation
# ===========================================================================
set(TOOLCHAIN_PREFIX "arm-poky-linux-gnueabi-")
set(TOOLCHAIN_BIN_DIR "${HOST_SYSROOT}/usr/bin/arm-poky-linux-gnueabi")

# Check toolchain bin directory
if (NOT EXISTS "${TOOLCHAIN_BIN_DIR}")
    message(FATAL_ERROR "
[Toolchain] Toolchain binary directory not found!
   Path: ${TOOLCHAIN_BIN_DIR}
   
   Did you source the SDK environment script?
   Run: source /opt/fsl-imx-fb/*/environment-setup-cortexa7*
")
endif ()

# Find compilers
find_program(CMAKE_C_COMPILER
        NAMES ${TOOLCHAIN_PREFIX}gcc
        PATHS ${TOOLCHAIN_BIN_DIR}
        NO_DEFAULT_PATH
)
find_program(CMAKE_CXX_COMPILER
        NAMES ${TOOLCHAIN_PREFIX}g++
        PATHS ${TOOLCHAIN_BIN_DIR}
        NO_DEFAULT_PATH
)
find_program(CMAKE_ASM_COMPILER
        NAMES ${TOOLCHAIN_PREFIX}gcc
        PATHS ${TOOLCHAIN_BIN_DIR}
        NO_DEFAULT_PATH
)

# Find auxiliary tools
find_program(CMAKE_AR NAMES ${TOOLCHAIN_PREFIX}ar PATHS ${TOOLCHAIN_BIN_DIR} NO_DEFAULT_PATH)
find_program(CMAKE_RANLIB NAMES ${TOOLCHAIN_PREFIX}ranlib PATHS ${TOOLCHAIN_BIN_DIR} NO_DEFAULT_PATH)
find_program(CMAKE_STRIP NAMES ${TOOLCHAIN_PREFIX}strip PATHS ${TOOLCHAIN_BIN_DIR} NO_DEFAULT_PATH)
find_program(CMAKE_OBJCOPY NAMES ${TOOLCHAIN_PREFIX}objcopy PATHS ${TOOLCHAIN_BIN_DIR} NO_DEFAULT_PATH)
find_program(CMAKE_OBJDUMP NAMES ${TOOLCHAIN_PREFIX}objdump PATHS ${TOOLCHAIN_BIN_DIR} NO_DEFAULT_PATH)
find_program(CMAKE_NM NAMES ${TOOLCHAIN_PREFIX}nm PATHS ${TOOLCHAIN_BIN_DIR} NO_DEFAULT_PATH)
find_program(CMAKE_READELF NAMES ${TOOLCHAIN_PREFIX}readelf PATHS ${TOOLCHAIN_BIN_DIR} NO_DEFAULT_PATH)

# Compiler existence validation with helpful error messages
if (NOT CMAKE_C_COMPILER)
    # List available compilers for debugging
    file(GLOB AVAILABLE_COMPILERS "${TOOLCHAIN_BIN_DIR}/*gcc*")
    message(FATAL_ERROR "[Toolchain] C compiler not found!
   Expected: ${TOOLCHAIN_PREFIX}gcc
   Search path: ${TOOLCHAIN_BIN_DIR}
   Available GCC variants: ${AVAILABLE_COMPILERS}")
endif ()

if (NOT CMAKE_CXX_COMPILER)
    message(FATAL_ERROR "[Toolchain] C++ compiler not found: ${TOOLCHAIN_PREFIX}g++")
endif ()

# ===========================================================================
# Section 5: Compiler Version Detection and Validation
# ===========================================================================
# Extract and validate GCC version
execute_process(
        COMMAND ${CMAKE_C_COMPILER} -dumpversion
        OUTPUT_VARIABLE GCC_VERSION
        OUTPUT_STRIP_TRAILING_WHITESPACE
        ERROR_QUIET
        RESULT_VARIABLE GCC_VERSION_RESULT
)

execute_process(
        COMMAND ${CMAKE_C_COMPILER} -dumpfullversion
        OUTPUT_VARIABLE GCC_FULL_VERSION
        OUTPUT_STRIP_TRAILING_WHITESPACE
        ERROR_QUIET
)

if (GCC_VERSION_RESULT EQUAL 0)
    # Version compatibility check
    if (GCC_VERSION VERSION_LESS "7.0")
        message(WARNING "[Toolchain] GCC ${GCC_VERSION} is outdated! Some C11/C17 features may not be fully supported. Consider upgrading to GCC 9+ for better standards compliance.")
    endif ()

    # Cache the version for use in CMakeLists.txt
    set(CROSS_GCC_VERSION "${GCC_FULL_VERSION}" CACHE STRING "Cross compiler GCC version")
else ()
    message(WARNING "[Toolchain] Could not determine GCC version")
endif ()

# Verify compiler can actually compile (quick sanity check)
execute_process(
        COMMAND ${CMAKE_C_COMPILER} --version
        OUTPUT_VARIABLE COMPILER_VERSION_OUTPUT
        ERROR_VARIABLE COMPILER_VERSION_ERROR
        RESULT_VARIABLE COMPILER_CHECK_RESULT
)

if (NOT COMPILER_CHECK_RESULT EQUAL 0)
    message(FATAL_ERROR "[Toolchain] Compiler verification failed! Command: ${CMAKE_C_COMPILER} --version Error: ${COMPILER_VERSION_ERROR} The compiler binary exists but cannot execute. Check library dependencies: ldd ${CMAKE_C_COMPILER}")
endif ()

# ===========================================================================
# Section 6: Architecture-Specific Compile Flags (User-Overridable)
# ===========================================================================
# These are CACHE variables, allowing users to override via:
#   cmake -DTARGET_CPU=cortex-a9 ...
# or in CMakePresets.json

set(TARGET_CPU "cortex-a7" CACHE STRING "Target CPU architecture")
set(TARGET_FPU "neon-vfpv4" CACHE STRING "Target FPU type (neon-vfpv4 for Cortex-A7)")
set(TARGET_FLOAT_ABI "hard" CACHE STRING "Float ABI: hard, soft, or softfp")
set(TARGET_ARM_MODE "arm" CACHE STRING "Instruction set: arm or thumb")

# Mark as advanced to avoid cluttering basic CMake GUI
mark_as_advanced(TARGET_CPU TARGET_FPU TARGET_FLOAT_ABI TARGET_ARM_MODE)

# Core architecture flags
set(ARCH_FLAGS "-mcpu=${TARGET_CPU} -mfpu=${TARGET_FPU} -mfloat-abi=${TARGET_FLOAT_ABI}")

# Initialize compiler flags (using INIT allows project to override)
set(CMAKE_C_FLAGS_INIT "${ARCH_FLAGS}")
set(CMAKE_CXX_FLAGS_INIT "${ARCH_FLAGS}")
set(CMAKE_ASM_FLAGS_INIT "${ARCH_FLAGS}")

# Build-type specific flags
set(CMAKE_C_FLAGS_DEBUG_INIT "-g3 -O0 -DDEBUG")
set(CMAKE_CXX_FLAGS_DEBUG_INIT "-g3 -O0 -DDEBUG")

set(CMAKE_C_FLAGS_RELEASE_INIT "-O2 -DNDEBUG -D_FORTIFY_SOURCE=2")
set(CMAKE_CXX_FLAGS_RELEASE_INIT "-O2 -DNDEBUG -D_FORTIFY_SOURCE=2")

set(CMAKE_C_FLAGS_RELWITHDEBINFO_INIT "-O2 -g -DNDEBUG")
set(CMAKE_CXX_FLAGS_RELWITHDEBINFO_INIT "-O2 -g -DNDEBUG")

set(CMAKE_C_FLAGS_MINSIZEREL_INIT "-Os -DNDEBUG")
set(CMAKE_CXX_FLAGS_MINSIZEREL_INIT "-Os -DNDEBUG")

# ===========================================================================
# Section 7: Linker Flags
# ===========================================================================
# Note: --sysroot is NOT needed here!
# CMake automatically adds --sysroot=${CMAKE_SYSROOT} when CMAKE_SYSROOT is set.
# Adding it manually causes duplicate flags and potential path issues.

# No custom linker flags needed for basic cross-compilation.
# Project-level CMakeLists.txt can add security hardening flags like:
#   -Wl,-z,relro,-z,now (full RELRO)
#   -Wl,--as-needed (reduce unnecessary dependencies)

# ===========================================================================
# Section 8: RPATH Configuration for Embedded Deployment
# ===========================================================================
# Configure RPATH for proper library resolution on target device.
# This ensures executables find shared libraries at runtime without
# requiring LD_LIBRARY_PATH to be set.

# Use RPATH instead of RUNPATH (RPATH takes precedence over LD_LIBRARY_PATH)
set(CMAKE_BUILD_RPATH_USE_ORIGIN ON)

# RPATH entries for installed binaries
# $ORIGIN allows relocatable installations
set(CMAKE_INSTALL_RPATH "$ORIGIN/../lib" CACHE STRING "Runtime library search path")

# Include build tree RPATH in installed binaries? (usually OFF for embedded)
set(CMAKE_BUILD_WITH_INSTALL_RPATH OFF)

# Don't strip RPATH during installation
set(CMAKE_INSTALL_RPATH_USE_LINK_PATH ON)

# ===========================================================================
# Section 9: Cross-Compilation Find Path Configuration
# ===========================================================================
set(CMAKE_FIND_ROOT_PATH ${CMAKE_SYSROOT} ${HOST_SYSROOT})
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)   # Programs: use host
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)    # Libraries: use target sysroot
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)    # Headers: use target sysroot
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)    # Packages: use target sysroot

# ===========================================================================
# Section 10: Miscellaneous Settings
# ===========================================================================
# Avoid try_run failures during cross-compilation
set(CMAKE_TRY_COMPILE_TARGET_TYPE STATIC_LIBRARY)

# Export compiler commands for IDE integration (clangd, etc.)
set(CMAKE_EXPORT_COMPILE_COMMANDS ON)

# ===========================================================================
# Section 11: Diagnostic Summary
# ===========================================================================
message(STATUS "-----------Build Information-----------")
message(STATUS "Target CPU     : ${TARGET_CPU}")
message(STATUS "Target FPU     : ${TARGET_FPU}")
message(STATUS "Float ABI      : ${TARGET_FLOAT_ABI}")
message(STATUS "GCC Version    : ${GCC_FULL_VERSION}")
message(STATUS "Sysroot        : ${CMAKE_SYSROOT}")
message(STATUS "Compiler       : ${CMAKE_C_COMPILER}")

