# Copyright lowRISC contributors (OpenTitan project).
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0

""" Configuration of all SKU data, this is contained within its own file and used by cfg.bzl. """

# Define OTPs along with the named root key set for the OTP which
# essentially just moves the hard-coded config from the OTP folder
# to this configuration.
# This also makes the possibility to define multiple OTPs which differ
# only in their keys.
OTP_CFGS = {
    "ot01": (
        "@provisioning_exts//open/otp/ot01:ot01_otp_consts",
        "@provisioning_exts//open/keys/root/nuvoton_ot00:rootkeyotps",
    ),
    "oe01": (
        "@provisioning_exts//open/otp/ot01:ot01_emulation_otp_consts",
        # For the Emulation Open SKU, fake keys for signing are sourced from
        # OpenTitan, so we also source the `ROT_CREATOR_AUTH_*` OTP config from there.
        "@lowrisc_opentitan//sw/device/silicon_creator/rom/keys/fake/otp:json_rot_keys",
    ),
}

# TODO: Migrate these SKUs to the `ROM_EXT` and certificate libraries for DICE ML-DSA.
STANDARD_SKUS = {
    # See documentation in standard_sku, a dictionary with the following keys:
    # - sku: SKU configuration
    # - staging_sku: overlay to apply on top of the SKU configuration to obtain the staging SKU configuration.
    #   This overlay applies on top of the default staging overlay computed in `standard_sku`.
    # - emulation_sku: overlay to apply to the staging SKU configuration to obtain the emulation SKU configuration.
    #   This overlay applies on top of the default emulation overlay computed in `standard_sku`.
    # - cfg: attributes of `sku_cfg`, as documented in
    #   https://github.com/lowRISC/opentitan/blob/earlgrey_1.0.0/rules/sku.bzl
    # - has_binaries: set to False if the sku does not yet have binaries in `extension.bzl`'s `_ARCHIVES`
    "ot01": {
        "sku": {
            "otp": "ot01",
            "ca_data": "@provisioning_exts//open/keys/ca:ca_data_nuvoton_ot00",
            "dice_format": "x509",
            "uds_template": "@provisioning_exts//open/cert:uds_ot01.hjson",
            "host_ext_libs": ["@provisioning_exts//open:ft_ext_lib"],
            "device_ext_libs": ["@provisioning_exts//open:personalize_fw_ext"],
            "ownership_libs": ["@provisioning_exts//open/rom_ext:owner_nuvoton-ot00"],
            "rom_ext": "@provisioning_exts//open/binaries/rom_ext:rom_ext_dice_x509_prod",
            "owner_fw": None,
            "ecdsa_key": {"@provisioning_exts//open/keys/root/nuvoton_ot00:rootkeysets_ECDSA": "ot00-earlgrey-a2-root-ecdsa-prod-0"},
            "spx_key": {"@provisioning_exts//open/keys/root/nuvoton_ot00:rootkeysets_SPX": "ot00-earlgrey-a2-root-slhdsa-prod-0"},
            "orchestrator_cfg": "@provisioning_exts//open/orchestrator:ot01",
        },
        "staging_sku": {
            # Use this to override the staging SKU configuration.
        },
        "emulation_sku": {
            "otp": "oe01",
        },
        "cfg": {
            "dice_ca": "@provisioning_exts//open/orchestrator:dice_ca_nuvoton_ot00",
            "product": "earlgrey_a2",
            "si_creator": "nuvoton",
            "package": "npcr13",
            "token_encrypt_key": "@lowrisc_opentitan//sw/device/silicon_creator/manuf/keys/sival:rma_unlock_enc_rsa3072.pub.der",
        },
        "has_binaries": False,
    },
    # This SKU is for testing purpose only, notably in CI. It uses a set of fake keys stored in a in SoftHSM database.
    "fake_do_not_use": {
        "sku": {
            # FIXME We need to create an emulation OTP configuration which is independent of ot01 and stable for testing.
            "otp": "oe01",
            "ca_data": "@lowrisc_opentitan//sw/device/silicon_creator/manuf/keys/fake:ca_data",
            "dice_format": "x509",
            "host_ext_libs": ["@lowrisc_opentitan//sw/host/provisioning/ft_ext_lib:default_ft_ext_lib"],
            "device_ext_libs": ["@lowrisc_opentitan//sw/device/silicon_creator/manuf/default:default_perso_fw_ext"],
            "ownership_libs": ["@lowrisc_opentitan//sw/device/silicon_creator/lib/ownership:test_owner"],
            "rom_ext": "@lowrisc_opentitan//sw/device/silicon_creator/rom_ext:rom_ext_dice_x509_slot_virtual",
            "owner_fw": "@lowrisc_opentitan//sw/device/silicon_owner/bare_metal:bare_metal_slot_b",
            "ecdsa_key": {"@provisioning_exts//open/keys/root/nuvoton_ot00:rootkeysets_ECDSA": "ot00-earlgrey-a2-root-ecdsa-prod-0"},
            "spx_key": {"@provisioning_exts//open/keys/root/nuvoton_ot00:rootkeysets_SPX": "ot00-earlgrey-a2-root-slhdsa-prod-0"},
            # FIXME We need to create an emulation OTP configuration which is independent of ot01 and stable for testing.
            "orchestrator_cfg": "@provisioning_exts//open/orchestrator:ot01_emulation",
        },
        "emulation_sku": {
            "otp": "oe01",
        },
        "cfg": {
            # FIXME use dedicated CA
            "dice_ca": "@provisioning_exts//open/orchestrator:dice_ca_nuvoton_ot00",
            "product": "fake",
            "si_creator": "fake",
            "package": "fake",
            # FIXME what to use here?
            "token_encrypt_key": "@lowrisc_opentitan//sw/device/silicon_creator/manuf/keys/sival:rma_unlock_enc_rsa3072.pub.der",
        },
        "has_binaries": False,
    },
}

EXT_EXEC_ENV_SILICON_ROM_EXT = {
    #    "@provisioning_exts//shared/exec_env:silicon_owner_gb_rom_ext": None,
}
