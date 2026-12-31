# Copyright lowRISC contributors (OpenTitan project).
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0

load("@provisioning_exts//:cfg.bzl", "EXT_EARLGREY_SKUS")

package(default_visibility = ["//visibility:public"])

# Upstream OpenTitan requires ecdsa_signatures and spx_signatures rules to be defined because
# (at the moment at least) it doesn't read into SKU subfolders and will only pick up signatures
# from the "signature_prefix" key.
# To allow upstream to still work, if upstream rules are used, define empty filesets. This will have
# the equivalence to settings "signature_prefix = None" in the the SKU config.
filegroup(
    name = "ecdsa_signatures",
    srcs = [],
)

filegroup(
    name = "spx_signatures",
    srcs = [],
)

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
