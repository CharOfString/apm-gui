# Copyright (C) 2026 CharOfString <root@charofstring.cc>
# SPDX-License-Identifier: GPL-3.0-or-later

"""Bazel module extension exposing system-installed Qt6 libraries and tools."""

_QT6_MODULES = [
    "Qt6Core",
    "Qt6Gui",
    "Qt6Qml",
    "Qt6Quick",
    "Qt6QuickControls2",
]

def _qt6_repository_impl(repository_ctx):
    pkg_config = repository_ctx.which("pkg-config")
    if not pkg_config:
        fail("pkg-config was not found in PATH")

    cflags_res = repository_ctx.execute([pkg_config, "--cflags"] + _QT6_MODULES)
    if cflags_res.return_code != 0:
        fail("pkg-config --cflags failed:\n" + cflags_res.stderr)

    libs_res = repository_ctx.execute([pkg_config, "--libs"] + _QT6_MODULES)
    if libs_res.return_code != 0:
        fail("pkg-config --libs failed:\n" + libs_res.stderr)

    libexec_res = repository_ctx.execute(
        [pkg_config, "--variable=libexecdir", "Qt6Core"],
    )
    if libexec_res.return_code != 0:
        fail("pkg-config --variable=libexecdir Qt6Core failed:\n" +
             libexec_res.stderr)

    include_dirs = []
    defines = []
    for token in cflags_res.stdout.strip().split(" "):
        if not token:
            continue
        if token.startswith("-I"):
            include_dir = token[2:]
            if include_dir not in include_dirs:
                include_dirs.append(include_dir)
        elif token.startswith("-D"):
            defines.append(token[2:])

    inc_names = []
    for idx, inc_dir in enumerate(include_dirs):
        name = "inc_{}".format(idx)
        repository_ctx.symlink(inc_dir, name)
        inc_names.append(name)

    linkopts = [t for t in libs_res.stdout.strip().split(" ") if t]

    libexecdir = libexec_res.stdout.strip()
    rcc_path = libexecdir + "/rcc"
    if not repository_ctx.path(rcc_path).exists:
        rcc_bin = repository_ctx.which("rcc")
        if not rcc_bin:
            fail("Qt6 rcc not found at {} or in PATH".format(rcc_path))
        rcc_path = rcc_bin
    repository_ctx.symlink(rcc_path, "rcc")

    hdr_globs = [name + "/**" for name in inc_names]
    build_content = """load("@rules_cc//cc:cc_library.bzl", "cc_library")

package(default_visibility = ["//visibility:public"])

exports_files(["rcc"])

cc_library(
    name = "quick_controls2",
    hdrs = glob({hdr_globs}, allow_empty = True),
    defines = {defines},
    includes = {includes},
    linkopts = {linkopts},
)
""".format(
        hdr_globs = json.encode(hdr_globs),
        defines = json.encode(defines),
        includes = json.encode(inc_names),
        linkopts = json.encode(linkopts),
    )
    repository_ctx.file("BUILD.bazel", build_content)

_qt6_repository = repository_rule(
    implementation = _qt6_repository_impl,
    local = True,
)

def _qt6_ext_impl(_module_ctx):
    _qt6_repository(name = "qt6")

qt6_ext = module_extension(
    implementation = _qt6_ext_impl,
)
