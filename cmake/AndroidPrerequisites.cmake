# AndroidPrerequisites.cmake
# Comprehensive SDK/NDK detection with robust error reporting
# Matches the validation level of the Zig helloworld build system

# ============================================================================
# Minimum Requirements
# ============================================================================
set(ANDROID_MIN_API_LEVEL 26 CACHE STRING "Minimum Android API level")
set(ANDROID_MIN_NDK_MAJOR 25 CACHE STRING "Minimum NDK major version")
set(ANDROID_MIN_BUILD_TOOLS_MAJOR 30 CACHE STRING "Minimum build-tools major version")
set(ANDROID_MIN_JAVA_VERSION 11 CACHE STRING "Minimum Java version")

# ============================================================================
# Error Collection
# ============================================================================
set(ANDROID_PREREQ_ERRORS "" CACHE INTERNAL "Collected prerequisite errors")
set(ANDROID_PREREQ_WARNINGS "" CACHE INTERNAL "Collected prerequisite warnings")

function(android_add_error component message suggestion)
    set(ANDROID_PREREQ_ERRORS "${ANDROID_PREREQ_ERRORS}
ERROR: ${component}
  ${message}

  Suggestion: ${suggestion}
" CACHE INTERNAL "")
endfunction()

function(android_add_warning message)
    set(ANDROID_PREREQ_WARNINGS "${ANDROID_PREREQ_WARNINGS}${message}\n" CACHE INTERNAL "")
endfunction()

# ============================================================================
# Version Parsing Utilities
# ============================================================================

# Parse major version from "X.Y.Z" string
function(android_parse_major_version version_str out_major)
    string(REGEX MATCH "^([0-9]+)" match "${version_str}")
    if(match)
        set(${out_major} "${CMAKE_MATCH_1}" PARENT_SCOPE)
    else()
        set(${out_major} "0" PARENT_SCOPE)
    endif()
endfunction()

# Parse NDK version from source.properties (Pkg.Revision = X.Y.Z)
function(android_parse_ndk_version properties_file out_major out_full)
    set(${out_major} "0" PARENT_SCOPE)
    set(${out_full} "" PARENT_SCOPE)

    if(NOT EXISTS "${properties_file}")
        return()
    endif()

    file(READ "${properties_file}" content)
    if(content MATCHES "Pkg\\.Revision[ ]*=[ ]*([0-9]+\\.[0-9]+\\.[0-9]+)")
        set(${out_full} "${CMAKE_MATCH_1}" PARENT_SCOPE)
        string(REGEX MATCH "^([0-9]+)" major "${CMAKE_MATCH_1}")
        set(${out_major} "${major}" PARENT_SCOPE)
    endif()
endfunction()

# Parse Java version from "java -version" output
function(android_parse_java_version version_output out_major)
    # Handles: "openjdk version "17.0.1"" or "java version "1.8.0_292""
    if(version_output MATCHES "version \"([0-9]+)")
        set(ver "${CMAKE_MATCH_1}")
        # Handle 1.8 style versions
        if(ver STREQUAL "1" AND version_output MATCHES "version \"1\\.([0-9]+)")
            set(ver "${CMAKE_MATCH_1}")
        endif()
        set(${out_major} "${ver}" PARENT_SCOPE)
    else()
        set(${out_major} "0" PARENT_SCOPE)
    endif()
endfunction()

# ============================================================================
# Directory Scanning Utilities
# ============================================================================

# Find highest version directory matching pattern
function(android_find_highest_version dir pattern out_version out_path)
    set(best_version "0")
    set(best_path "")

    if(NOT EXISTS "${dir}")
        set(${out_version} "" PARENT_SCOPE)
        set(${out_path} "" PARENT_SCOPE)
        return()
    endif()

    file(GLOB entries "${dir}/*")
    foreach(entry ${entries})
        if(IS_DIRECTORY "${entry}")
            get_filename_component(name "${entry}" NAME)
            # Extract version number
            if(name MATCHES "^${pattern}([0-9]+)")
                set(ver "${CMAKE_MATCH_1}")
                if(ver GREATER best_version)
                    set(best_version "${ver}")
                    set(best_path "${entry}")
                endif()
            elseif(name MATCHES "^([0-9]+)")
                set(ver "${CMAKE_MATCH_1}")
                if(ver GREATER best_version)
                    set(best_version "${ver}")
                    set(best_path "${entry}")
                endif()
            endif()
        endif()
    endforeach()

    if(best_path)
        get_filename_component(ver_name "${best_path}" NAME)
        set(${out_version} "${ver_name}" PARENT_SCOPE)
    else()
        set(${out_version} "" PARENT_SCOPE)
    endif()
    set(${out_path} "${best_path}" PARENT_SCOPE)
endfunction()

# Find highest NDK in sdk/ndk/ directory with full version info
function(android_find_highest_ndk sdk_path out_path out_version out_max_api)
    set(best_major 0)
    set(best_path "")
    set(best_version "")
    set(best_max_api 0)

    set(ndk_dir "${sdk_path}/ndk")
    if(EXISTS "${ndk_dir}")
        file(GLOB entries "${ndk_dir}/*")
        foreach(entry ${entries})
            if(IS_DIRECTORY "${entry}" AND EXISTS "${entry}/source.properties")
                android_parse_ndk_version("${entry}/source.properties" major full)
                if(major GREATER best_major)
                    set(best_major ${major})
                    set(best_path "${entry}")
                    set(best_version "${full}")
                    # Get max API for this NDK
                    android_get_ndk_max_api("${entry}" max_api)
                    set(best_max_api ${max_api})
                endif()
            endif()
        endforeach()
    endif()

    set(${out_path} "${best_path}" PARENT_SCOPE)
    set(${out_version} "${best_version}" PARENT_SCOPE)
    set(${out_max_api} "${best_max_api}" PARENT_SCOPE)
endfunction()

# Get max supported API level from NDK (aarch64 libraries)
function(android_get_ndk_max_api ndk_path out_api)
    set(lib_dir "${ndk_path}/toolchains/llvm/prebuilt/linux-x86_64/sysroot/usr/lib/aarch64-linux-android")
    set(max_api 0)

    if(EXISTS "${lib_dir}")
        file(GLOB entries "${lib_dir}/*")
        foreach(entry ${entries})
            if(IS_DIRECTORY "${entry}")
                get_filename_component(name "${entry}" NAME)
                if(name MATCHES "^[0-9]+$" AND name GREATER max_api)
                    set(max_api ${name})
                endif()
            endif()
        endforeach()
    endif()

    set(${out_api} ${max_api} PARENT_SCOPE)
endfunction()

# Get max API level from SDK platforms
function(android_get_sdk_max_api sdk_path out_api)
    set(max_api 0)
    set(platforms_dir "${sdk_path}/platforms")

    if(EXISTS "${platforms_dir}")
        file(GLOB entries "${platforms_dir}/android-*")
        foreach(entry ${entries})
            if(IS_DIRECTORY "${entry}")
                get_filename_component(name "${entry}" NAME)
                string(REGEX REPLACE "^android-" "" api "${name}")
                if(api MATCHES "^[0-9]+$" AND api GREATER max_api)
                    set(max_api ${api})
                endif()
            endif()
        endforeach()
    endif()

    set(${out_api} ${max_api} PARENT_SCOPE)
endfunction()

# Discover all NDKs in SDK with their versions and max API levels
function(android_discover_ndks sdk_path out_list)
    set(ndk_list "")

    # Check sdk/ndk/ directory
    set(ndk_dir "${sdk_path}/ndk")
    if(EXISTS "${ndk_dir}")
        file(GLOB entries "${ndk_dir}/*")
        foreach(entry ${entries})
            if(IS_DIRECTORY "${entry}" AND EXISTS "${entry}/source.properties")
                android_parse_ndk_version("${entry}/source.properties" major full)
                android_get_ndk_max_api("${entry}" max_api)
                if(max_api GREATER 0)
                    list(APPEND ndk_list "  ${entry} (r${major}, max API ${max_api})")
                else()
                    list(APPEND ndk_list "  ${entry} (r${major}, no aarch64 libs)")
                endif()
            endif()
        endforeach()
    endif()

    # Check legacy ndk-bundle
    set(ndk_bundle "${sdk_path}/ndk-bundle")
    if(EXISTS "${ndk_bundle}" AND EXISTS "${ndk_bundle}/source.properties")
        android_parse_ndk_version("${ndk_bundle}/source.properties" major full)
        android_get_ndk_max_api("${ndk_bundle}" max_api)
        if(max_api GREATER 0)
            list(APPEND ndk_list "  ${ndk_bundle} (r${major}, max API ${max_api}) [legacy]")
        else()
            list(APPEND ndk_list "  ${ndk_bundle} (r${major}, no aarch64 libs) [legacy]")
        endif()
    endif()

    set(${out_list} "${ndk_list}" PARENT_SCOPE)
endfunction()

# ============================================================================
# Host Tool Checks
# ============================================================================

function(android_check_host_tools)
    # Required host tools
    set(required_tools
        zip "zip - Install with: sudo apt install zip (Ubuntu) or sudo pacman -S zip (Arch)"
        unzip "unzip - Install with: sudo apt install unzip (Ubuntu) or sudo pacman -S unzip (Arch)"
    )

    list(LENGTH required_tools tools_len)
    math(EXPR tools_count "${tools_len} / 2")

    set(i 0)
    while(i LESS tools_count)
        math(EXPR name_idx "${i} * 2")
        math(EXPR msg_idx "${name_idx} + 1")
        list(GET required_tools ${name_idx} tool_name)
        list(GET required_tools ${msg_idx} tool_msg)

        find_program(${tool_name}_FOUND ${tool_name})
        if(NOT ${tool_name}_FOUND)
            android_add_error("Host Tool Missing"
                "${tool_name} not found in PATH"
                "${tool_msg}")
        endif()

        math(EXPR i "${i} + 1")
    endwhile()
endfunction()

function(android_check_java)
    # Find Java
    find_program(JAVA_EXECUTABLE java)
    find_program(JAVAC_EXECUTABLE javac)
    find_program(KEYTOOL_EXECUTABLE keytool)

    if(NOT JAVA_EXECUTABLE)
        android_add_error("Java Runtime Not Found"
            "java not found in PATH"
            "Install Java JDK 11+:\n         Ubuntu: sudo apt install openjdk-17-jdk\n         Arch: sudo pacman -S jdk17-openjdk\n         Fedora: sudo dnf install java-17-openjdk-devel")
        return()
    endif()

    if(NOT JAVAC_EXECUTABLE)
        android_add_error("Java Compiler Not Found"
            "javac not found in PATH (JRE installed but not JDK?)"
            "Install Java JDK (not just JRE):\n         Ubuntu: sudo apt install openjdk-17-jdk\n         Arch: sudo pacman -S jdk17-openjdk")
        return()
    endif()

    if(NOT KEYTOOL_EXECUTABLE)
        android_add_error("Java Keytool Not Found"
            "keytool not found in PATH"
            "keytool should be included with JDK. Ensure JDK bin directory is in PATH.")
        return()
    endif()

    # Check Java version
    execute_process(
        COMMAND ${JAVA_EXECUTABLE} -version
        OUTPUT_VARIABLE java_version_out
        ERROR_VARIABLE java_version_out
        OUTPUT_STRIP_TRAILING_WHITESPACE
    )

    android_parse_java_version("${java_version_out}" java_major)

    if(java_major LESS ANDROID_MIN_JAVA_VERSION)
        android_add_error("Java Version Too Old"
            "Java ${java_major} found, but ${ANDROID_MIN_JAVA_VERSION}+ required"
            "Install Java ${ANDROID_MIN_JAVA_VERSION} or later:\n         Ubuntu: sudo apt install openjdk-17-jdk\n         Arch: sudo pacman -S jdk17-openjdk")
    endif()

    set(ANDROID_JAVA_VERSION "${java_major}" CACHE STRING "Detected Java version" FORCE)
endfunction()

# ============================================================================
# Main Detection Function
# ============================================================================

function(android_detect_prerequisites)
    # Reset error collection
    set(ANDROID_PREREQ_ERRORS "" CACHE INTERNAL "")
    set(ANDROID_PREREQ_WARNINGS "" CACHE INTERNAL "")

    # ========================================
    # Host Tools Check
    # ========================================
    android_check_host_tools()
    android_check_java()

    # ========================================
    # SDK Detection (priority chain)
    # ========================================
    set(sdk_path "")
    set(sdk_source "")

    if(ANDROID_SDK_ROOT AND IS_ABSOLUTE "${ANDROID_SDK_ROOT}")
        set(sdk_path "${ANDROID_SDK_ROOT}")
        set(sdk_source "CLI option -DANDROID_SDK_ROOT")
    elseif(DEFINED ENV{ANDROID_SDK_ROOT} AND IS_ABSOLUTE "$ENV{ANDROID_SDK_ROOT}")
        set(sdk_path "$ENV{ANDROID_SDK_ROOT}")
        set(sdk_source "environment ANDROID_SDK_ROOT")
    elseif(DEFINED ENV{ANDROID_HOME} AND IS_ABSOLUTE "$ENV{ANDROID_HOME}")
        set(sdk_path "$ENV{ANDROID_HOME}")
        set(sdk_source "environment ANDROID_HOME")
    elseif(EXISTS "/opt/android-sdk")
        set(sdk_path "/opt/android-sdk")
        set(sdk_source "default location /opt/android-sdk")
    endif()

    if(NOT sdk_path)
        android_add_error("Android SDK Not Found"
            "Could not locate Android SDK in any standard location"
            "Set ANDROID_SDK_ROOT environment variable:\n         export ANDROID_SDK_ROOT=/path/to/android-sdk\n       Or pass -DANDROID_SDK_ROOT=<path> to cmake")
    elseif(NOT EXISTS "${sdk_path}")
        android_add_error("Android SDK Path Invalid"
            "Path does not exist: ${sdk_path}"
            "Verify the SDK is installed at this location")
        set(sdk_path "")
    endif()

    # ========================================
    # NDK Detection (priority chain)
    # ========================================
    set(ndk_path "")
    set(ndk_version "")
    set(ndk_major 0)
    set(ndk_max_api 0)
    set(ndk_source "")

    if(ANDROID_NDK_ROOT AND IS_ABSOLUTE "${ANDROID_NDK_ROOT}")
        set(ndk_path "${ANDROID_NDK_ROOT}")
        set(ndk_source "CLI option -DANDROID_NDK_ROOT")
    elseif(DEFINED ENV{ANDROID_NDK_ROOT} AND IS_ABSOLUTE "$ENV{ANDROID_NDK_ROOT}")
        set(ndk_path "$ENV{ANDROID_NDK_ROOT}")
        set(ndk_source "environment ANDROID_NDK_ROOT")
    elseif(sdk_path)
        # Auto-detect highest NDK in SDK
        android_find_highest_ndk("${sdk_path}" found_path found_version found_max_api)
        if(found_path)
            set(ndk_path "${found_path}")
            set(ndk_version "${found_version}")
            set(ndk_max_api "${found_max_api}")
            set(ndk_source "auto-detected in SDK")
        elseif(EXISTS "${sdk_path}/ndk-bundle")
            set(ndk_path "${sdk_path}/ndk-bundle")
            set(ndk_source "SDK ndk-bundle (legacy)")
        endif()
    endif()

    if(NOT ndk_path)
        android_add_error("Android NDK Not Found"
            "Could not locate Android NDK"
            "Install with: sdkmanager --install \"ndk;27.2.12479018\"\n       Or set ANDROID_NDK_ROOT environment variable")
    elseif(NOT EXISTS "${ndk_path}")
        android_add_error("Android NDK Path Invalid"
            "Path does not exist: ${ndk_path}"
            "Verify the NDK is installed at this location")
        set(ndk_path "")
    endif()

    # Parse NDK version if not already known
    if(ndk_path AND NOT ndk_version)
        android_parse_ndk_version("${ndk_path}/source.properties" ndk_major ndk_version)
    elseif(ndk_version)
        android_parse_major_version("${ndk_version}" ndk_major)
    endif()

    # Get NDK max API if not already known
    if(ndk_path AND ndk_max_api EQUAL 0)
        android_get_ndk_max_api("${ndk_path}" ndk_max_api)
    endif()

    # Validate NDK version
    if(ndk_path AND ndk_major GREATER 0 AND ndk_major LESS ANDROID_MIN_NDK_MAJOR)
        android_add_error("Android NDK Version Too Old"
            "NDK r${ndk_major} found, but r${ANDROID_MIN_NDK_MAJOR}+ required"
            "Update NDK: sdkmanager --install \"ndk;27.2.12479018\"")
    endif()

    # Check NDK has aarch64 libraries
    if(ndk_path AND ndk_max_api EQUAL 0)
        android_add_error("NDK Missing aarch64 Libraries"
            "NDK at ${ndk_path} has no aarch64-linux-android libraries"
            "The NDK may be incomplete or corrupted. Reinstall with:\n         sdkmanager --install \"ndk;27.2.12479018\"")
    endif()

    # ========================================
    # Build Tools Detection
    # ========================================
    set(build_tools_path "")
    set(build_tools_version "")

    if(sdk_path)
        android_find_highest_version("${sdk_path}/build-tools" "" bt_version bt_path)
        set(build_tools_version "${bt_version}")
        set(build_tools_path "${bt_path}")
    endif()

    if(NOT build_tools_path)
        android_add_error("Android Build Tools Not Found"
            "No build-tools found in SDK"
            "Install with: sdkmanager --install \"build-tools;35.0.0\"")
    else()
        android_parse_major_version("${build_tools_version}" bt_major)
        if(bt_major LESS ANDROID_MIN_BUILD_TOOLS_MAJOR)
            android_add_error("Android Build Tools Version Too Old"
                "build-tools ${build_tools_version} found, but ${ANDROID_MIN_BUILD_TOOLS_MAJOR}+ required"
                "Update: sdkmanager --install \"build-tools;35.0.0\"")
        endif()

        # Check required tools exist
        foreach(tool aapt2 d8 zipalign apksigner)
            if(NOT EXISTS "${build_tools_path}/${tool}")
                android_add_error("Build Tool Missing"
                    "${tool} not found in ${build_tools_path}"
                    "Reinstall build-tools: sdkmanager --install \"build-tools;${build_tools_version}\"")
            endif()
        endforeach()
    endif()

    # ========================================
    # API Level Detection
    # ========================================
    set(api_level ${ANDROID_MIN_API_LEVEL})
    set(sdk_max_api 0)

    if(sdk_path)
        android_get_sdk_max_api("${sdk_path}" sdk_max_api)
    endif()

    # Use minimum of SDK and NDK max API levels
    if(sdk_max_api GREATER 0 AND ndk_max_api GREATER 0)
        if(sdk_max_api LESS ndk_max_api)
            set(api_level ${sdk_max_api})
        else()
            set(api_level ${ndk_max_api})
        endif()

        # Inform if NDK limited the API level
        if(sdk_max_api GREATER ndk_max_api)
            android_add_warning("Note: SDK has API ${sdk_max_api}, but NDK only supports up to API ${ndk_max_api}. Using API ${ndk_max_api}.")
        endif()
    elseif(sdk_max_api GREATER 0)
        set(api_level ${sdk_max_api})
    elseif(ndk_max_api GREATER 0)
        set(api_level ${ndk_max_api})
    endif()

    # Ensure minimum API level
    if(api_level LESS ANDROID_MIN_API_LEVEL)
        set(api_level ${ANDROID_MIN_API_LEVEL})
    endif()

    # Check platform exists
    if(sdk_path AND sdk_max_api EQUAL 0)
        android_add_error("Android Platforms Not Found"
            "No platforms found in SDK"
            "Install with: sdkmanager --install \"platforms;android-35\"")
    elseif(sdk_path AND NOT EXISTS "${sdk_path}/platforms/android-${api_level}")
        android_add_error("Android Platform Missing"
            "Platform android-${api_level} not installed"
            "Install with: sdkmanager --install \"platforms;android-${api_level}\"")
    endif()

    # Check NDK has libraries for selected API level
    if(ndk_path AND api_level GREATER 0)
        set(ndk_api_lib "${ndk_path}/toolchains/llvm/prebuilt/linux-x86_64/sysroot/usr/lib/aarch64-linux-android/${api_level}")
        if(NOT EXISTS "${ndk_api_lib}")
            android_add_error("NDK API Level Mismatch"
                "NDK doesn't have libraries for API ${api_level} (max: ${ndk_max_api})"
                "Use a lower API level or update NDK")
        endif()
    endif()

    # ========================================
    # Export Results
    # ========================================
    set(ANDROID_SDK_PATH "${sdk_path}" CACHE PATH "Android SDK path" FORCE)
    set(ANDROID_NDK_PATH "${ndk_path}" CACHE PATH "Android NDK path" FORCE)
    set(ANDROID_BUILD_TOOLS_PATH "${build_tools_path}" CACHE PATH "Android build-tools path" FORCE)
    set(ANDROID_BUILD_TOOLS_VERSION "${build_tools_version}" CACHE STRING "Android build-tools version" FORCE)
    set(ANDROID_NDK_VERSION "${ndk_version}" CACHE STRING "Android NDK version" FORCE)
    set(ANDROID_NDK_MAJOR "${ndk_major}" CACHE STRING "Android NDK major version" FORCE)
    set(ANDROID_API_LEVEL "${api_level}" CACHE STRING "Android API level" FORCE)
    set(ANDROID_PLATFORM_PATH "${sdk_path}/platforms/android-${api_level}" CACHE PATH "Android platform path" FORCE)
    set(ANDROID_SDK_MAX_API "${sdk_max_api}" CACHE STRING "SDK max API level" FORCE)
    set(ANDROID_NDK_MAX_API "${ndk_max_api}" CACHE STRING "NDK max API level" FORCE)

    # Tool paths
    if(build_tools_path)
        set(ANDROID_AAPT2 "${build_tools_path}/aapt2" CACHE FILEPATH "aapt2 path" FORCE)
        set(ANDROID_D8 "${build_tools_path}/d8" CACHE FILEPATH "d8 path" FORCE)
        set(ANDROID_ZIPALIGN "${build_tools_path}/zipalign" CACHE FILEPATH "zipalign path" FORCE)
        set(ANDROID_APKSIGNER "${build_tools_path}/apksigner" CACHE FILEPATH "apksigner path" FORCE)
    endif()

    # ========================================
    # Report Errors or Success
    # ========================================
    if(ANDROID_PREREQ_ERRORS)
        message("")
        message("======================================================================")
        message("BUILD CONFIGURATION ERRORS")
        message("======================================================================")
        message("${ANDROID_PREREQ_ERRORS}")
        message("----------------------------------------------------------------------")
        message("Detected configuration:")
        message("  SDK path:       ${sdk_path}")
        if(sdk_source)
            message("                  (from ${sdk_source})")
        endif()
        message("  NDK path:       ${ndk_path}")
        if(ndk_source)
            message("                  (from ${ndk_source})")
        endif()
        message("  NDK version:    ${ndk_version}")
        message("  NDK max API:    ${ndk_max_api}")
        message("  Build tools:    ${build_tools_version}")
        message("  SDK max API:    ${sdk_max_api}")
        message("  Selected API:   ${api_level}")
        if(ANDROID_JAVA_VERSION)
            message("  Java version:   ${ANDROID_JAVA_VERSION}")
        endif()
        message("")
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
        if(DEFINED ENV{JAVA_HOME})
            message("  JAVA_HOME:        $ENV{JAVA_HOME}")
        else()
            message("  JAVA_HOME:        (not set)")
        endif()

        # Show discovered NDKs if SDK exists
        if(sdk_path AND EXISTS "${sdk_path}")
            android_discover_ndks("${sdk_path}" discovered_ndks)
            message("")
            message("NDKs found in SDK:")
            if(discovered_ndks)
                foreach(ndk_info ${discovered_ndks})
                    message("${ndk_info}")
                endforeach()
            else()
                message("  (none found)")
                message("")
                message("  Install an NDK with:")
                message("    sdkmanager --install \"ndk;27.2.12479018\"")
            endif()
        endif()

        message("======================================================================")
        message("")
        message(FATAL_ERROR "Prerequisites check failed. See errors above.")
    endif()

    # Show warnings
    if(ANDROID_PREREQ_WARNINGS)
        message(STATUS "${ANDROID_PREREQ_WARNINGS}")
    endif()

    # Success output
    message(STATUS "Android SDK: ${sdk_path}")
    message(STATUS "Android NDK: ${ndk_path} (r${ndk_major})")
    message(STATUS "Build tools: ${build_tools_version}")
    message(STATUS "API level: ${api_level} (SDK max: ${sdk_max_api}, NDK max: ${ndk_max_api})")
    if(ANDROID_JAVA_VERSION)
        message(STATUS "Java: ${ANDROID_JAVA_VERSION}")
    endif()
endfunction()

# Create 'check' target for standalone validation
function(android_add_check_target)
    add_custom_target(check
        COMMAND ${CMAKE_COMMAND} -E echo "Prerequisites validated successfully"
        COMMAND ${CMAKE_COMMAND} -E echo "  SDK: ${ANDROID_SDK_PATH}"
        COMMAND ${CMAKE_COMMAND} -E echo "  NDK: ${ANDROID_NDK_PATH} (r${ANDROID_NDK_MAJOR})"
        COMMAND ${CMAKE_COMMAND} -E echo "  Build tools: ${ANDROID_BUILD_TOOLS_VERSION}"
        COMMAND ${CMAKE_COMMAND} -E echo "  API level: ${ANDROID_API_LEVEL}"
        COMMENT "Checking Android prerequisites"
    )
endfunction()
