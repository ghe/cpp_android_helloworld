# AndroidAPK.cmake
# APK packaging pipeline: Java -> DEX -> Resources -> APK -> Sign

# Generate or locate debug keystore
function(android_ensure_keystore out_keystore)
    set(keystore_path "$ENV{HOME}/.android/debug.keystore")

    if(NOT EXISTS "${keystore_path}")
        message(STATUS "Generating debug keystore at ${keystore_path}")

        # Ensure directory exists
        get_filename_component(keystore_dir "${keystore_path}" DIRECTORY)
        file(MAKE_DIRECTORY "${keystore_dir}")

        find_program(KEYTOOL keytool REQUIRED)

        execute_process(
            COMMAND ${KEYTOOL} -genkeypair
                -alias androiddebugkey
                -keypass android
                -keystore "${keystore_path}"
                -storepass android
                -dname "CN=Android Debug,O=Android,C=US"
                -validity 10000
                -keyalg RSA
                -keysize 2048
            RESULT_VARIABLE result
            ERROR_VARIABLE error_output
        )

        if(NOT result EQUAL 0)
            message(FATAL_ERROR "Failed to generate debug keystore: ${error_output}")
        endif()
    endif()

    set(${out_keystore} "${keystore_path}" PARENT_SCOPE)
endfunction()

# Main function to create all APK targets
function(android_add_apk)
    set(options "")
    set(oneValueArgs
        TARGET
        PACKAGE_NAME
        APP_NAME
        VERSION_CODE
        VERSION_NAME
        MIN_SDK
        TARGET_SDK
        JAVA_SOURCE_DIR
        MANIFEST
        NATIVE_LIB
    )
    set(multiValueArgs "")
    cmake_parse_arguments(APK "${options}" "${oneValueArgs}" "${multiValueArgs}" ${ARGN})

    # Defaults
    if(NOT APK_TARGET)
        set(APK_TARGET "apk")
    endif()
    if(NOT APK_PACKAGE_NAME)
        set(APK_PACKAGE_NAME "com.example.helloworld")
    endif()
    if(NOT APK_APP_NAME)
        set(APK_APP_NAME "HelloWorld")
    endif()
    if(NOT APK_VERSION_CODE)
        set(APK_VERSION_CODE 1)
    endif()
    if(NOT APK_VERSION_NAME)
        set(APK_VERSION_NAME "1.0")
    endif()
    if(NOT APK_MIN_SDK)
        set(APK_MIN_SDK ${ANDROID_API_LEVEL})
    endif()
    if(NOT APK_TARGET_SDK)
        set(APK_TARGET_SDK ${ANDROID_API_LEVEL})
    endif()
    if(NOT APK_JAVA_SOURCE_DIR)
        set(APK_JAVA_SOURCE_DIR "${CMAKE_SOURCE_DIR}/android")
    endif()
    if(NOT APK_MANIFEST)
        set(APK_MANIFEST "${CMAKE_SOURCE_DIR}/android/AndroidManifest.xml")
    endif()
    if(NOT APK_NATIVE_LIB)
        set(APK_NATIVE_LIB "helloworld")
    endif()

    # Output directories
    set(APK_BUILD_DIR "${CMAKE_BINARY_DIR}/apk")
    set(APK_CLASSES_DIR "${APK_BUILD_DIR}/classes")
    set(APK_DEX_DIR "${APK_BUILD_DIR}/dex")
    set(APK_RES_DIR "${APK_BUILD_DIR}/res")
    set(APK_LIB_DIR "${APK_BUILD_DIR}/lib/arm64-v8a")

    # Output files
    set(APK_UNSIGNED "${APK_BUILD_DIR}/${APK_APP_NAME}-unsigned.apk")
    set(APK_ALIGNED "${APK_BUILD_DIR}/${APK_APP_NAME}-aligned.apk")
    set(APK_SIGNED "${CMAKE_BINARY_DIR}/${APK_APP_NAME}.apk")
    set(DEX_FILE "${APK_DEX_DIR}/classes.dex")

    # Keystore
    android_ensure_keystore(KEYSTORE_PATH)

    # Find Java sources
    file(GLOB_RECURSE JAVA_SOURCES "${APK_JAVA_SOURCE_DIR}/*.java")

    # ========================================
    # Target: java (compile Java sources)
    # ========================================
    set(JAVA_STAMP "${APK_BUILD_DIR}/java.stamp")

    add_custom_command(
        OUTPUT "${JAVA_STAMP}"
        COMMAND ${CMAKE_COMMAND} -E make_directory "${APK_CLASSES_DIR}"
        COMMAND ${JAVAC_EXECUTABLE}
            -source 1.8
            -target 1.8
            -classpath "${ANDROID_PLATFORM_PATH}/android.jar"
            -d "${APK_CLASSES_DIR}"
            ${JAVA_SOURCES}
        COMMAND ${CMAKE_COMMAND} -E touch "${JAVA_STAMP}"
        DEPENDS ${JAVA_SOURCES}
        COMMENT "Compiling Java sources"
        VERBATIM
    )

    add_custom_target(java DEPENDS "${JAVA_STAMP}")

    # ========================================
    # Target: dex (create classes.dex)
    # ========================================
    add_custom_command(
        OUTPUT "${DEX_FILE}"
        COMMAND ${CMAKE_COMMAND} -E make_directory "${APK_DEX_DIR}"
        COMMAND ${ANDROID_D8}
            --min-api ${APK_MIN_SDK}
            --output "${APK_DEX_DIR}"
            --lib "${ANDROID_PLATFORM_PATH}/android.jar"
            "${APK_CLASSES_DIR}/com/example/helloworld/MainActivity.class"
        DEPENDS "${JAVA_STAMP}"
        COMMENT "Creating classes.dex"
        VERBATIM
    )

    add_custom_target(dex DEPENDS "${DEX_FILE}")

    # ========================================
    # Target: resources (aapt2 compile + link)
    # ========================================
    set(RESOURCES_APK "${APK_BUILD_DIR}/resources.apk")

    # For minimal app without resources, just link manifest
    add_custom_command(
        OUTPUT "${RESOURCES_APK}"
        COMMAND ${CMAKE_COMMAND} -E make_directory "${APK_RES_DIR}"
        COMMAND ${ANDROID_AAPT2} link
            -o "${RESOURCES_APK}"
            --manifest "${APK_MANIFEST}"
            -I "${ANDROID_PLATFORM_PATH}/android.jar"
            --min-sdk-version ${APK_MIN_SDK}
            --target-sdk-version ${APK_TARGET_SDK}
            --version-code ${APK_VERSION_CODE}
            --version-name ${APK_VERSION_NAME}
            -A "${APK_BUILD_DIR}/assets"
            --auto-add-overlay
        COMMAND ${CMAKE_COMMAND} -E true  # Allow empty assets
        DEPENDS "${APK_MANIFEST}"
        COMMENT "Linking resources"
        VERBATIM
    )

    # Create empty assets directory
    file(MAKE_DIRECTORY "${APK_BUILD_DIR}/assets")

    add_custom_target(resources DEPENDS "${RESOURCES_APK}")

    # ========================================
    # Target: apk (package unsigned APK)
    # ========================================
    # Find libc++_shared.so in NDK
    set(STL_LIB "${ANDROID_NDK_PATH}/toolchains/llvm/prebuilt/linux-x86_64/sysroot/usr/lib/aarch64-linux-android/libc++_shared.so")

    add_custom_command(
        OUTPUT "${APK_UNSIGNED}"
        # Start with resources APK as base
        COMMAND ${CMAKE_COMMAND} -E copy "${RESOURCES_APK}" "${APK_UNSIGNED}"
        # Create lib directory structure
        COMMAND ${CMAKE_COMMAND} -E make_directory "${APK_LIB_DIR}"
        # Copy native library
        COMMAND ${CMAKE_COMMAND} -E copy "$<TARGET_FILE:${APK_NATIVE_LIB}>" "${APK_LIB_DIR}/lib${APK_NATIVE_LIB}.so"
        # Copy STL shared library
        COMMAND ${CMAKE_COMMAND} -E copy "${STL_LIB}" "${APK_LIB_DIR}/libc++_shared.so"
        # Add native libraries to APK using zip
        COMMAND ${CMAKE_COMMAND} -E chdir "${APK_BUILD_DIR}"
            zip -r "${APK_UNSIGNED}" lib/
        # Add DEX to APK
        COMMAND ${CMAKE_COMMAND} -E chdir "${APK_DEX_DIR}"
            zip -j "${APK_UNSIGNED}" classes.dex
        DEPENDS "${RESOURCES_APK}" "${DEX_FILE}" ${APK_NATIVE_LIB}
        COMMENT "Packaging unsigned APK"
        VERBATIM
    )

    add_custom_target(apk_unsigned DEPENDS "${APK_UNSIGNED}")

    # ========================================
    # Target: sign (zipalign + apksigner)
    # ========================================
    add_custom_command(
        OUTPUT "${APK_SIGNED}"
        # Zipalign
        COMMAND ${ANDROID_ZIPALIGN} -f -p 4 "${APK_UNSIGNED}" "${APK_ALIGNED}"
        # Sign
        COMMAND ${ANDROID_APKSIGNER} sign
            --ks "${KEYSTORE_PATH}"
            --ks-key-alias androiddebugkey
            --ks-pass pass:android
            --key-pass pass:android
            --out "${APK_SIGNED}"
            "${APK_ALIGNED}"
        DEPENDS "${APK_UNSIGNED}"
        COMMENT "Signing APK"
        VERBATIM
    )

    add_custom_target(sign ALL DEPENDS "${APK_SIGNED}")

    # ========================================
    # Target: test (health checks)
    # ========================================
    add_custom_target(test
        # Verify APK exists
        COMMAND ${CMAKE_COMMAND} -E echo "Verifying APK structure..."
        COMMAND test -f "${APK_SIGNED}"
        # Verify signature
        COMMAND ${CMAKE_COMMAND} -E echo "Verifying signature..."
        COMMAND ${ANDROID_APKSIGNER} verify --verbose "${APK_SIGNED}"
        # Dump APK info
        COMMAND ${CMAKE_COMMAND} -E echo "APK contents:"
        COMMAND ${ANDROID_AAPT2} dump badging "${APK_SIGNED}"
        # Verify required files present
        COMMAND ${CMAKE_COMMAND} -E echo "Checking required files..."
        COMMAND unzip -l "${APK_SIGNED}" | grep -q "classes.dex"
        COMMAND unzip -l "${APK_SIGNED}" | grep -q "lib${APK_NATIVE_LIB}.so"
        COMMAND unzip -l "${APK_SIGNED}" | grep -q "AndroidManifest.xml"
        COMMAND ${CMAKE_COMMAND} -E echo "All health checks passed!"
        DEPENDS sign
        COMMENT "Running APK health checks"
        VERBATIM
    )

    # ========================================
    # Target: deploy (adb install)
    # ========================================
    find_program(ADB adb)

    if(ADB)
        add_custom_target(deploy
            COMMAND ${ADB} install -r "${APK_SIGNED}"
            DEPENDS sign
            COMMENT "Installing APK via adb"
            VERBATIM
        )

        add_custom_target(run
            COMMAND ${ADB} shell am start -n "${APK_PACKAGE_NAME}/.MainActivity"
            DEPENDS deploy
            COMMENT "Starting application"
            VERBATIM
        )

        add_custom_target(logcat
            COMMAND ${ADB} logcat -s HelloWorld:V
            COMMENT "Showing application logs"
            VERBATIM
        )
    else()
        message(STATUS "adb not found - deploy/run/logcat targets disabled")
    endif()

    # ========================================
    # Export variables
    # ========================================
    set(ANDROID_APK_PATH "${APK_SIGNED}" PARENT_SCOPE)
endfunction()
