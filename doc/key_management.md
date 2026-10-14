<!--
# Copyright lowRISC contributors (OpenTitan project).
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0
-->

# Key management and Signing

<!-- TODO: this doc refers to the `ot00` key names in many places. Make sure they are updated appropriately on `ot01` key generation. -->

## Table of Contents

- [Manufacturing](#manufacturing)
- [Artifacts](#artifacts)
- [Keys](#keys)
  - [Key Roles](#key-roles)
- [Key Generation](#key-generation)
  - [Key Rotation](#key-rotation)
- [Propagating new keys into the SKU](#propagating-new-keys-into-the-sku)
  - [1. **Copy the public keys into the Open SKU sub-directories**](#1-copy-the-public-keys-into-the-open-sku-sub-directories)
  - [2. **Update the root key OTP values in the `ROT_CREATOR_AUTH_CODESIGN` partition**](#2-update-the-root-key-otp-values-in-the-rot_creator_auth_codesign-partition)
  - [3. **Regenerate the X.509 DICE CA self-certificates (ECDSA-P256 \& ML-DSA-87)**](#3-regenerate-the-x509-dice-ca-self-certificates-ecdsa-p256--ml-dsa-87)
  - [4. **Update the CA key IDs in the orchestrator config**](#4-update-the-ca-key-ids-in-the-orchestrator-config)
  - [5. **Verify key names**](#5-verify-key-names)
  - [6. **Perform a release**.](#6-perform-a-release)
  - [7. **Verification**.](#7-verification)
- [Recovery Plan](#recovery-plan)


## Manufacturing

This brief prelude provides a quick overview of the different stages involved in OpenTitan's provisioning flow, which gives the context for understanding which artifacts are being signed, and why:

1. **CP (Chip Probe)** is the first stage of provisioning.
   It uses an unsigned image executed from SRAM and is run on the wafer in the factory, populating a wafer authentication secret in flash & [test unlock/exit tokens](https://opentitan.org/earlgrey_1.0.0/book/doc/security/specs/device_life_cycle/index.html#manufacturing-states) in OTP.
   The unique CP device ID is then read back from the chip to the provisioning host.
2. **FT (Final Test)** is the next stage of provisioning, which occurs on the packaged chips, typically in OSAT (outsourced semiconductor assembly and test).
   It is divided into two stages as follows:
    1. **Individualization** is the first stage of FT, which again runs unsigned via SRAM.
       This step is responsible for configuring the FT device ID, creator & owner software configuration, public keys used for authentication of signed code, and the default boot data in OTP.
       Essentially, it performs the per-SKU OTP configuration that is necessary to allow the chip to run a signed binary.
    2. **Personalization** is the last stage of FT, and instead executes **signed** binaries loaded into flash, which are verified by ROM and executed in-place.
       This stage performs the provisioning of the OTP `SECRET1 and SECRET2` partitions, and stores seeds used by the Key Manager (for DICE attestation & sealing flows) into flash info pages -- setting up the device's identity.
       It also generates the certificate bodies (the `UDS` certificate(s), and optionally extension certs. e.g. for TPM EK) which it then sends to the host, who endorses them with the CA key.
       If appropriately configured to do so, the device then writes the signed certificates back into reserved info pages in flash.
       The final responsibility of this stage is to install the first owner config & keyring to setup the initial owner.
       One important implementation detail to note here is that this whole stage is *itself* split into two steps for efficiency:
        * The **Flash Scrambling** binary provisions only `SECRET1` and the flash data scrambling config, as a small cut-down loader without extra prints.
        * The **Personalization** binary performs the rest of the flow, as described above.

<p align="center"><img src="images/provisioning.svg"></p>

## Artifacts

There are two types of artifacts that we are interested in signing:

1. **Personalization binaries** (also called "perso" for short).
   These are the flash scrambling and personalization binaries described above, which are used in manufacturing flows.
   They might also include extension hooks defined for the SKU, if any exist.
2. **ROM_EXT**.
   This is the ROM "extension" that the ROM will boot into after the chip has been provisioned, which will then (try to) boot into `BL0`, the first stage boot.

## Keys

Four classes of key material are defined for the Open Market SKU:

<!-- TODO: add a brief note about the RSA-3072 RMA wrapping key and how/where it is defined (and why). -->
1. **Root keys**, i.e. the Silicon Creator code-signing keys.
   Their public components populate the OTP's `ROT_CREATOR_AUTH_CODESIGN` partition and the private counterparts are used to sign the ROM_EXT and personalization binaries.
2. **Owner keys**.
   These are keys belonging to the owner -- they form part of the "owner block" and are used for verification by the ROM_EXT.
   Specifically, they sign the owner configuration block itself, and are used for ownership transfer, to authorize the "unlocking" of ownership (so the chip can be handed over), and to authorize activating a new owner configuration to complete the transfer.
3. **Application keys**.
   These keys live within the owner block's application keyring (that is, they can be rotated by an ownership transfer to *yourself*), and they are used for signing the owner's firmware (i.e. `BL0` and anything that comes after it).
   They are used by the ROM_EXT for image verification before booting into BL0 as part of the Secure Boot process.
4. **DICE CA keys**.
   These are keys used to sign each chip's UDS certificate (and optionally TPM certs, via the external CA) off-device during personalization.
   These certificates are verified by anybody interested in checking the full [DICE](https://www.trustedcomputinggroup.org/technologies/dice) attestation chain of the device.

Root, owner and application keys are defined for hybrid ECDSA P-256 and SLH-DSA-SHA2-128s signing.
For the root keys specifically, there are 4 separate slots in the OTP `ROT_CREATOR_AUTH_CODESIGN` partition for four different keys to be stored.

<!-- TODO: these are documented as if the switch to DICE ML-DSA has already been completed.-->
DICE CA keys use both ECDSA P-256 and ML-DSA-87 keys (defining hybrid attestation chains).
The SKU configuration will contain some data about the CA for signing, which notably will also include an RSA-3072 wrapping key used on the host to encrypt the device's RMA unlock token.

### Key Roles

The definitions of the `PROD`, `DEV` and `TEST` key roles depend upon the type of key material, but in all cases they are intended to split the cryptographic domain of the key material and separate keys used for different purposes.

For **root keys**, these directly correspond to the equivalent lifecycle states: `TEST` keys can only be used in the `TEST_UNLOCKED` and `RMA` lifecycle states, `DEV` can be used in all non-prod states, and `PROD` can be used across all states (including both `PROD` and `PROD_END`).
To change the type of a given root key, the `ROT_CREATOR_AUTH_CODESIGN_*_KEY_TYPE*` values in OTP should be updated.
For configuration of real SKUs, it is typical to assign 3 `PROD` keys and a single `DEV` key.

For **application keys** no such lifecycle restriction applies.
Instead, they are mixed into OpenTitan's Key Manager's sealing key ladder to "diversify" corresponding key derivations.
Essentially, it makes sure that `DEV` or `TEST` firmware could never (accidentally or maliciously) derive the same secrets used by a `PROD` application.
This means that for example leaking a `TEST` key is not problematic for secrets sealed under a `PROD` application.
The types of each key are configured in the signed owner configuration block, installed during provisioning and upon owner transfer.

## Key Generation

<!-- TODO: make sure to add this as documented. -->
For real releases, keys should be generated and maintained in a Hardware Security Module (HSM) in a secure, offline environment.
This should be performed as part of a controlled, secure and independently auditable **key generation ceremony**, as documented in the "Key Generation" section in [`signing_ceremonies.md`](./signing_ceremonies.md).

Key generation and export command templates can be found in [`skus/open/keygen_templates/*/*.json5`](../skus/open/keygen_templates/), which can then be used with `hsmtool` to generate keys.
The [supporting documentation](../skus/open/keygen_templates/README.md) explains some important notes about the configuration of the generated keys -- for example, note that many private keys are made extractable (in plaintext) to allow importing into another HSM, which may not be desirable behaviour.
It also describes the procedure for wrapped key transfer between HSMs, which is the recommended flow for cross-vendor private key material backups where supported by the HSMs.

To aid in testing the Open Market SKU release flow that is used by this repository, you can use a local SoftHSM2 instance populated with fake keys.
See the documentation in [`skus/open/fake_keygen`](../skus/open/fake_keygen/README.md) for more information.
The remainder of this documentation assumes that you have configured your environment as appropriate for your HSM; the below instructions all set up the test SoftHSM2 environment *as an example only*.

### Key Rotation

Key rotation has different effects for different keys:
* Root keys are hard-coded in the 4 key slots in OTP, and thus cannot be rotated and replaced with new values for a chip's lifetime.
  New key material will only apply to new chips, and will require a new OTP configuration (as part of a new SKU).
  Chips that are already provisioned can only switch to another of their 4 provisioned keys.
* For owner and application keys, the owner can simply install a new owner config signed by the current key (i.e. a transfer to themselves) to rotate these keys.
* For the DICE CA key, any existing UDS certificates will stay signed by the old CA key, so a rotated key will only impact devices personalized afterwards, and verifiers must keep trusting the old CA certificate for the device's remaining lifetime.

<!-- TODO: consider how we can properly support the key rotation case, e.g. indexing to create a new label for each key. -->
As such, rotating root keys (i.e. Silicon Creator code signing keys) requires spinning up a new SKU configuration entirely.
Other keys *can* be rotated, but this is not supported by this repository's current key generation tooling.

> [!NOTE]
> One option that can be used for now is to manually modify the key generation files to make the labels unique (and make new Bazel targets to consume them as needed).
> Any key rotation should otherwise follow the same steps as a regular key generation ceremony, including committing public key material and the ceremony logs.

## Propagating new keys into the SKU

After *any* key generation (fake *or* real), the following manual steps are required to update the Open Market SKU.
Note that after following these steps, the OTP image will be changed and therefore any binaries signed with old keys will stop booting.

### 1. **Copy the public keys into the Open SKU sub-directories**

```sh
# Commands for fake keygen. Real keygen tarballs come from the key generation ceremony output.
tar -xzf skus/open/fake_keygen/root/root-public.tar.gz               -C skus/open/keys/root
tar -xzf skus/open/fake_keygen/owner/owner-public.tar.gz             -C skus/open/keys/owner
tar -xzf skus/open/fake_keygen/application/application-public.tar.gz -C skus/open/keys/owner
tar -xzf skus/open/fake_keygen/ca/ca-public.tar.gz                   -C skus/open/keys/ca
```

The keysets defined in the `BUILD` files reference these keys directly by name, and so no change is needed unless the names of these keys were changed.

### 2. **Update the root key OTP values in the `ROT_CREATOR_AUTH_CODESIGN` partition**

This is a manual step, since `skus/open/keys/root:root_keys` embeds the root public key material into the OTP, for ROM_EXT / perso validation.
Due to the intricacies in the tooling for generating OTP images, and the format the key material is represented in, it is recommended to use `opentitantool` to recompute these key values:

```sh
# This only covers ECDSA and SLH-DSA keys, since these are the only defined root key types for Earl Grey.
for k in skus/open/keys/root/*-ecdsa-*.pub.der; do echo "$k"; opentitantool ecdsa key show "$k"; done
for k in skus/open/keys/root/*-slhdsa-*.pub.der; do echo "$k"; opentitantool spx key show "$k"; done
```
Take the values in the `otp_encoded` fields and modify the `ROT_CREATOR_AUTH_CODESIGN_*_KEY*` items of `skus/open/keys/root:root_keys` accordingly.
Make sure that the correct public key material is placed into the correct key slot.

<!-- TODO: the below documentation section is written as if we have already switched to using DICE ML-DSA. It should be checked carefully. -->
### 3. **Regenerate the X.509 DICE CA self-certificates (ECDSA-P256 & ML-DSA-87)**

This step is only required if you have generated or rotated a **CA key**.

The Open Market SKU uses two DICE CAs: an ECDSA P-256 CA endorsing the classical UDS certificate, and an ML-DSA-87 CA that endorses the post-quantum UDS certificates.
Both certificates are created from the same **configuration** defined in [`skus/open/keys/ca/dice_ca.conf`](../skus/open/keys/ca/dice_ca.conf), which means that the two CAs must have the **same subject**.

> [!WARNING]
> Note that the below configuration defines certificates which are valid for centuries.
> The OpenSSL request's `-days` argument should be adapted accordingly if this is not desired.

These steps require you to have `openssl` available locally.
Additionally:
* ECDSA certificate signing requires OpenSSL 3.x with the [`pkcs11-provider`](https://github.com/latchset/pkcs11-provider) OpenSSL provider, which should be packaged by most distributions.
* ML-DSA certificate signing requires OpenSSL 3.5 or later and `pkcs11-provider` v1.2.0 or later, in addition to a PKCS#11 module (& HSM) with PKCS#11 ML-DSA support.

<!-- TODO: OpenTitan's pinned SoftHSM does not support multi-part `CKM_ECDSA_SHA256`, which `pkcs11-provider` assumes, so this fails in local testing. We should rebase (and ideally upstream) our SoftHSM patch to pull in the fix. -->
```sh
# Configure the environment for your PKCS#11 module, this just uses SoftHSM2 as an example only.
source skus/open/fake_keygen/softhsm_sourceme.sh
export PKCS11_PROVIDER_MODULE=${HSMTOOL_MODULE}

# Generate the ECDSA P-256 DICE CA self-certificate
openssl req -new -x509 \
  -provider pkcs11 -provider default \
  -config skus/open/keys/ca/dice_ca.conf \
  -key "pkcs11:token=temp;object=nuvoton-ot00-ca-ecdsa-0;type=private?pin-value=123456" \
  -sha256 -days 99999 \
  -out skus/open/keys/ca/dice_ca.pem

# Generate the ML-DSA-87 DICE CA self-certificate
openssl req -new -x509 \
  -provider pkcs11 -provider default \
  -config skus/open/keys/ca/dice_ca.conf \
  -key "pkcs11:token=temp;object=nuvoton-ot00-ca-mldsa-0;type=private?pin-value=123456" \
  -days 99999 \
  -out skus/open/keys/ca/dice_mldsa_ca.pem
```

At this step, it's worth doing some sanity checks to verify the generated certificate is valid:

```sh
# Verify the certs against themselves as the trusted CA, to check they are valid self-signed root certs
openssl verify -CAfile skus/open/keys/ca/dice_ca.pem skus/open/keys/ca/dice_ca.pem
openssl verify -CAfile skus/open/keys/ca/dice_mldsa_ca.pem skus/open/keys/ca/dice_mldsa_ca.pem

# Extract the public key from the X.509 certs, and check they match the actual public keys
openssl x509 -in skus/open/keys/ca/dice_ca.pem -pubkey -noout \
  | openssl pkey -pubin -outform DER \
  | cmp - skus/open/keys/ca/nuvoton-ot00-ca-ecdsa-0.pub.der && echo "ECDSA: key matches"

openssl x509 -in skus/open/keys/ca/dice_mldsa_ca.pem -pubkey -noout \
  | openssl pkey -pubin -outform DER \
  | cmp - skus/open/keys/ca/nuvoton-ot00-ca-mldsa-0.pub.der && echo "ML-DSA: key matches"

# Double check that both certificates have the same subject
ECDSA_SUBJECT=$(openssl x509 -in skus/open/keys/ca/dice_ca.pem -noout -subject)
MLDSA_SUBJECT=$(openssl x509 -in skus/open/keys/ca/dice_mldsa_ca.pem -noout -subject)
[ "$ECDSA_SUBJECT" = "$MLDSA_SUBJECT" ] && echo "Subject matches" || echo "Subject mismatch"
```

### 4. **Update the CA key IDs in the orchestrator config**

This step is only required if you have rotated/generated a **CA key**.
As in [Step 3](#3-regenerate-the-x509-dice-ca-self-certificates-ecdsa-p256--ml-dsa-87), OpenSSL 3.x, or 3.5+ for ML-DSA, is required for this step.

The orchestrator needs to know each CA's key ID to associate it as the authority of the UDS certificate that it endorses:

```sh
# Generate the CA `subjectKeyIdentifier` for configuring the provisioning orchestrator.
# OpenSSL outputs colon-separated bytes in hex, so we do some post-processing as needed.
openssl x509 -in skus/open/keys/ca/dice_ca.pem -noout -ext subjectKeyIdentifier \
  | tail -1 | tr -d ' :' | sed 's/^/0x/'
openssl x509 -in skus/open/keys/ca/dice_mldsa_ca.pem -noout -ext subjectKeyIdentifier \
  | tail -1 | tr -d ' :' | sed 's/^/0x/'
```

Then, copy the output values into the matching `sku_cert(...)` struct in [`skus/open/orchestrator/BUILD`](../skus/open/orchestrator/BUILD), replacing the `key_id` with the output value.
For example:

```python
sku_cert(
    name = "ot01_dice_ca",
    certificate = "//open/keys/ca:dice_ca.pem",
    key = "nuvoton-ot00-ca-ecdsa-0",
    key_id = "0x7CDDE6D1C7C7B3A87233A3EF92FD2159A09308DC",  # <-- Just an example, replace this value.
    key_type = "Token",
)
```

<!-- TODO: continue migrating upstream OpenTitan `earlgrey_1.0.0` to support `opentitan-signing-infra` to resolve this. -->
> [!WARNING]
> Currently, in OpenTitan `earlgrey_1.0.0`, the ML-DSA CA key is stored in the HSM as a data object (`CKO_DATA`) containing the PKCS#8 seed and exported from the HSM when used.
> The key therefore must be non-extractable.
> When `hsmtool` support is added, this can instead use the standard PKCS#11 v3.2 `CKK_ML_DSA` ML-DSA key objects, and remain within the HSM.

### 5. **Verify key names**

This step is only required if you have changed the names of any keys (or added/removed them).

The owner block configuration in [`skus/open/rom_ext/owner.json5`](../skus/open/rom_ext/owner.json5) references the owner & application keys by path.
If you have changed the key names, you will also want to update this file accordingly.
In the owner block, you can also choose which owner / application keys are used for signing (e.g. to use ECDSA-only or a Hybrid ECDSA/SLH-DSA scheme).

### 6. **Perform a release**.

At this stage, you can follow the GitHub release flow as documented in [`create_release.md`](./create_release.md), which requires performing a **signing ceremony** (as documented in [`signing_ceremonies.md`](./signing_ceremonies.md)) to make a release.
The final post-sign release flow will create a post-sign branch which updates the archives pinned in [`extension.bzl`](../extension.bzl) to point to the new release binaries.
A PR can then be made from that branch to use the release binaries, which should now match the generated/rotated keys.

### 7. **Verification**.

Check that the signed release binaries work as intended, for example by testing the following commands:

```sh
# From your OpenTitan checkout (replace the below path to `ot-sku`):
export BAZEL_OVERRIDE_ARGS=--override_module=ot_provisioning_exts=/path/to/ot-sku

# Build the OTP constants & owner configuration:
bazelisk build ${BAZEL_OVERRIDE_ARGS} @provisioning_exts//open/otp/ot01:otp_consts
bazelisk build ${BAZEL_OVERRIDE_ARGS} @provisioning_exts//open/rom_ext:owner_config_bin

# Test the signatures on the signed binaries:
bazelisk test ${BAZEL_OVERRIDE_ARGS} --test_output=streamed \
  @provisioning_exts//open/binaries/perso:signature_test \
  @provisioning_exts//open/binaries/rom_ext:signature_test

# Test the multi-stage end-to-end orchestrator test on FPGA. This will run the full
# provisioning flow, in multiple stages (CP only, then FT only), and boot into
# the ROM_EXT.
# With a CW310 available:
bazelisk test ${BAZEL_OVERRIDE_ARGS} --test_output=streamed \
  //sw/host/provisioning/orchestrator/tests:e2e_multistage_ot01_staging_hyper310_test

# Or with a CW340 available:
bazelisk test ${BAZEL_OVERRIDE_ARGS} --test_output=streamed \
  //sw/host/provisioning/orchestrator/tests:e2e_multistage_ot01_staging_cw340_test
```

## Recovery Plan

To prepare contingencies for the case of disaster, you should make sure to appropriately plan how you will identify and recover from such cases.
Much of this will be specific to your environment, HSMs and processes, but a few key themes should always apply:
 * Identify how **backups** of key material are handled, either within different HSMs by the same vendor or across heterogeneous HSMs.
 * Identify how you will **restore** key material from your backups in the case of a failure (e.g. hardware failure or firmware corruption).
 * Consider what will happen if **multiple** HSMs become inaccessible to you at the same time, and how you can sustain such risks long-term.
 * Identify any potential for a **single point of failure** and make appropriate plans to rectify them.
   For example, storing private key material in a single HSM presents an availability risk if the HSM ever fails, or the vendor stops providing support (e.g. they go bankrupt).
   Likewise, storing keys across multiple HSMs at a single location can still present vulnerability to physical compromise or accidents, which geographical redundancy would mitigate.
 * For your specific HSM(s), make sure you understand and have documented the mechanisms for its safeguarding (e.g. tamper-proof bags, vaults, offline workstations, quorum-based authorization or multi-control, etc.).
   No single person should ever (by malice, malpractice or accident) be able to compromise the confidentiality or integrity of key material.
 * Consider the expected **lifetime** of the chip and how you plan to handle disruptions to that timeline (HSM failure or destruction, HSM vendor stops providing support, worst-case key compromise, etc.)
 * Pay some consideration to your **operational continuity**, i.e. identify any services rendered (e.g. a registry of ML-DSA certificates) and create appropriate plans for potential outages or availability issues.
 * More generally, consider the long-term threat landscape and your **flexibility** to fortify or migrate your infrastructure as the situation requires.

In particular, if you do have a need for backing up private key material to different HSMs (to reduce vendor lock-in and plan for a longer lifetime), consider following the recommended key transfer flow documented in the [Keygen Templates](../skus/open/keygen_templates/README.md#transferring-keys) documentation to use wrapped keys for backups -- thus ensuring that plain-text private key material never leaves the HSM.
