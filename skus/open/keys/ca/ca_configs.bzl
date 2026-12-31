# Copyright lowRISC contributors (OpenTitan project).
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0

# Define your CA certificate information below.  Add a new named entry for a new CA
# and then specify:
# - The X.509 certificate (which you can generate from a config with openssl or similar)
# - Unlock keys (referencing opentitan as needed)
# - The public key data as dictionary for a keyset (e.g file -> string label pair)
# - key_id, the certificate's subjectKeyIdentifier as 0x plus 40 UPPERCASE hex digits
# - keytype (algorithm) and profile
# - sku_cert_keytype (one of "Raw" or "Token" or None, defaults to "Token")
# Add one entry per CA. SKUs that share a CA can use the same generated targets.

# CA_CONFIGS is checked early in the build for mis-formatting in the key ID or number of
# supplied keys. For additional checks, run:
# `bazelisk.sh build ${MODULE_OVERRIDE} @provisioning_exts//open/ca/keys/ca:check_all_ca_key_ids`
# On mismatch, this will report the expected key ID by reading the subjectKeyIdentifier from the
# certificate and therefore can be used to derive the correct key_id value if this is required.
# It can also be generated with `openssl x509 -in cert.pem -noout -ext subjectKeyIdentifier`
CA_CONFIGS = {

    # Nuvoton_ot00 CA
    "nuvoton_ot00": {
        "certificate": "@provisioning_exts//open/keys/ca:dice_ca.pem",
        "key_id": "0x7CDDE6D1C7C7B3A87233A3EF92FD2159A09308DC",
        "srcs": [
            # The fake RMA unlock token wrapping key is used for FPGA testing.
            "@lowrisc_opentitan//sw/device/silicon_creator/manuf/keys/fake:rma_unlock_enc_rsa3072.pub.der",
            # The sival RMA unlock token wrapping key is shared amongst SKUs for sample chips only.
            "@lowrisc_opentitan//sw/device/silicon_creator/manuf/keys/sival:rma_unlock_enc_rsa3072.pub.der",
        ],
        # We expect a single key here
        "keys": {
            "nuvoton-ot00-ca-ecdsa-0.pub.der": "nuvoton-ot00-ca-ecdsa-0",
        },
        "keytype": "ecdsa",
        "profile": "nuvoton-ot00-ca",
        "tool": "@lowrisc_opentitan//signing:token",
        "sku_cert_keytype": "Token",
    },

    # Add another CA here as needed
}

def _validate_ca_configs(ca_configs):
    """ Basic validity checks on CA_CONFIGS dict. """
    for ca, ca_cfg in ca_configs.items():
        if len(ca_cfg["keys"]) != 1:
            fail(
                "CA {} must define exactly one key; found {}".format(
                    ca,
                    len(ca_cfg["keys"]),
                ),
            )

        key_id = ca_cfg.get("key_id")
        if key_id == None:
            fail("CA {} must define key_id".format(ca))
        if type(key_id) != "string" or len(key_id) != 42 or not key_id.startswith("0x"):
            fail("CA {} key_id must be 0x followed by 40 uppercase hex digits".format(ca))
        for digit in key_id[2:].elems():
            if digit not in "0123456789ABCDEF":
                fail("CA {} key_id must be 0x followed by 40 uppercase hex digits".format(ca))

_validate_ca_configs(CA_CONFIGS)
