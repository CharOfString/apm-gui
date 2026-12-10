# APM-GUI Project Instructions

## Project Overview
`apm-gui` is the graphical frontend for **Amber Package Manager (APM)**, built with C++20, Qt 6 Quick, and the **GXTK7** (`QtQuick.Controls.Gxde`) component library.

## Technologies
- **Language:** C++20, QML (Qt 6)
- **UI Framework:** Qt 6 (`Core`, `Gui`, `Qml`, `Quick`, `QuickControls2`) + GXTK7 (`QtQuick.Controls.Gxde`)
- **Build Systems:** Bazel 9 (Bzlmod) and CMake 3.20+ (both maintained in parallel)
- **Packaging & Release:** Debian (`debian/`), Arch Linux (`arch/PKGBUILD`), GNU `CHANGELOG` + `./pre-bump`

## Building and Running

### Prerequisites
- C++20 compiler (`g++` or `clang++`)
- Qt 6 development packages (`Core`, `Gui`, `Qml`, `Quick`, `QuickControls2`) and `pkg-config`
- GXTK7 (`gxtk7` / `qml6-module-qtquick-controls-gxde`) installed on the system
- Bazel 9 (`bazel`) and/or CMake 3.20+ (`cmake`)

### Bazel
```sh
bazel build //src:main
bazel run //src:main
```

### CMake
```sh
cmake -S . -B build
cmake --build build
./build/src/apm-gui
```

## Project Structure
- `src/`: C++ entrypoint (`main.cc`) and build definitions (`BUILD.bazel`, `CMakeLists.txt`).
- `res/`: Qt resources (`resources.qrc`), QML module (`interfaces/qmldir` as `Apm.Gui`), QML interfaces (`interfaces/main.qml`), and build definitions (`BUILD.bazel`, `CMakeLists.txt`).
- `third_party/qt6/`: Local Bazel module extension (`qt6_repo.bzl`) exposing system Qt 6 libraries and `rcc` via `pkg-config`.
- `doc/apm/`: APM CLI reference and return code specifications (`APM CLI.md`, `APM CLI.zh.md`).
- `debian/`, `arch/`: Debian and Arch Linux packaging metadata.
- `CHANGELOG`, `pre-bump`: GNU ChangeLog and release version bump script (`./pre-bump <version>`).
- `.husky/`: Git hooks (`pre-push` auto-tracks new branches and syncs pushes to all configured remotes).
- `COPYING`, `NOTICE`: `GPL-3.0-or-later` license text and third-party compliance notices.

## Development Conventions
- **Dual Build Maintenance:** Keep Bazel (`BUILD.bazel`) and CMake (`CMakeLists.txt`) targets and source lists in sync whenever adding or moving files.
- **Formatting & Style:**
  - C++ (`src/`): Google C++ Style Guide (2-space indent, C++20, enforced via `.clang-format` and `-Wall -Wextra -Wpedantic`).
  - Bazel (`BUILD.bazel`, `MODULE.bazel`, `*.bzl`): 4-space indent, checked with `buildifier`.
  - CMake (`CMakeLists.txt`): 2-space indent.
  - QML (`res/interfaces/`): Register new QML components in `res/interfaces/qmldir` (`module Apm.Gui`) and `res/resources.qrc`.
- **Shell Script Logging:** Scripts (`.husky/pre-push`, `pre-bump`) use BSD-style status logging (`[INFO]` in blue, `[ OK ]` in green, `[WARN]` in yellow, `[ERROR]` in red, format `[LEVEL] Component: Message...`).
- **Compliance & Releases:**
  - Include `Copyright (C) 2026 CharOfString <root@charofstring.cc>` and `SPDX-License-Identifier: GPL-3.0-or-later` headers in new source/build files, and keep `NOTICE` updated when adding dependencies.
  - Record user-facing changes in root `CHANGELOG` (GNU ChangeLog format) and run `./pre-bump <version>` (e.g. `./pre-bump 1.0.0-1`) to update `debian/changelog`, `arch/PKGBUILD`, and `CMakeLists.txt`.
