<!--
# Copyright lowRISC contributors (OpenTitan project).
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0
-->

# Open Market SKU Keygen Templates

<!-- TODO: update these docs, and add more detail, these are mostly just copy-pasted for now. -->
This subdirectory contains `hsmtool` templates for generating the key material for the Open Market SKU.

There are 4 classes of keys to be generated:
- root keys
- owner keys
- application keys
- ca keys

In each of the subdirs `root`, `owner`, `application` and `ca`, there are hsmtool JSON templates to perform keygen and export.
The templates are simply the JSON form of the command-line arguments that you'd use to perform a given operation.

The following templates are included in each of the subdirs:

- `keygen.json5`: Generate ECDSA and SLH-DSA keys.
- `export.json5`: Export the private key material.
- `export_public.json5`: Export the public key material.

The exported ECDSA key material is in DER format and the exported SLH-DSA key material is in PEM format.
Both contain the standard PKCS#8 (/ SPKI) key objects.

