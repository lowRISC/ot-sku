# Copyright lowRISC contributors (OpenTitan project).
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0

# SKU: OE01 (emulation variant for `ot01`).
# Version: 00.

load(
    "@provisioning_exts//shared/otp:common.bzl",
    "otp_c_lib_and_personalized_images",
)

package(default_visibility = ["//visibility:public"])

################################################################################
# C library containing OTP constants to build FT individualization binary and
# personalized OTP images for FPGA testing.
################################################################################

otp_c_lib_and_personalized_images(
    image_seed = "@provisioning_exts//open/otp/ot01:otp_json_image_seed",
    sw_overlays = [
        "@provisioning_exts//open/otp/ot01:otp_json_creator_sw_cfg",
        "@provisioning_exts//open/otp/ot01:otp_json_owner_sw_cfg",
        "@provisioning_exts//open/otp/ot01:alert_digest_cfg",
        # For the Emulation Open SKU, fake keys for signing are sourced from
        # OpenTitan, so we also source the `ROT_CREATOR_AUTH_*` OTP config from there.
        "@lowrisc_opentitan//sw/device/silicon_creator/rom/keys/fake/otp:json_rot_keys",
    ],
)
