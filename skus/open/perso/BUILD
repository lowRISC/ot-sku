# Copyright lowRISC contributors (OpenTitan project).
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0

load(
    "@lowrisc_opentitan//rules:signing.bzl",
    "offline_presigning_artifacts",
    "offline_signature_attach",
    "signature_test",
)
load("@provisioning_exts//:cfg.bzl", "EXT_EARLGREY_SKUS")
load("@rules_pkg//pkg:tar.bzl", "pkg_tar")
load("//:cfg.bzl", "STANDARD_SKUS")

package(default_visibility = ["//visibility:public"])

[
    offline_presigning_artifacts(
        name = "provisioning_{}".format(sku),
        testonly = True,
        srcs = [
            "@lowrisc_opentitan//sw/device/silicon_creator/manuf/base:ft_personalize_{}".format(sku),
            "@lowrisc_opentitan//sw/device/silicon_creator/manuf/base:ft_flash_scramble_{}".format(sku),
        ],
        ecdsa_key = EXT_EARLGREY_SKUS[sku]["ecdsa_key"],
        manifest = "@lowrisc_opentitan//sw/device/silicon_creator/manuf/base:manifest_perso",
        spx_key = EXT_EARLGREY_SKUS[sku]["spx_key"],
        tags = ["manual"],
    )
    for sku in STANDARD_SKUS.keys()
]

[
    filegroup(
        name = "binaries_{}".format(sku),
        testonly = True,
        srcs = ["provisioning_{}".format(sku)],
        output_group = "binary",
        tags = ["manual"],
    )
    for sku in STANDARD_SKUS.keys()
]

[
    pkg_tar(
        name = "presign_perso_{}".format(sku),
        testonly = True,
        srcs = [
            "@provisioning_exts//shared/repo:presign_repo",
            ":provisioning_{}".format(sku),
            ":binaries_{}".format(sku),
        ],
        extension = "tar.xz",
        mode = "0644",
        tags = ["manual"],
    )
    for sku in STANDARD_SKUS.keys()
]

[
    offline_signature_attach(
        name = "signed_{}".format(sku),
        testonly = True,
        srcs = [
            "@provisioning_exts_extra//presign_perso_{}:presigned".format(sku),
        ],
        ecdsa_signatures = [
            "{}:ecdsa_signatures_{}".format(
                EXT_EARLGREY_SKUS[sku]["signature_prefix"],
                sku,
            ),
        ],
        spx_signatures = [
            "{}:spx_signatures_{}".format(
                EXT_EARLGREY_SKUS[sku]["signature_prefix"],
                sku,
            ),
        ],
        tags = ["manual"],
    )
    for sku in STANDARD_SKUS.keys()
]

[
    signature_test(
        name = "signature_test_{}".format(sku),
        srcs = [
            ":signed_{}".format(sku),
        ],
        ecdsa_key = EXT_EARLGREY_SKUS[sku]["ecdsa_key"],
        spx_key = EXT_EARLGREY_SKUS[sku]["spx_key"],
        tags = ["manual"],
    )
    for sku in STANDARD_SKUS.keys()
]

[
    pkg_tar(
        name = "perso_release_{}".format(sku),
        testonly = True,
        srcs = [
            ":signed_{}".format(sku),
            "@provisioning_exts//shared/repo:file_repo",
        ],
        extension = "tar.xz",
        mode = "0644",
        tags = ["manual"],
    )
    for sku in STANDARD_SKUS.keys()
]
