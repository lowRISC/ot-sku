# Copyright lowRISC contributors (OpenTitan project).
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0

load("//open/keys:defs.bzl", "make_keysets")

package(default_visibility = ["//visibility:public"])

exports_files(["nuvoton_ot00_owner.json5"])

filegroup(
    name = "all_keys",
    # Currently, only DER keys are used.
    srcs = glob(["*.der"]) + glob(
        ["*.pem"],
        allow_empty = True,
    ),
)

_ROT_KEYSETS = {
    "ECDSA": {
        "keytype": "ecdsa",
        "profile": "nuvoton-ot00-app",
        "tool": "@lowrisc_opentitan//signing:token",
        "build_setting_default": "",
        "keydata": [
            {
                "key": {"nuvoton-ot00-app-ecdsa-prod-0.pub.der": "nuvoton-ot00-app-ecdsa-prod-0"},
            },
            {
                "key": {"nuvoton-ot00-app-ecdsa-prod-1.pub.der": "nuvoton-ot00-app-ecdsa-prod-1"},
            },
            {
                "key": {"nuvoton-ot00-app-ecdsa-dev-0.pub.der": "nuvoton-ot00-app-ecdsa-dev-0"},
            },
        ],
    },
    "SPX": {
        "keytype": "slh-dsa",
        "profile": "nuvoton-ot00-app",
        "tool": "@lowrisc_opentitan//signing:token",
        "build_setting_default": "",
        "keydata": [
            {
                "key": {"nuvoton-ot00-app-slhdsa-prod-0.pub.der": "nuvoton-ot00-app-slhdsa-prod-0:domain=PreHashedSha256"},
            },
            {
                "key": {"nuvoton-ot00-app-slhdsa-prod-1.pub.der": "nuvoton-ot00-app-slhdsa-prod-1:domain=PreHashedSha256"},
            },
            {
                "key": {"nuvoton-ot00-app-slhdsa-dev-0.pub.der": "nuvoton-ot00-app-slhdsa-dev-0:domain=PreHashedSha256"},
            },
        ],
    },
}

make_keysets(
    name = "ownerkeysets",
    keyset_config_dict = _ROT_KEYSETS,
)
