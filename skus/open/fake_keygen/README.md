<!--
# Copyright lowRISC contributors (OpenTitan project).
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0
-->

# Open Market SKU Fake Keygen

This directory contains fake key material for use with the Open Market SKU.
A SoftHSM2 token is checked-in which holds the fake keys, and there are also some scripts for practicing the keygen process.

The keys are generated using the templates in [`skus/open/keygen_templates`](skus/open/keygen_templates/), which are also used for real key generation.
See the [keygen template documentation](skus/open/keygen_templates/README.md) for more information.

## Practicing with SoftHSM2

You can perform a practice run of keygen and export using SoftHSM2.

1. Update `softhsm_sourceme.sh` and adjust the path of `SOFTHSM2_CONF`.
   If you're using a patched SoftHSM (e.g. from OpenTitan), you may also need to ensure the `HSMTOOL_MODULE` points to the right patched `libsofthsm2.so`.
   Then source this file to set up your environment.
2. Ensure that the generated `softhsm2.conf` contains a `directories.tokendir` path to
   the correct token path (`skus/open/fake_keygen/data` in this repository).
3. Remove any previous token storage, if present (e.g. `rm -rf <uuid-like-name>`)
4. Initialize the token: `./init_softhsm.sh`.
5. Generate and export everything: `./keygen_and_export.sh`.

Once the script completes, you can examine the files left in each of the `root`,
`owner`, `application` and `ca` subdirs.

- There will be a collection of `.priv.der` and `.pub.der` files holding private and
  public keys (respectively).
- There will be a pair of TAR archives with the private and public key material.

See [`doc/key_management.md`](../../../doc/key_management.md) for more information about how you then propagate the key changes into the SKU.

### Rotating & re-generating keys

Since the default key generation templates define `CKA_DESTROYABLE: false`, you cannot simply destroy a key and re-use its label.
To rotate testing keys in SoftHSM2, it is recommended to:

1. Remove the old token: `rm -rf skus/open/fake_keygen/data/*`.
2. Initialize a fresh token, as above: `./init_softhsm.sh`.
3. Generate and export everything, as above: `./keygen_and_export.sh`

## TODOs

1. Learn how to execute the templates on a real HSM rather than SoftHSM (for
   example, the Entrust HSMs often require you to set some magic environment
   variables if you want to generate keys that can be exported, such as
   `CKNFAST_OVERRIDE_SECURITY_ASSURANCES=tokenkeys`).
