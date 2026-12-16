<!--
# Copyright lowRISC contributors (OpenTitan project).
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0
-->

# DICE CA key and certificate

This subdirectory contains the ECDSA public CA key and a self signed certificate.
It currently uses the private key stored in the [SoftHSM2 testing instance](../../fake_keygen/README.md) in this repository.

<!-- TODO: need to add the ML-DSA DICE CA support here also. -->
It also defines a self-signed certificate, which can be created using a local installation of OpenSSL 3.x or later.
See the [Key Management documentation](../../../../doc/key_management.md#3-regenerate-the-x509-dice-ca-self-certificates-ecdsa-p256--ml-dsa-87) for more information on how to re-generate this certificate when changing the keys, and to propagate the changes to the SKU's orchestrator configuration.
