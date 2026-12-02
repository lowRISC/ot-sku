<!--
# Copyright lowRISC contributors (OpenTitan project).
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0
-->

# Open Market SKU Keygen Templates

This directory contains the `hsmtool` templates for generating and exporting key material for the Open Market SKU.
These same templates are used for both real key generation (on an HSM) and for testing & practice runs using fake keys via SoftHSM2 (see [`skus/open/fake_keygen`](../fake_keygen/README.md)).

Templates for each of the four classes of keys to be generated (`root`, `owner`, `application` and `ca`) are each stored in their own subdirectories.
The templates themselves are just JSON(5) scripts that group the command-line arguments used for the key generation & exporting operations.

<!-- TODO: this is written as if we already switched to use DICE ML-DSA -->
Each sub-directory contains the following 3 `hsmtool` execution templates:
* `keygen.json5`: Generates the key material.
  This includes ECDSA and SLH-DSA keys for signing (`root`, `owner`, and `application`), and ECDSA & ML-DSA-87 keys for the DICE CA.
* `export.json5`: Exports the private key material (*see the below warning*).
* `export_public.json5`: Exports the public key material.

> [!CAUTION]
> The `export.json5` template for exporting private key material is **only** intended for 3 purposes: testing flows (using fake keys), to allow HSM backup/restore solutions that do not depend on vendors, and to avoid lock-in, i.e. dependency on the long-term stability of a particular HSM vendor.
> All of these should be handled with due diligence, in an appropriately secure, controlled (and ideally auditable) process.
> Apart from these cases, **no private key material should ever leave the HSM**.

<!-- TODO: consider making both key types DER, as this is a historical artifact of the old SPHINCS+ support. -->
When you use these templates via `hsmtool exec <template>`, any exported files will be written relative to the current working directory, so you should run this from wherever you want the keys to be written.
The exported ECDSA key material is in DER format and the exported SLH-DSA key material is in PEM format.
Both contain the standard PKCS#8/SPKI key objects.

Note that `hsmtool` refuses to generate a key if an object with the same label already exists on the token, meaning that running these key generation templates a second time will fail when they hit an existing key.
The keys are also marked as non-destroyable, which will likely stop you from deleting the keys to work around this problem.
For SoftHSM2 testing flows, you should re-initialize the token as needed.

> [!IMPORTANT]
> Before using these templates for real key generation, you should check that the key attributes in the `keygen.json5` templates match your expectations.
> In particular, as described above, note that (at the time of writing) private keys are created as extractable (`CKA_EXTRACTABLE: true`) and non-sensitive (`CKA_SENSITIVE: false`) to allow export of private key material in plaintext form.
> Again, also note that keys are marked as non-destroyable.
> You should ensure that all of the configured attributes make sense for your SKU.

## Transferring Keys

When transferring keys between HSMs from the same vendor, each vendor will likely define their own replication feature, which is the preferred choice.
If you *do* find that you want to export a key for import into a different vendor's HSM, the best option is to export it as a **wrapped** key, instead of using the plaintext exports provided by `export.json5` described above.
Whether this is possible in practice depends on each HSM's support for wrapping SLH-DSA and/or ML-DSA private keys.
In the case that they do, the following process is recommended for moving keys between HSMs, implemented as a self-contained & auditable **key transfer ceremony**.

<!-- TODO: PKCS#11 supports ML-KEM, so we could consider adding support for this to `hsmtool` in the future to avoid needing this warning. -->
> [!WARNING]
> RSA-3072 is **not quantum resistant**, so copies of the wrapped files can be stored and used to decrypt the AES key on a quantum computer later.
> If you do need to do this, wrapped files should remain on controlled physical media and *must* be destroyed after import.

### Wrapped Key Transfer Procedure

<!-- TODO: consider supporting more hsmtool arguments to not require the manual template attributes here? -->
<!-- TODO: ML-DSA commands will only work when upstream OpenTitan `earlgrey_1.0.0` uses `hsmtool` from the separate `opentitan-signing-infra` repository. -->
1. On the **destination HSM**, generate an **RSA-3072 key pair** for wrapping (using `hsmtool rsa generate -n 3072 --wrapping` ...), and export its public key component (via `hsmtool rsa export ...`).
   Record a hash (`sha256sum`) to fingerprint this key and check its authenticity before importing into the other HSM.
2. On the **source HSM**, import that **RSA public key** (via `hsmtool rsa import --public --public-attrs '{"CKA_WRAP": true}' ...`), making sure to verify its hash (`sha256sum`) against step 1 carefully during the key transfer ceremony.
3. On the **source HSM**, generate an **AES-256 wrapping key** (via `hsmtool aes generate --template '{"CKA_WRAP": true, "CKA_UNWRAP": true, "CKA_EXTRACTABLE": true}' ...`).
4. On the **source HSM**, export the **AES key** that is **wrapped with the destination HSM's RSA public key** that was imported in step 2 (via `hsmtool aes export --wrap <rsa_xfer_label> --wrap-mechanism rsa-pkcs-oaep ...`).
5. On the **source HSM**, export **every desired private key** (ECDSA, SLH-DSA, ML-DSA) by **wrapping with the AES key** (via e.g. `hsmtool ecdsa export --private --wrap <aes_xfer_label> --wrap-mechanism aes-key-wrap-pad ...`).
6. On the **destination HSM**, unwrap and import the **wrapped AES key** (via `hsmtool aes import --unwrap <rsa_xfer_label> --unwrap-mechanism rsa-pkcs-oaep --template '{"CKA_UNWRAP": true}' ...`).
7. On the **destination HSM**, unwrap and import **all wrapped private keys** (ECDSA, SLH-DSA, ML-DSA) by **unwrapping with the AES key** (via e.g. `hsmtool ecdsa import --unwrap <aes_xfer_label> --unwrap-mechanism aes-key-wrap-pad ...`). Note that you should only provide `--extractable` here if you wish for the imported private keys to remain extractable at their new destination.
8. Check the transfer succeeded. On the destination HSM, sign an approved test message with each imported key and verify it against the known public key.
9. On **both HSMs**, clean up by destroying the transfer keys (via `hsmtool object destroy -l <aes_xfer_label> ...` and `hsmtool object destroy -l <rsa_xfer_label> ...`) and deleting any leftover wrapped key files on your workstations & physical media.

Where `<aes_xfer_label>` and `<rsa_xfer_label>` are the labels for your chosen AES and RSA wrapping keys respectively, and the `hsmtool` commands explicitly describe at each step the label of the key(s) that they intend to interact with.
The transferred keys must **keep the same labels** on the destination HSM, both as reasonable practice to avoid mixing up keys, and also because keys are currently defined by these labels by the Bazel rules in this repository.

Note that the above commands also omit the relevant environment setup, which will be specific to each HSM vendor.

#### Explanation

Essentially, to communicate the secret between HSMs without ever exposing its plaintext, we encrypt it during transfer by "wrapping" it.

PKCS#11 (and thus `hsmtool`, and most HSMs) are designed to support wrapping private keys via **symmetric** mechanisms like AES, so both HSMs need to establish a shared symmetric AES wrapping key.
To exchange the shared secret securely, a key transport approach can be used via wrapping with **asymmetric** keys, such as RSA keys.
That is: RSA is establishing a shared symmetric AES-256 wrapping key, which is what actually wraps the transferred keys.
If only one HSM can be accessed at a time, then this will require at least *3* individual ceremonies to complete.
