# Copyright lowRISC contributors (OpenTitan project).
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0

package(default_visibility = ["//visibility:public"])

# Support multiple possible UDS templates.
# Add new templates here - must be named uds_*.hjson.
# Reference in the `uds_template` field of your SKU definition.
exports_files(
    glob(
        [
            "uds_*.hjson",
        ],
        allow_empty = True,
    ),
)
