# Copyright lowRISC contributors (OpenTitan project).
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0

load("@provisioning_exts//:cfg.bzl", "EXT_EARLGREY_SKUS")

package(default_visibility = ["//visibility:public"])

[
    filegroup(
        name = "ecdsa_signatures_{}".format(sku),
        srcs = glob(
            ["{}/*{}*.ecdsa_sig".format(sku, sku)],
            allow_empty = True,
        ),
    )
    for sku in EXT_EARLGREY_SKUS.keys()
]

[
    filegroup(
        name = "spx_signatures_{}".format(sku),
        srcs = glob(
            ["{}/*{}*.slh_dsa_sig".format(sku, sku)],
            allow_empty = True,
        ),
    )
    for sku in EXT_EARLGREY_SKUS.keys()
]
