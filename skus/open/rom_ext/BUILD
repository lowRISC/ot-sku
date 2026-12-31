# Copyright lowRISC contributors (OpenTitan project).
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0

load("@lowrisc_opentitan//rules:const.bzl", "CONST", "hex")
load("@lowrisc_opentitan//rules:manifest.bzl", "manifest")
load("@lowrisc_opentitan//rules:ownership.bzl", "bin2c", "owner_block_binary")
load("@lowrisc_opentitan//rules:signing.bzl", "offline_presigning_artifacts", "offline_signature_attach", "signature_test")
load("@lowrisc_opentitan//rules/opentitan:defs.bzl", "opentitan_binary")
load(
    "@lowrisc_opentitan//sw/device/silicon_creator/rom_ext:defs.bzl",
    "ROM_EXT_VERSION",
)
load("@provisioning_exts//:cfg.bzl", "EXT_EARLGREY_SKUS")
load("@provisioning_exts//:downstream.bzl", "DOWNSTREAM")
load("@provisioning_exts//open/keys/owner:owners_cfg.bzl", "OWNER_KEYS")
load("@rules_cc//cc:cc_library.bzl", "cc_library")
load("@rules_pkg//pkg:tar.bzl", "pkg_tar")
load("//:cfg.bzl", "STANDARD_SKUS")

package(default_visibility = ["//visibility:public"])

manifest(d = {
    "name": "manifest_open",
    "identifier": hex(CONST.ROM_EXT),
    "version_major": ROM_EXT_VERSION.MAJOR,
    "version_minor": ROM_EXT_VERSION.MINOR,
    "security_version": DOWNSTREAM.SECURITY_VERSION,
    "secver_write": "true",
    "visibility": ["//visibility:public"],
})

# Apply -Oz and size optimization and use LLD when building the ROM_EXT.
ROM_EXT_BAZEL_FEATURES = [
    "minsize",
    "use_lld",
]

# FIXME: is this target really useful? It's not used in any other place
# NOTE: This target now created for every SKU, ALL of them are now marked testonly = True
# as this is for testing purposes. Each SKU will use the defined owner as per EXT_EARLGREY_SKUS
# (as "Fake_Keys_xxx" already are marked), non-test SKUs will use true owner keys.
# To test that the prod-signed GB ROM_EXT boots on the FPGA, you need a bitstream
# with the gb keys pre-programmed into OTP.
# You can manually create such a bitstream (from the OpenTitan repo):
#
# bazel build //hw/bitstream/universal:splice \
#   --//hw/bitstream/universal:env=//hw/top_earlgrey:fpga_hyper310_rom_ext \
#   --//hw/bitstream/universal:otp=@provisioning_exts//open/otp/ot01:ot01_otp_img_prod_manuf_personalized

[
    opentitan_binary(
        name = "rom_ext_dice_x509_fake_slot_virtual_{}".format(sku),
        testonly = True,  # See note above - all targets marked testonly
        ecdsa_key = select({
            "@lowrisc_opentitan//signing:test_keys": {"@lowrisc_opentitan//sw/device/silicon_creator/rom/keys/fake/ecdsa:ecdsa_keyset": "prod_key_0"},
            "//conditions:default": EXT_EARLGREY_SKUS[sku]["ecdsa_key"],
        }),
        exec_env = [
            "@lowrisc_opentitan//hw/top_earlgrey:silicon_creator",
            "@lowrisc_opentitan//hw/top_earlgrey:fpga_cw310",
            "@lowrisc_opentitan//hw/top_earlgrey:fpga_cw340",
        ],
        extra_bazel_features = ROM_EXT_BAZEL_FEATURES,
        linker_script = "@lowrisc_opentitan//sw/device/silicon_creator/rom_ext:ld_slot_virtual",
        # In order to prevent the linker from prematurely discarding symbols, we
        # need to give the CRT library last.
        linkopts = [
            "$(location @lowrisc_opentitan//sw/device/silicon_creator/rom_ext:rom_ext_dice_x509)",
            "$(location @lowrisc_opentitan//sw/device/lib/crt)",
        ],
        manifest = ":manifest_open",
        spx_key = select({
            "@lowrisc_opentitan//signing:test_keys": {"@lowrisc_opentitan//sw/device/silicon_creator/rom/keys/fake/slh_dsa:slh_dsa_keyset": "prod_key_0"},
            "//conditions:default": EXT_EARLGREY_SKUS[sku]["spx_key"],
        }),
        # Include the SKU's ownership libraries for FPGA testing, where
        # ownership information does not persist across bitstream reloads.
        deps = [
            "@lowrisc_opentitan//sw/device/lib/crt",
            "@lowrisc_opentitan//sw/device/silicon_creator/lib:manifest_def",
            "@lowrisc_opentitan//sw/device/silicon_creator/lib/ownership:isfb_null",
            "@lowrisc_opentitan//sw/device/silicon_creator/lib/rescue:rescue_usbdfu",
            "@lowrisc_opentitan//sw/device/silicon_creator/rom_ext:rom_ext_dice_x509",
            "@lowrisc_opentitan//sw/device/silicon_creator/rom_ext/imm_section:main_section_dice_x509_slot_virtual",
        ] + EXT_EARLGREY_SKUS[sku].get("ownership_libs", []),  # Add ownership library as defined for the SKU
    )
    for sku in STANDARD_SKUS.keys()
]

# We want to generate rom_ext targets which include the SKU inside the filename
# as it makes it easier to spot the signatures generated manually.
[
    opentitan_binary(
        name = "rom_ext_dice_x509_prod_slot_virtual_{}".format(sku),
        exec_env = [
            "@lowrisc_opentitan//hw/top_earlgrey:silicon_creator",
            "@lowrisc_opentitan//hw/top_earlgrey:fpga_cw310",
            "@lowrisc_opentitan//hw/top_earlgrey:fpga_cw340",
        ],
        extra_bazel_features = ROM_EXT_BAZEL_FEATURES,
        linker_script = "@lowrisc_opentitan//sw/device/silicon_creator/rom_ext:ld_slot_virtual",
        linkopts = [
            "$(location @lowrisc_opentitan//sw/device/silicon_creator/rom_ext:rom_ext_dice_x509)",
            "$(location @lowrisc_opentitan//sw/device/lib/crt)",
        ],
        deps = [
            # The owner C library is excluded from the real ROM_EXT,
            # as chips maintain their ownership configuration in flash.
            "@lowrisc_opentitan//sw/device/lib/crt",
            "@lowrisc_opentitan//sw/device/silicon_creator/lib:manifest_def",
            "@lowrisc_opentitan//sw/device/silicon_creator/lib/ownership:isfb_null",
            "@lowrisc_opentitan//sw/device/silicon_creator/lib/rescue:rescue_usbdfu",
            "@lowrisc_opentitan//sw/device/silicon_creator/rom_ext:rom_ext_dice_x509",
            "@lowrisc_opentitan//sw/device/silicon_creator/rom_ext/imm_section:main_section_dice_x509_slot_virtual",
        ],
    )
    for sku in EXT_EARLGREY_SKUS.keys()
]

[
    offline_presigning_artifacts(
        name = "rom_ext_{}".format(sku),
        testonly = True,
        srcs = [":rom_ext_dice_x509_prod_slot_virtual_{}".format(sku)],
        ecdsa_key = EXT_EARLGREY_SKUS[sku]["ecdsa_key"],
        manifest = ":manifest_open",
        spx_key = EXT_EARLGREY_SKUS[sku]["spx_key"],
        tags = ["manual"],
    )
    for sku in STANDARD_SKUS.keys()
]

# We want to publish pre-signed binaries in the presign package.
# Use a filegroup to capture the binary output group.
[
    filegroup(
        name = "binaries_{}".format(sku),
        testonly = True,
        srcs = [":rom_ext_{}".format(sku)],
        output_group = "binary",
        tags = ["manual"],
    )
    for sku in STANDARD_SKUS.keys()
]

[
    pkg_tar(
        name = "presign_rom_ext_{}".format(sku),
        testonly = True,
        srcs = [
            ":binaries_{}".format(sku),
            ":rom_ext_{}".format(sku),
            "@provisioning_exts//shared/repo:presign_repo",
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
            "@provisioning_exts_extra//presign_rom_ext_{}:presigned".format(sku),
        ],
        ecdsa_signatures = [
            "//open/signatures/rom_ext:ecdsa_signatures_{}".format(sku),
        ],
        spx_signatures = [
            "//open/signatures/rom_ext:spx_signatures_{}".format(sku),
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

# Create an owner library for every set of owner keys
# (ref @provisioning_exts//open/keys/owner/)

[
    owner_block_binary(
        name = "owner_config_bin_{}".format(name),
        src = cfg["owner_json"],
        keys = [cfg["all_keys"]],
        relative_to = "//:BUILD.bazel",
    )
    for (name, cfg) in OWNER_KEYS.items()
]

[
    bin2c(
        name = "owner_config_{}".format(name),
        src = ":owner_config_bin_{}".format(name),
        var_name = "open_owner",
    )
    for name in OWNER_KEYS.keys()
]

[
    cc_library(
        name = "owner_{}".format(name),
        srcs = [
            "owner.c",
            ":owner_config_{}".format(name),
        ],
        deps = [
            "@lowrisc_opentitan//sw/device/silicon_creator/lib:boot_data",
            "@lowrisc_opentitan//sw/device/silicon_creator/lib/drivers:flash_ctrl",
            "@lowrisc_opentitan//sw/device/silicon_creator/lib/ownership",
            "@lowrisc_opentitan//sw/device/silicon_creator/lib/ownership:datatypes",
            "@lowrisc_opentitan//sw/device/silicon_creator/lib/ownership:owner_block",
        ],
        alwayslink = True,
    )
    for name in OWNER_KEYS.keys()
]

[
    pkg_tar(
        name = "rom_ext_release_{}".format(sku),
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
