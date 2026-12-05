<!--
# Copyright lowRISC contributors (OpenTitan project).
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0
-->

# SKUs

For each SKU `sku`, we define 3 variants:
1. `sku` is the SKU itself.
   Binaries are signed offline and integrated via a GitHub Release flow (see [`create_release.md`](./create_release.md)), which they are then sourced from.
   The DICE CA key for endorsing the Unique Device Secret (UDS) is private - known only to the manufacturer - and so this SKU cannot be tested in online FPGA flows.
2. `sku_staging` is a staging variant, which is the exact same as `sku`, except that it can be used in online FPGA flows, as it uses OpenTitan's `emulation_dice_ca` with a fake CA key checked into upstream OpenTitan for UDS endorsement.
   This allows for the full manufacturing flow to be tested on an FPGA, using the same signed binaries sourced from GitHub releases via an offline signing ceremony.
3. `sku_emulation` is an emulation variant of the SKU.
   This is intended to use the same OTP configuration as `sku`, except for the root Creator code signing keys, for which it instead uses the fake signing keys defined in OpenTitan.
   This SKU can thus be used to test full signing flows without requiring any manual, offline steps.

To summarize: the staging variant allows full FPGA testing of offline signed artifacts via use of a fake endorsement key and certificate, and the emulation variant only uses fake keys from OpenTitan so you can run the full flow online without an offline signing step.

[`skus/cfg.bzl`](../skus/cfg.bzl) and [`skus/open/orchestrator/BUILD`](../skus/open/orchestrator/BUILD) currently define the `ot01` SKU (and its `ot01_staging` and `ot01_emulation` counterparts).
This is the first iteration of the Open Market SKU.
