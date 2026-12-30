# Copyright lowRISC contributors (OpenTitan project).
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0

""" This file contains the root keyset definitions for a root keyset called
    "nuvoton_ot00".  The dictionary here and defined keysets and OTP are local
    to nuvoton_ot00 root set of keys.

    To add another root keyset, create a new folder and a copy of this file in it,
    add your public keys here and modify the dictionary _ROT_OTP_KEYSETS accordingly.
"""

load("@lowrisc_opentitan//rules:const.bzl", "CONST")
load(
    "@lowrisc_opentitan//rules:otp.bzl",
    "otp_hex",
)
load("//open/keys:defs.bzl", "make_keysets", "make_otp_partitions", "print_otp_partitions")

package(default_visibility = ["//visibility:public"])

_ROT_OTP_KEYSETS = {
    "ECDSA": {
        "keytype": "ecdsa",
        "profile": "earlgrey-a2-open-root",
        "tool": "@lowrisc_opentitan//signing:token",
        "build_setting_default": "",
        # Keys is an ordered list 0..3 for the keys in the OTP
        # Order is important
        "keydata": [
            {
                "type": otp_hex(CONST.SIGVERIFY.KEY_TYPE.PROD),
                "key": {"ot00-earlgrey-a2-root-ecdsa-prod-0.pub.der": "ot00-earlgrey-a2-root-ecdsa-prod-0"},
                "state": otp_hex(CONST.SIGVERIFY.KEY_STATE.PROVISIONED),
            },
            {
                "type": otp_hex(CONST.SIGVERIFY.KEY_TYPE.PROD),
                "key": {"ot00-earlgrey-a2-root-ecdsa-prod-1.pub.der": "ot00-earlgrey-a2-root-ecdsa-prod-1"},
                "state": otp_hex(CONST.SIGVERIFY.KEY_STATE.PROVISIONED),
            },
            {
                "type": otp_hex(CONST.SIGVERIFY.KEY_TYPE.PROD),
                "key": {"ot00-earlgrey-a2-root-ecdsa-prod-2.pub.der": "ot00-earlgrey-a2-root-ecdsa-prod-2"},
                "state": otp_hex(CONST.SIGVERIFY.KEY_STATE.PROVISIONED),
            },
            {
                "type": otp_hex(CONST.SIGVERIFY.KEY_TYPE.DEV),
                "key": {"ot00-earlgrey-a2-root-ecdsa-dev-0.pub.der": "ot00-earlgrey-a2-root-ecdsa-dev-0"},
                "state": otp_hex(CONST.SIGVERIFY.KEY_STATE.PROVISIONED),
            },
        ],
    },
    "SPX": {
        "keytype": "slh-dsa",
        "profile": "earlgrey-a2-open-root",
        "tool": "@lowrisc_opentitan//signing:token",
        "build_setting_default": "",
        # Keys is an ordered list 0..3 for the keys in the OTP
        # Order is important
        "keydata": [
            {
                "type": otp_hex(CONST.SIGVERIFY.KEY_TYPE.PROD),
                "key": {"ot00-earlgrey-a2-root-slhdsa-prod-0.pub.der": "ot00-earlgrey-a2-root-slhdsa-prod-0:domain=PreHashedSha256"},
                "state": otp_hex(CONST.SIGVERIFY.KEY_STATE.PROVISIONED),
                "config": otp_hex(CONST.SPX_CONFIG_ID.SHA2_128S_PREHASH),
            },
            {
                "type": otp_hex(CONST.SIGVERIFY.KEY_TYPE.PROD),
                "key": {"ot00-earlgrey-a2-root-slhdsa-prod-1.pub.der": "ot00-earlgrey-a2-root-slhdsa-prod-1:domain=PreHashedSha256"},
                "state": otp_hex(CONST.SIGVERIFY.KEY_STATE.PROVISIONED),
                "config": otp_hex(CONST.SPX_CONFIG_ID.SHA2_128S_PREHASH),
            },
            {
                "type": otp_hex(CONST.SIGVERIFY.KEY_TYPE.PROD),
                "key": {"ot00-earlgrey-a2-root-slhdsa-prod-2.pub.der": "ot00-earlgrey-a2-root-slhdsa-prod-2:domain=PreHashedSha256"},
                "state": otp_hex(CONST.SIGVERIFY.KEY_STATE.PROVISIONED),
                "config": otp_hex(CONST.SPX_CONFIG_ID.SHA2_128S_PREHASH),
            },
            {
                "type": otp_hex(CONST.SIGVERIFY.KEY_TYPE.DEV),
                "key": {"ot00-earlgrey-a2-root-slhdsa-dev-0.pub.der": "ot00-earlgrey-a2-root-slhdsa-dev-0:domain=PreHashedSha256"},
                "state": otp_hex(CONST.SIGVERIFY.KEY_STATE.PROVISIONED),
                "config": otp_hex(CONST.SPX_CONFIG_ID.SHA2_128S_PREHASH),
            },
        ],
    },
}

make_keysets(
    name = "rootkeysets",
    keyset_config_dict = _ROT_OTP_KEYSETS,
)

make_otp_partitions(
    name = "rootkeyotps",
    otp_keyset_info = _ROT_OTP_KEYSETS,
)

# `bazel run ${OVERRIDE_ARGS} @provisioning_exts//open/keys/root/nuvoton_ot00:print_rootkeyotps`
# on this target to print the root key OTP partitions for auditing, testing or debugging purposes.
print_otp_partitions(
    name = "print_rootkeyotps",
    otp_partitions = ":rootkeyotps",
)
