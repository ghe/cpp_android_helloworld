# Project Goal: Pure CMake Android App

## Vision

A **fast, lightweight, and portable** C++ Android application template that serves as a starting point for developers who want to build performant Android apps using C++ while avoiding the bloat and complexity of traditional Android development tooling.

## Core Principles

1. **C++-First**: All application logic written in C++
2. **Minimal Java**: Java only as a thin passthrough layer where absolutely required by Android
3. **No Gradle**: Complete build pipeline in CMakeLists.txt
4. **No Android Studio**: Command-line only workflow
5. **Portable**: Clone and build on any Linux machine

## Success Criteria

### Primary Goal

```bash
git clone <repo>
cd helloworld-cpp
mkdir build && cd build
cmake ..
cmake --build .
```

**This must work on any Linux machine with CMake, Android SDK, and NDK installed, with zero errors.**

### Requirements

| Requirement | Notes |
|-------------|-------|
| `cmake --build .` completes without errors | Main build target produces signed APK |
| `cmake --build . --target deploy` installs working APK | Requires connected device |
| No Gradle dependency | All build logic in CMake |
| No Android Studio dependency | Command-line only |
| Minimal Java (entry point only) | MainActivity delegates to native immediately |
| All app logic in C++ | UI creation, business logic, everything |
| Clear documentation for setup | README covers all prerequisites |
| Works on fresh Linux install | With documented dependencies |

## Target Audience

Developers who:
- Want to write Android apps in C++
- Value performance and small binary size
- Prefer command-line workflows over IDEs
- Want to understand their build system
- Are frustrated with Gradle build times and complexity

## Non-Goals

- iOS support (Android only)
- GUI build tools
- Compatibility with Android Studio project structure
- Support for Kotlin
- Backwards compatibility with very old Android versions (min API 26)

## Architecture

### File Structure

```
project/
├── CMakeLists.txt              # Complete build system
├── cmake/
│   ├── AndroidPrerequisites.cmake   # SDK/NDK detection and validation
│   ├── AndroidToolchain.cmake       # Cross-compilation setup
│   └── AndroidAPK.cmake             # APK packaging functions
├── src/
│   ├── main.cpp                # JNI entry point
│   ├── app.cpp                 # Application logic
│   ├── app.h
│   ├── ui.cpp                  # UI creation via JNI
│   ├── ui.h
│   └── log.h                   # Android logging wrapper
├── android/
│   ├── MainActivity.java       # Minimal Java activity (passthrough)
│   └── AndroidManifest.xml     # App manifest
└── README.md
```

### Design Decisions

1. **Why no Gradle?** - Gradle adds massive complexity, slow build times, and obscures what's happening. CMake is transparent and fast.

2. **Why minimal Java?** - Android requires a Java entry point (Activity), but all logic can be delegated to native code immediately via JNI.

3. **Why C++?** - Native performance, direct hardware access, no garbage collection pauses, smaller binaries.

4. **Why API 26 minimum?** - Reasonable baseline (Android 8.0), covers 95%+ of devices, avoids ancient compatibility hacks.

## Build System Requirements

### CMake Responsibilities

1. **Prerequisite Detection**
   - Find Android SDK (ANDROID_SDK_ROOT, ANDROID_HOME)
   - Find Android NDK (ANDROID_NDK_ROOT, or under SDK)
   - Auto-detect highest available build-tools version
   - Auto-detect highest API level supported by both SDK and NDK
   - Validate all required tools exist (aapt2, d8, zipalign, apksigner)
   - Clear error messages with actionable suggestions when something is missing

2. **Native Compilation**
   - Cross-compile C++ to aarch64-linux-android
   - Use NDK toolchain file
   - Link against Android libraries (log, android)
   - Output: libhelloworld.so

3. **Java Compilation**
   - Compile MainActivity.java with javac
   - Use android.jar from SDK platform
   - Target Java 11
   - Output: .class files

4. **DEX Generation**
   - Convert .class files to DEX bytecode using d8
   - Output: classes.dex

5. **Resource Compilation**
   - Compile resources with aapt2
   - Link manifest and resources
   - Output: resources.apk

6. **APK Packaging**
   - Create APK directory structure
   - Copy native library to lib/arm64-v8a/
   - Copy classes.dex
   - Extract compiled resources
   - Package into unsigned APK

7. **APK Signing**
   - Align APK with zipalign
   - Sign with debug keystore (create if needed)
   - Output: helloworld.apk

8. **Deployment**
   - Install to connected device via adb
   - Optional: launch app after install

### Error Handling Requirements

When prerequisites are missing or misconfigured, the build must:

1. **Stop early** - Don't attempt compilation with invalid configuration
2. **Explain clearly** - State exactly what's wrong
3. **Show what's installed** - List discovered SDK/NDK versions
4. **Suggest fixes** - Provide exact commands to install missing components

Example error output:
```
======================================================================
BUILD CONFIGURATION ERRORS
======================================================================

ERROR: Android NDK
  Not found at: /opt/android-ndk

  Suggestion: Set ANDROID_NDK_ROOT environment variable, or use:
         cmake -DANDROID_NDK_ROOT=/path/to/ndk ..

         Install with: sdkmanager --install "ndk;27.2.12479018"

----------------------------------------------------------------------
Detected configuration:
  SDK path: /opt/android-sdk
  NDK path: (not found)
  Build tools: 35.0.0
  API level: 35

NDKs found in SDK:
  /opt/android-sdk/ndk/27.0.12077973 (version r27, max API 35)

  Suggestion: Set ANDROID_NDK_ROOT to use an installed NDK:
    export ANDROID_NDK_ROOT=/opt/android-sdk/ndk/27.0.12077973
======================================================================
```

## Native Code Design

### JNI Entry Point (main.cpp)

```cpp
#include <jni.h>
#include "app.h"

extern "C" JNIEXPORT void JNICALL
Java_com_example_helloworld_MainActivity_initializeFromNative(
    JNIEnv* env, jobject activity) {
    App::initialize(env, activity);
}
```

### Logging Wrapper (log.h)

```cpp
#pragma once
#include <android/log.h>

#define LOG_TAG "HelloWorld"
#define LOGI(...) __android_log_print(ANDROID_LOG_INFO, LOG_TAG, __VA_ARGS__)
#define LOGD(...) __android_log_print(ANDROID_LOG_DEBUG, LOG_TAG, __VA_ARGS__)
#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, LOG_TAG, __VA_ARGS__)
```

### UI Creation (ui.cpp)

Create Android UI components programmatically via JNI:
- Find classes (TextView, LinearLayout, etc.)
- Create instances
- Set properties (text, size, color)
- Add to view hierarchy
- Set as content view

## Java Layer (Minimal)

### MainActivity.java

```java
package com.example.helloworld;

import android.app.Activity;
import android.os.Bundle;

public class MainActivity extends Activity {
    static {
        System.loadLibrary("helloworld");
    }

    private native void initializeFromNative();

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        initializeFromNative();  // All logic in C++
    }
}
```

## Build Commands

```bash
# Configure
cmake -B build

# Build APK
cmake --build build

# Install to device
cmake --build build --target deploy

# Individual steps
cmake --build build --target helloworld  # Native library only
cmake --build build --target java        # Compile Java
cmake --build build --target dex         # Create DEX
cmake --build build --target apk         # Package APK
cmake --build build --target sign        # Sign APK
cmake --build build --target check       # Validate prerequisites
```

## Dependencies

### Required (User Must Install)

- **CMake**: 3.20 or later
- **Android SDK**: API 26+ with Build Tools
- **Android NDK**: r25 or later
- **Java**: JDK 11 or later
- **ADB**: For device deployment (included in SDK platform-tools)

### Environment Variables

```bash
export ANDROID_SDK_ROOT=/path/to/android-sdk
export ANDROID_NDK_ROOT=/path/to/android-ndk  # Optional if NDK is under SDK
```

## Success Metrics

The project succeeds when a developer can:

1. Clone the repository
2. Set up Android SDK/NDK (documented)
3. Run `cmake -B build && cmake --build build`
4. Get a working APK
5. Modify C++ code to build their own app
6. Never touch Gradle or Android Studio

## Implementation Notes for Claude Code

When implementing this project:

1. **Start with prerequisite detection** - This is critical for good UX
2. **Test error paths** - Create mock SDK/NDK directories to test failure modes
3. **Keep CMake readable** - Use functions, comments, clear variable names
4. **Validate early** - Check all paths exist before attempting compilation
5. **Provide escape hatches** - Allow overriding auto-detected values
6. **Show success clearly** - Print APK location and install commands on success

### Testing Checklist

- [ ] Build works with SDK/NDK in standard locations
- [ ] Build works with custom SDK/NDK paths via CMake variables
- [ ] Clear error when SDK missing
- [ ] Clear error when NDK missing
- [ ] Clear error when NDK version too old
- [ ] Clear error when API level not available
- [ ] Auto-detects highest compatible API level
- [ ] Discovers NDKs installed under SDK
- [ ] Suggests correct NDK_ROOT when misconfigured
- [ ] APK installs and runs on device
- [ ] Native code executes (visible in logcat)
