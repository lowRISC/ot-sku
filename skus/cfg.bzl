# Copyright lowRISC contributors (OpenTitan project).
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0

load("//:defs.bzl", "print_json_test")

NEW_EXT_EARLGREY_OTP_CFGS = {
    "ot01": "@provisioning_exts//open/otp/ot01:ot01_otp_consts",
    "oe01": "@provisioning_exts//open/otp/ot01:ot01_emulation_otp_consts",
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
            "ca_data": "@provisioning_exts//open/keys/ca:ca_data",
            "dice_format": "x509",
            "uds_template": "@provisioning_exts//open/cert:uds_ot01.hjson",
            "host_ext_libs": ["@provisioning_exts//open:ft_ext_lib"],
            "device_ext_libs": ["@provisioning_exts//open:personalize_fw_ext"],
            "ownership_libs": ["@provisioning_exts//open/rom_ext:owner"],
            "rom_ext": "@provisioning_exts//open/binaries/rom_ext:rom_ext_dice_x509_prod",
            "owner_fw": None,
            "ecdsa_key": {"@provisioning_exts//open/keys/root:keyset": "ot00-earlgrey-a2-root-ecdsa-prod-0"},
            "spx_key": {"@provisioning_exts//open/keys/root:spxset": "ot00-earlgrey-a2-root-slhdsa-prod-0"},
            "orchestrator_cfg": "@provisioning_exts//open/orchestrator:ot01",
        },
        "staging_sku": {
            # Use this to override the staging SKU configuration.
        },
        "emulation_sku": {
            "otp": "oe01",
        },
        "cfg": {
            "dice_ca": "@provisioning_exts//open/orchestrator:ot01_dice_ca",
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
            "ownership_libs": ["//sw/device/silicon_creator/lib/ownership:test_owner"],
            "rom_ext": "@lowrisc_opentitan//sw/device/silicon_creator/rom_ext:rom_ext_dice_x509_slot_virtual",
            "owner_fw": "@lowrisc_opentitan//sw/device/silicon_owner/bare_metal:bare_metal_slot_b",
            "ecdsa_key": {"@provisioning_exts//open/keys/root:keyset": "ot00-earlgrey-a2-root-ecdsa-prod-0"},
            "spx_key": {"@provisioning_exts//open/keys/root:spxset": "ot00-earlgrey-a2-root-slhdsa-prod-0"},
            # FIXME We need to create an emulation OTP configuration which is independent of ot01 and stable for testing.
            "orchestrator_cfg": "@provisioning_exts//open/orchestrator:ot01_emulation",
        },
        "emulation_sku": {
            "otp": "oe01",
        },
        "cfg": {
            # FIXME use dedicated CA
            "dice_ca": "@provisioning_exts//open/orchestrator:ot01_dice_ca",
            "product": "fake",
            "si_creator": "fake",
            "package": "fake",
            # FIXME what to use here?
            "token_encrypt_key": "@lowrisc_opentitan//sw/device/silicon_creator/manuf/keys/sival:rma_unlock_enc_rsa3072.pub.der",
        },
        "has_binaries": False,
    },
}

def standard_sku(name, cfg):
    """
    Return a dictionary of three(*) SKUs:
    - <name>:
      The SKU as described in `cfg["sku"]`, see
      https://github.com/lowRISC/opentitan/blob/earlgrey_1.0.0/sw/device/silicon_creator/manuf/extensions/repo/cfg.bzl
      It applies on top of the default SKU configuration which uses the scrambling and perso binaries defines in
      //open/binaries/perso, and it has `offline` set to True by default.

    - <name>_staging:
       The staging SKU configuration is derived from the SKU configuration on which a default overlay is applied and finally
       `cfg["staging_sku"]`. The default overlay uses a fake CA and the staging orchestrator configuration defined automatically
       in //open/orchestrator. By default, it sets `offline` to False.

    - <name>_emulation:
       The emulation SKU configuration is derived from the staging SKU configuration on which a default overlay is applied and finally
       `cfg["emulation_sku"]`. The default overlay uses a set of fake keys and a bare metal owner firmware, as well as the orchestrator
       configuration defined automatically in //open/orchestrator.

    (*) If `has_binaries` is set to False in `cfg`, then both the staging and emulation SKU will be removed, and only the emulation SKU will be
    returned. This setting should be used when creating a new SKU which does not yet have signed binaries declared in `_ARCHIVES`
    in `extension.bzl`.
    """

    # Unless overriden by the sku configuration, we use the scrambling and perso binaries set up automatically.
    has_binaries = cfg.get("has_binaries", True)

    config = {
        "offline": True,
        "signature_prefix": "@provisioning_exts//open/signatures/perso",
    }
    if has_binaries:
        config.update({
            "scrambling_bin": "@provisioning_exts//open/binaries/perso:ft_flash_scramble_{}".format(name),
            "perso_bin": "@provisioning_exts//open/binaries/perso:ft_personalize_{}".format(name),
        })
    config.update(cfg["sku"])

    staging_cfg = config | {
        # TODO: use a fake CA within `ot-sku` so that CI can catch a mismatch between the
        # UDS template and CA subject once these are changed from the upstream values.
        "ca_data": "@lowrisc_opentitan//sw/device/silicon_creator/manuf/keys/fake:ca_data",
        "orchestrator_cfg": "@provisioning_exts//open/orchestrator:{}_staging".format(name),
        "offline": False,
    } | cfg.get("staging_sku", {})

    emulation_cfg = staging_cfg | {
        "ownership_libs": ["@lowrisc_opentitan//sw/device/silicon_creator/lib/ownership:test_owner"],
        "rom_ext": "@lowrisc_opentitan//sw/device/silicon_creator/rom_ext:rom_ext_dice_x509_slot_virtual",
        "owner_fw": "@lowrisc_opentitan//sw/device/silicon_owner/bare_metal:bare_metal_slot_b",
        "ecdsa_key": {"@lowrisc_opentitan//sw/device/silicon_creator/lib/ownership/keys/fake:ecdsa_keyset": "app_prod_0"},
        "spx_key": {"@lowrisc_opentitan//sw/device/silicon_creator/lib/ownership/keys/fake:slh_dsa_keyset": "app_prod_0"},
        "signature_prefix": None,
        "orchestrator_cfg": "@provisioning_exts//open/orchestrator:{}_emulation".format(name),
        "offline": False,
        "scrambling_bin": None,
        "perso_bin": None,
    } | cfg.get("emulation_sku", {})

    return {
        name: config,
        "{}_staging".format(name): staging_cfg,
        "{}_emulation".format(name): emulation_cfg,
    }

NEW_MULTISKU_EXT_EARLGREY_SKUS = {
    sku_name: config
    for (sku, std_cfg) in STANDARD_SKUS.items()
    for (sku_name, config) in standard_sku(sku, std_cfg).items()
}

EXT_EARLGREY_OTP_CFGS = {
    "ot01": "@provisioning_exts//open/otp/ot01:otp_consts",
    "oe01": "@provisioning_exts//open/otp/ot01_emulation:otp_consts",
}

# TODO: Migrate these SKUs to the `ROM_EXT` and certificate libraries for DICE ML-DSA.
EXT_EARLGREY_SKUS = {
    ############################################################################
    # Emulation SKUs
    ############################################################################
    "ot01_emulation": {
        "otp": "oe01",
        "ca_data": "@lowrisc_opentitan//sw/device/silicon_creator/manuf/keys/fake:ca_data",
        "dice_format": "x509",
        "host_ext_libs": ["@provisioning_exts//open:ft_ext_lib"],
        "device_ext_libs": ["@provisioning_exts//open:personalize_fw_ext"],
        "ownership_libs": ["@lowrisc_opentitan//sw/device/silicon_creator/lib/ownership:test_owner"],
        "rom_ext": "@lowrisc_opentitan//sw/device/silicon_creator/rom_ext:rom_ext_dice_x509_slot_virtual",
        "owner_fw": "@lowrisc_opentitan//sw/device/silicon_owner/bare_metal:bare_metal_slot_b",
        "ecdsa_key": {"@lowrisc_opentitan//sw/device/silicon_creator/lib/ownership/keys/fake:ecdsa_keyset": "app_prod_0"},
        "spx_key": {"@lowrisc_opentitan//sw/device/silicon_creator/lib/ownership/keys/fake:slh_dsa_keyset": "app_prod_0"},
        "signature_prefix": None,
        "orchestrator_cfg": "@provisioning_exts//open/orchestrator:ot01_emulation",
    },

    ############################################################################
    # Open Market SKUs
    ############################################################################
    # Same as ot01 SKU below, except uses fake CA for testing in CI.
    "ot01_staging": {
        "otp": "ot01",
        # TODO: use a fake CA within `ot-sku` so that CI can catch a mismatch between the
        # UDS template and CA subject once these are changed from the upstream values.
        "ca_data": "@lowrisc_opentitan//sw/device/silicon_creator/manuf/keys/fake:ca_data",
        "dice_format": "x509",
        "uds_template": "@provisioning_exts//open/cert:uds_ot01.hjson",
        "host_ext_libs": ["@provisioning_exts//open:ft_ext_lib"],
        "device_ext_libs": ["@provisioning_exts//open:personalize_fw_ext"],
        "ownership_libs": ["@provisioning_exts//open/rom_ext:owner"],
        "rom_ext": "@provisioning_exts//open/binaries/rom_ext:rom_ext_dice_x509_prod",
        "owner_fw": None,
        "ecdsa_key": {"@provisioning_exts//open/keys/root:keyset": "ot00-earlgrey-a2-root-ecdsa-prod-0"},
        "spx_key": {"@provisioning_exts//open/keys/root:spxset": "ot00-earlgrey-a2-root-slhdsa-prod-0"},
        "signature_prefix": "@provisioning_exts//open/signatures/perso",
        # TODO: When signed `ot01` release binaries are available, enable `scrambling_bin` and `perso_bin`.
        # "scrambling_bin": "@provisioning_exts//open/binaries/perso:ft_flash_scramble_ot01",
        # "perso_bin": "@provisioning_exts//open/binaries/perso:ft_personalize_ot01",
        "orchestrator_cfg": "@provisioning_exts//open/orchestrator:ot01_staging",
        # TODO: When signed `ot01` binaries are available, set `offline` to `False`.
        "offline": True,
    },
    "ot01": {
        "otp": "ot01",
        "ca_data": "@provisioning_exts//open/keys/ca:ca_data",
        "dice_format": "x509",
        "uds_template": "@provisioning_exts//open/cert:uds_ot01.hjson",
        "host_ext_libs": ["@provisioning_exts//open:ft_ext_lib"],
        "device_ext_libs": ["@provisioning_exts//open:personalize_fw_ext"],
        "ownership_libs": ["@provisioning_exts//open/rom_ext:owner"],
        "rom_ext": "@provisioning_exts//open/binaries/rom_ext:rom_ext_dice_x509_prod",
        "owner_fw": None,
        "ecdsa_key": {"@provisioning_exts//open/keys/root:keyset": "ot00-earlgrey-a2-root-ecdsa-prod-0"},
        "spx_key": {"@provisioning_exts//open/keys/root:spxset": "ot00-earlgrey-a2-root-slhdsa-prod-0"},
        "signature_prefix": "@provisioning_exts//open/signatures/perso",
        # TODO: When signed `ot01` release binaries are available, enable `scrambling_bin` and `perso_bin`.
        # "scrambling_bin": "@provisioning_exts//open/binaries/perso:ft_flash_scramble_ot01",
        # "perso_bin": "@provisioning_exts//open/binaries/perso:ft_personalize_ot01",
        "orchestrator_cfg": "@provisioning_exts//open/orchestrator:ot01",
        "offline": True,
    },
}

EXT_EXEC_ENV_SILICON_ROM_EXT = {
    #    "@provisioning_exts//shared/exec_env:silicon_owner_gb_rom_ext": None,
}

def print_skus(name):
    print_json_test(
        name = name,
        json = json.encode(EXT_EARLGREY_SKUS),
    )
