# Copyright lowRISC contributors (OpenTitan project).
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0

load(
    "@bazel_tools//tools/build_defs/repo:http.bzl",
    "http_archive",
    "http_file",
)

# List of archive extensions which comes directly from http.bzl
_BAZEL_SUPPORTED_ARCHIVE_FORMATS = [
    "zip",
    "jar",
    "war",
    "aar",
    "nupkg",
    "whl",
    "tar",
    "tar.gz",
    "tgz",
    "gz",
    "tar.xz",
    "txz",
    "xz",
    "tar.zst",
    "tzst",
    "zst",
    "tar.bz2",
    "tbz",
    "bz2",
    "ar",
    "deb",
    "7z",
    "tar.br",
    "br",
]

def _hub_repo_impl(rctx):
    for folder_name, spoke_file in rctx.attr.repo_mapping.items():
        # Get the absolute path to the spoke repository's root
        # using the label of a file in the root of the spoke repository.
        spoke_path = rctx.path(spoke_file).dirname

        # Symlink the entire spoke repo to a top-level folder in the hub
        rctx.symlink(spoke_path, folder_name)

    # Create a root BUILD file so Bazel recognizes these as packages
    rctx.file("BUILD.bazel", "# Hub Root")

hub_repo = repository_rule(
    implementation = _hub_repo_impl,
    attrs = {"repo_mapping": attr.string_keyed_label_dict(
        doc = "Map hub symlink names to spoke repositories.  The spoke repo should be the label of a file in the root of the spoke repo (e.g. BUILD.bazel)",
    )},
)

# Important note: this dictionary is read and modified by the release script (script/release.py).
# Therefore, it needs to remain a constant dictionary which can be parsed by the python ast module.
_ARCHIVES = {
    "presign_perso": {
        "url": "https://github.com/lowRISC/ot-sku/releases/download/FAKE_BUILD_20260518_rc00/presign_perso.tar.xz",
    },
    "presign_rom_ext": {
        "url": "https://github.com/lowRISC/ot-sku/releases/download/FAKE_BUILD_20260518_rc00/presign_rom_ext.tar.xz",
    },
    "perso_release": {
        "url": "https://github.com/lowRISC/ot-sku/releases/download/FAKE_RELEASE_20260518_rc00/perso_release.tar.xz",
    },
    "rom_ext_release": {
        "url": "https://github.com/lowRISC/ot-sku/releases/download/FAKE_RELEASE_20260518_rc00/rom_ext_release.tar.xz",
    },
}

def _extra_impl(_mctx):
    bazel_build_files = {}  # Keyed on archive name, the build file to use

    for (name, info) in _ARCHIVES.items():
        # Copy the dict (excluding digest) otherise we'll modify _ARCHIVES
        info_args = {k: v for k, v in info.items() if k != "digest"}

        if "digest" in info:
            # We have a digest, check it's formatting
            first_part, sep, second_part = info["digest"].partition(":")

            if sep and first_part != "sha256":
                # Hash prefix is specified but not valid
                fail("Bad hash type in ARCHIVES list: '{}' is not supported".format(first_part))
            else:
                # Grab the digest value
                # Also support sha256 digests with value and no hash-type prefix
                info_args["sha256"] = second_part if sep else first_part

        # Check whether we have an archive or not
        handled = False
        for arch_ext in _BAZEL_SUPPORTED_ARCHIVE_FORMATS:
            if "url" in info and info["url"].endswith(arch_ext):
                # Is an archive
                http_archive(
                    name = name,
                    **info_args
                )

                # Build file which comes from the Archive
                bazel_build_files[name] = "@{}//:BUILD.bazel".format(name)
                handled = True
                break

        if not handled:
            http_file(
                name = name,
                **info_args
            )

            # Build file which is automatically created by http_file
            bazel_build_files[name] = "@{}//file:BUILD".format(name)

    hub_repo(
        name = "provisioning_exts_extra",
        repo_mapping = {
            name: bazel_build_files[name]
            for name in _ARCHIVES
        },
    )

extra = module_extension(
    implementation = _extra_impl,
)
