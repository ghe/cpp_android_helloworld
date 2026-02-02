# HelloWorld - Pure CMake Android Build

A minimal Android application built entirely with CMake, without Gradle or Android Studio.

## Requirements

| Component | Minimum | Installation |
|-----------|---------|--------------|
| CMake | 3.20+ | Package manager |
| Java JDK | 11+ | `apt install openjdk-17-jdk` / `pacman -S jdk17-openjdk` |
| Android SDK | - | [Command-line tools](https://developer.android.com/studio#command-tools) |
| Android NDK | r25+ | `sdkmanager --install "ndk;27.2.12479018"` |
| Build Tools | 30+ | `sdkmanager --install "build-tools;35.0.0"` |
| Platform | API 26+ | `sdkmanager --install "platforms;android-35"` |
| Host tools | - | `apt install zip unzip` / `pacman -S zip unzip` |

## Quick Start

```bash
# Set SDK path
export ANDROID_SDK_ROOT=/path/to/android-sdk

# Build
cmake -B build && cmake --build build

# Deploy (with device connected)
cmake --build build --target deploy
```

## Setup

### Installing Android SDK (Ubuntu/Debian)

```bash
# Download command-line tools
wget https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip
unzip commandlinetools-linux-*.zip -d /opt/android-sdk/cmdline-tools
mv /opt/android-sdk/cmdline-tools/cmdline-tools /opt/android-sdk/cmdline-tools/latest

# Set environment
export ANDROID_SDK_ROOT=/opt/android-sdk
export PATH=$PATH:$ANDROID_SDK_ROOT/cmdline-tools/latest/bin

# Accept licenses and install components
yes | sdkmanager --licenses
sdkmanager --install "platforms;android-35" "build-tools;35.0.0" "ndk;27.2.12479018"
```

### Installing Android SDK (Arch Linux)

```bash
# From AUR or manual install
yay -S android-sdk android-ndk

# Or use the official command-line tools as above
```

### Environment Variables

The build system searches for SDK/NDK in this order:

| Variable | Description |
|----------|-------------|
| `-DANDROID_SDK_ROOT` | CMake option (highest priority) |
| `ANDROID_SDK_ROOT` | Environment variable (recommended) |
| `ANDROID_HOME` | Legacy environment variable |
| `/opt/android-sdk` | Default location |

For NDK specifically:
| Variable | Description |
|----------|-------------|
| `-DANDROID_NDK_ROOT` | CMake option (highest priority) |
| `ANDROID_NDK_ROOT` | Environment variable |
| `$SDK/ndk/<version>` | Auto-detected (highest version) |
| `$SDK/ndk-bundle` | Legacy location |

## Build Targets

| Target | Command | Description |
|--------|---------|-------------|
| sign | `cmake --build build` | Build signed APK (default) |
| test | `cmake --build build --target test` | Run APK health checks |
| deploy | `cmake --build build --target deploy` | Install via adb |
| run | `cmake --build build --target run` | Start application |
| logcat | `cmake --build build --target logcat` | View application logs |
| check | `cmake --build build --target check` | Validate prerequisites |

## Error Reporting

The build system provides detailed error messages when prerequisites are missing:

```
======================================================================
BUILD CONFIGURATION ERRORS
======================================================================

ERROR: Android NDK Not Found
  Could not locate Android NDK

  Suggestion: Install with: sdkmanager --install "ndk;27.2.12479018"

----------------------------------------------------------------------
Detected configuration:
  SDK path:       /opt/android-sdk
  NDK path:       (not found)
  ...

Environment variables:
  ANDROID_SDK_ROOT: /opt/android-sdk
  ANDROID_HOME:     (not set)
  ANDROID_NDK_ROOT: (not set)

NDKs found in SDK:
  (none found)

  Install an NDK with:
    sdkmanager --install "ndk;27.2.12479018"
======================================================================
```

## Project Structure

```
helloworld/
├── CMakeLists.txt              # Main build configuration
├── cmake/
│   ├── AndroidPrerequisites.cmake  # SDK/NDK detection & validation
│   └── AndroidAPK.cmake            # APK packaging pipeline
├── src/
│   └── main.cpp                # JNI entry + UI (direct JNI)
├── android/
│   ├── AndroidManifest.xml     # App manifest
│   └── MainActivity.java       # Minimal Activity
└── README.md
```

## Architecture

- **Direct JNI**: C++ calls JNI functions directly (no abstraction layers)
- **NDK Toolchain**: Uses `android.toolchain.cmake` for cross-compilation
- **ABI**: arm64-v8a only
- **STL**: c++_shared (bundled in APK)
- **API Level**: Auto-detected (minimum of SDK and NDK support)

## Troubleshooting

### Java not found or wrong version

```bash
# Ubuntu/Debian
sudo apt install openjdk-17-jdk

# Arch Linux
sudo pacman -S jdk17-openjdk

# Verify
java -version   # Should show 11+
javac -version  # JDK required, not just JRE
```

### Host tools missing

```bash
# Ubuntu/Debian
sudo apt install zip unzip

# Arch Linux
sudo pacman -S zip unzip
```

### Build tools missing required executables

```bash
# Reinstall build-tools
sdkmanager --install "build-tools;35.0.0"
```

### NDK has no aarch64 libraries

The NDK may be incomplete. Reinstall:

```bash
sdkmanager --uninstall "ndk;27.2.12479018"
sdkmanager --install "ndk;27.2.12479018"
```

### Debug keystore

A debug keystore is auto-generated at `~/.android/debug.keystore` if not present.
Requires `keytool` (included with JDK).

## Verification

```bash
# Verify APK signature
apksigner verify --verbose build/HelloWorld.apk

# Install and run
adb install build/HelloWorld.apk
adb shell am start -n com.example.helloworld/.MainActivity

# View logs
adb logcat -s HelloWorld:V
```
