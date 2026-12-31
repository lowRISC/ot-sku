# Copyright lowRISC contributors (OpenTitan project).
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0

load("@lowrisc_opentitan//rules:sku.bzl", "sku_cert")
load("//:cfg.bzl", "STANDARD_SKUS")
load("//open/keys/ca:ca_configs.bzl", "CA_CONFIGS")
load("//open/orchestrator:defs.bzl", "standard_sku_cfg")

package(default_visibility = ["//visibility:public"])

# Generate a CA sku_cert for every CA. There may be more than one CA defined, and multiple
# SKUs may share a CA.
[
    sku_cert(
        name = "dice_ca_{}".format(ca),
        certificate = ca_cfg["certificate"],
        key = ca_cfg["keys"].values()[0],
        key_id = ca_cfg["key_id"],
        key_type = ca_cfg.get("sku_cert_keytype") or "Token",
    )
    for (ca, ca_cfg) in CA_CONFIGS.items()
]

# Automatically define configurations for standard SKUs.
[
    standard_sku_cfg(
        name = sku,
        cfg = cfg,
    )
    for (sku, cfg) in STANDARD_SKUS.items()
]
