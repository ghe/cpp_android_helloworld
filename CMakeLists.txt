cmake_minimum_required(VERSION 3.20)

# ============================================================================
# Early NDK Detection (before project() - required for toolchain)
# ============================================================================
# This minimal detection runs before project() so we can set CMAKE_TOOLCHAIN_FILE
# Full validation happens later in AndroidPrerequisites.cmake

# Helper function for early error reporting
function(_android_early_error)
    message("")
    message("======================================================================")
    message("BUILD CONFIGURATION ERROR (early detection)")
    message("======================================================================")
    message("")
    foreach(line ${ARGN})
        message("${line}")
    endforeach()
    message("")
    message("----------------------------------------------------------------------")
    message("Environment variables:")
    if(DEFINED ENV{ANDROID_SDK_ROOT})
        message("  ANDROID_SDK_ROOT: $ENV{ANDROID_SDK_ROOT}")
    else()
        message("  ANDROID_SDK_ROOT: (not set)")
    endif()
    if(DEFINED ENV{ANDROID_HOME})
        message("  ANDROID_HOME:     $ENV{ANDROID_HOME}")
    else()
        message("  ANDROID_HOME:     (not set)")
    endif()
    if(DEFINED ENV{ANDROID_NDK_ROOT})
        message("  ANDROID_NDK_ROOT: $ENV{ANDROID_NDK_ROOT}")
    else()
        message("  ANDROID_NDK_ROOT: (not set)")
    endif()
    message("======================================================================")
    message("")
    message(FATAL_ERROR "Cannot proceed without Android SDK/NDK")
endfunction()

# SDK detection priority chain
set(_SDK_PATH "")
set(_SDK_SOURCE "")

if(ANDROID_SDK_ROOT AND IS_ABSOLUTE "${ANDROID_SDK_ROOT}")
    set(_SDK_PATH "${ANDROID_SDK_ROOT}")
    set(_SDK_SOURCE "CLI option -DANDROID_SDK_ROOT")
elseif(DEFINED ENV{ANDROID_SDK_ROOT} AND IS_ABSOLUTE "$ENV{ANDROID_SDK_ROOT}")
    set(_SDK_PATH "$ENV{ANDROID_SDK_ROOT}")
    set(_SDK_SOURCE "environment ANDROID_SDK_ROOT")
elseif(DEFINED ENV{ANDROID_HOME} AND IS_ABSOLUTE "$ENV{ANDROID_HOME}")
    set(_SDK_PATH "$ENV{ANDROID_HOME}")
    set(_SDK_SOURCE "environment ANDROID_HOME")
elseif(EXISTS "/opt/android-sdk")
    set(_SDK_PATH "/opt/android-sdk")
    set(_SDK_SOURCE "default location")
endif()

if(NOT _SDK_PATH)
    _android_early_error(
        "ERROR: Android SDK Not Found"
        "  Could not locate Android SDK in any standard location"
        ""
        "  Suggestion: Set ANDROID_SDK_ROOT environment variable:"
        "    export ANDROID_SDK_ROOT=/path/to/android-sdk"
        ""
        "  Or pass to cmake:"
        "    cmake -DANDROID_SDK_ROOT=/path/to/android-sdk -B build"
        ""
        "  Install Android SDK from:"
        "    https://developer.android.com/studio#command-tools"
    )
endif()

if(NOT EXISTS "${_SDK_PATH}")
    _android_early_error(
        "ERROR: Android SDK Path Invalid"
        "  Path does not exist: ${_SDK_PATH}"
        "  (from ${_SDK_SOURCE})"
        ""
        "  Suggestion: Verify the SDK is installed at this location"
    )
endif()

# NDK detection priority chain
set(_NDK_PATH "")
set(_NDK_SOURCE "")

if(ANDROID_NDK_ROOT AND IS_ABSOLUTE "${ANDROID_NDK_ROOT}")
    set(_NDK_PATH "${ANDROID_NDK_ROOT}")
    set(_NDK_SOURCE "CLI option -DANDROID_NDK_ROOT")
elseif(DEFINED ENV{ANDROID_NDK_ROOT} AND IS_ABSOLUTE "$ENV{ANDROID_NDK_ROOT}")
    set(_NDK_PATH "$ENV{ANDROID_NDK_ROOT}")
    set(_NDK_SOURCE "environment ANDROID_NDK_ROOT")
else()
    # Scan for highest NDK version in SDK
    set(_BEST_NDK_MAJOR 0)
    set(_DISCOVERED_NDKS "")

    if(EXISTS "${_SDK_PATH}/ndk")
        file(GLOB _NDK_DIRS "${_SDK_PATH}/ndk/*")
        foreach(_DIR ${_NDK_DIRS})
            if(IS_DIRECTORY "${_DIR}" AND EXISTS "${_DIR}/source.properties")
                file(READ "${_DIR}/source.properties" _PROPS)
                if(_PROPS MATCHES "Pkg\\.Revision[ ]*=[ ]*([0-9]+)")
                    set(_VER "${CMAKE_MATCH_1}")
                    list(APPEND _DISCOVERED_NDKS "  ${_DIR} (r${_VER})")
                    if(_VER GREATER _BEST_NDK_MAJOR)
                        set(_BEST_NDK_MAJOR "${_VER}")
                        set(_NDK_PATH "${_DIR}")
                        set(_NDK_SOURCE "auto-detected in SDK (r${_VER})")
                    endif()
                endif()
            endif()
        endforeach()
    endif()

    # Fallback to legacy ndk-bundle
    if(NOT _NDK_PATH AND EXISTS "${_SDK_PATH}/ndk-bundle")
        set(_NDK_PATH "${_SDK_PATH}/ndk-bundle")
        set(_NDK_SOURCE "SDK ndk-bundle (legacy)")
        if(EXISTS "${_NDK_PATH}/source.properties")
            file(READ "${_NDK_PATH}/source.properties" _PROPS)
            if(_PROPS MATCHES "Pkg\\.Revision[ ]*=[ ]*([0-9]+)")
                list(APPEND _DISCOVERED_NDKS "  ${_NDK_PATH} (r${CMAKE_MATCH_1}) [legacy]")
            endif()
        endif()
    endif()
endif()

if(NOT _NDK_PATH)
    set(_ERR_MSG
        "ERROR: Android NDK Not Found"
        "  Could not locate Android NDK"
        ""
        "  Suggestion: Install NDK with sdkmanager:"
        "    sdkmanager --install \"ndk;27.2.12479018\""
        ""
        "  Or set ANDROID_NDK_ROOT environment variable:"
        "    export ANDROID_NDK_ROOT=/path/to/ndk"
        ""
        "  SDK location: ${_SDK_PATH}"
    )
    if(_DISCOVERED_NDKS)
        list(APPEND _ERR_MSG "" "  NDKs found in SDK:")
        foreach(_ndk ${_DISCOVERED_NDKS})
            list(APPEND _ERR_MSG "${_ndk}")
        endforeach()
    else()
        list(APPEND _ERR_MSG "" "  No NDKs found in ${_SDK_PATH}/ndk/")
    endif()
    _android_early_error(${_ERR_MSG})
endif()

if(NOT EXISTS "${_NDK_PATH}")
    _android_early_error(
        "ERROR: Android NDK Path Invalid"
        "  Path does not exist: ${_NDK_PATH}"
        "  (from ${_NDK_SOURCE})"
        ""
        "  Suggestion: Verify the NDK is installed at this location"
    )
endif()

# Verify NDK has toolchain file
if(NOT EXISTS "${_NDK_PATH}/build/cmake/android.toolchain.cmake")
    _android_early_error(
        "ERROR: NDK Toolchain Missing"
        "  ${_NDK_PATH}/build/cmake/android.toolchain.cmake not found"
        ""
        "  The NDK appears incomplete or corrupted."
        ""
        "  Suggestion: Reinstall NDK:"
        "    sdkmanager --install \"ndk;27.2.12479018\""
    )
endif()

# Set toolchain file
set(CMAKE_TOOLCHAIN_FILE "${_NDK_PATH}/build/cmake/android.toolchain.cmake"
    CACHE PATH "Android toolchain file" FORCE)

# Android-specific settings (must be set before project())
set(ANDROID_ABI "arm64-v8a" CACHE STRING "Android ABI")
set(ANDROID_STL "c++_shared" CACHE STRING "Android STL")

# Quick API level detection for toolchain
set(_API_LEVEL 26)
if(EXISTS "${_SDK_PATH}/platforms")
    file(GLOB _PLATFORMS "${_SDK_PATH}/platforms/android-*")
    foreach(_PLAT ${_PLATFORMS})
        get_filename_component(_NAME "${_PLAT}" NAME)
        string(REGEX REPLACE "^android-" "" _API "${_NAME}")
        if(_API MATCHES "^[0-9]+$" AND _API GREATER _API_LEVEL)
            set(_API_LEVEL ${_API})
        endif()
    endforeach()
endif()

set(ANDROID_PLATFORM "android-${_API_LEVEL}" CACHE STRING "Android platform")

# ============================================================================
# Project Definition
# ============================================================================
project(helloworld LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# ============================================================================
# Full Prerequisites Validation
# ============================================================================
include(cmake/AndroidPrerequisites.cmake)
android_detect_prerequisites()
android_add_check_target()

# ============================================================================
# Native Library
# ============================================================================
add_library(helloworld SHARED
    src/main.cpp
)

target_link_libraries(helloworld
    android
    log
)

# Ensure symbols are exported
target_compile_options(helloworld PRIVATE -fvisibility=default)

# ============================================================================
# APK Packaging
# ============================================================================
include(cmake/AndroidAPK.cmake)

android_add_apk(
    TARGET apk
    PACKAGE_NAME "com.example.helloworld"
    APP_NAME "HelloWorld"
    VERSION_CODE 1
    VERSION_NAME "1.0"
    NATIVE_LIB helloworld
)

# ============================================================================
# Summary
# ============================================================================
message(STATUS "")
message(STATUS "Build configuration:")
message(STATUS "  ABI:          ${ANDROID_ABI}")
message(STATUS "  STL:          ${ANDROID_STL}")
message(STATUS "  Platform:     ${ANDROID_PLATFORM}")
message(STATUS "  APK output:   ${CMAKE_BINARY_DIR}/HelloWorld.apk")
message(STATUS "")
message(STATUS "Build targets:")
message(STATUS "  cmake --build build              # Build signed APK (default)")
message(STATUS "  cmake --build build --target test    # Run health checks")
message(STATUS "  cmake --build build --target deploy  # Install via adb")
message(STATUS "  cmake --build build --target run     # Start app")
message(STATUS "  cmake --build build --target logcat  # View logs")
message(STATUS "")
