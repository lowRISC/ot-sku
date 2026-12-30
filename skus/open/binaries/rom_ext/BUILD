# Copyright lowRISC contributors (OpenTitan project).
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0

load("@lowrisc_opentitan//rules:files.bzl", "copy_files")
# TODO: When signed `ot01` ML-DSA ROM_EXT release binaries are available in
# `rom_ext_release`, restore these loads and enable `signature_test` and
# `rom_ext_dice_mldsa_prod`.
# load("@lowrisc_opentitan//hw/top_earlgrey:defs.bzl", "EARLGREY_MLDSA_SLOTS_NORMAL")
# load("@lowrisc_opentitan//rules/opentitan:cc.bzl", "exec_env_filegroup")
# load("@lowrisc_opentitan//rules:signing.bzl", "signature_test")
# load("@provisioning_exts//:cfg.bzl", "EXT_EARLGREY_SKUS")

package(default_visibility = ["//visibility:public"])

# TODO: we probably don't want to hardcode a specific SKU everywhere...
SKU = "ot01"

copy_files(
    name = "copy_signed",
    testonly = True,
    srcs = [
        "//open/rom_ext:signed",
    ],
    relative_to = ":BUILD",
    tags = ["manual"],
    workspace_env = "PROV_EXTS_DIR",
)

# TODO: When signed `ot01` ML-DSA ROM_EXT release binaries are available in
# `rom_ext_release`, enable `signature_test` and `rom_ext_dice_mldsa_prod`.
# signature_test(
#     name = "signature_test",
#     srcs = [
#         "@provisioning_exts_extra//rom_ext_release:rom_ext_dice_mldsa_prod_slot_virtual_fpga_cw310.signed.bin",
#         "@provisioning_exts_extra//rom_ext_release:rom_ext_dice_mldsa_prod_slot_virtual_fpga_cw340.signed.bin",
#         "@provisioning_exts_extra//rom_ext_release:rom_ext_dice_mldsa_prod_slot_virtual_silicon_creator.signed.bin",
#     ],
#     ecdsa_key = EXT_EARLGREY_SKUS[SKU]["ecdsa_key"],
#     spx_key = EXT_EARLGREY_SKUS[SKU]["spx_key"],
#     tags = ["manual"],
# )
#
# exec_env_filegroup(
#     name = "rom_ext_dice_mldsa_prod",
#     testonly = True,
#     exec_env = {
#         "@lowrisc_opentitan//hw/top_earlgrey:fpga_hyper310_rom_with_fake_keys": "cw310",
#         "@lowrisc_opentitan//hw/top_earlgrey:fpga_cw340_rom_with_fake_keys": "cw340",
#         "@lowrisc_opentitan//hw/top_earlgrey:silicon_creator": "silicon",
#     },
#     files = {
#         "@provisioning_exts_extra//rom_ext_release:rom_ext_dice_mldsa_prod_slot_virtual_fpga_cw310.signed.bin": "cw310",
#         "@provisioning_exts_extra//rom_ext_release:rom_ext_dice_mldsa_prod_slot_virtual_fpga_cw340.signed.bin": "cw340",
#         "@provisioning_exts_extra//rom_ext_release:rom_ext_dice_mldsa_prod_slot_virtual_silicon_creator.signed.bin": "silicon",
#     },
#     slot_spec = EARLGREY_MLDSA_SLOTS_NORMAL,
# )
