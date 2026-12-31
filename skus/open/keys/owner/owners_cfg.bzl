# Copyright lowRISC contributors (OpenTitan project).
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0

""" Defines all owner key sets that exist. """

# Add a folder for the owner keys and BUILD file (copy from existing as template).
# Then add an entry in this dictionary whereby the key is the name.
OWNER_KEYS = {
    "nuvoton-ot00": {
        "all_keys": "@provisioning_exts//open/keys/owner/nuvoton_ot00:all_keys",
        "ecdsa_keyset": "@provisioning_exts//open/keys/owner/nuvoton_ot00:ownerkeysets_ECDSA",
        "spx_keyset": "@provisioning_exts//open/keys/owner/nuvoton_ot00:ownerkeysets_SPX",
        "owner_json": "@provisioning_exts//open/keys/owner/nuvoton_ot00:nuvoton_ot00_owner.json5",
    },
}
