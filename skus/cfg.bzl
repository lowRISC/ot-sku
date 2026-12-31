# Copyright lowRISC contributors (OpenTitan project).
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0

""" Defines the actual set of configs from the user-maintained sku_cfgs.bzl.
    Note that we need to re-export some symbols because the codebase expects to find
    them in this file.
"""

load("//:defs.bzl", "check_skus_rule", "print_json_test", "print_line")
load(
    "//:sku_cfgs.bzl",
    "OTP_CFGS",
    _EXT_EXEC_ENV_SILICON_ROM_EXT = "EXT_EXEC_ENV_SILICON_ROM_EXT",
    _STANDARD_SKUS = "STANDARD_SKUS",
)

# Re-export these because upstream OpenTitan and various BUILD files load these from cfg.bzl.
EXT_EXEC_ENV_SILICON_ROM_EXT = _EXT_EXEC_ENV_SILICON_ROM_EXT
STANDARD_SKUS = _STANDARD_SKUS

EXT_EARLGREY_OTP_CFGS = {
    name: config[0]
    for name, config in OTP_CFGS.items()
}

OTP_KEYS_CFGS = {
    name: config[1]
    for name, config in OTP_CFGS.items()
}

def standard_sku(name, cfg):
    """Creates three dictionaries of SKU Information.

    Args:
        name: Name of the SKU
        cfg: config from STANDARD_SKUs for the SKU

    Returns:
        A dictionary of three(*) SKUs:

        - <name>:
          The SKU as described in `cfg["sku"]`, see ./doc/skus.md in this repository and
          https://github.com/lowRISC/opentitan/blob/earlgrey_1.0.0/sw/device/silicon_creator/manuf/extensions/repo/cfg.bzl
          It applies on top of the default SKU configuration which uses the scrambling and perso binaries defines in
          //open/binaries/perso, and it has `offline` set to True by default.

        - <name>_staging:
           The staging SKU configuration is derived from the SKU configuration on which a default overlay is applied and finally
           `cfg["staging_sku"]`. The default overlay uses a fake CA and the staging orchestrator configuration defined automatically
           in //open/orchestrator. By default, it sets `offline` to False.  Currently the uds_template uses the same one as the main SKU.

        - <name>_emulation:
           The emulation SKU configuration is derived from the staging SKU configuration on which a default overlay is applied and finally
           `cfg["emulation_sku"]`. The default overlay uses a set of fake keys and a bare metal owner firmware, as well as the orchestrator
           configuration defined automatically in //open/orchestrator.  By default, it sets 'offline' to False and does not define a uds_template.
           This forces use of the default upstream opentitan uds_template.

        (*) NOTE: If `has_binaries` is set to False in `cfg`, then both the staging and emulation SKU will be removed, and only the emulation SKU will be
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
    }

    # Emulation cfgs by default should not define a UDS cert template so it will fall back
    # to upstream opentitan default. Note the key must be missing from the dict not set to `None`.
    # Remove any uds_template key but still allow it to be explicitly set for an emulation SKU
    # defined in STANDARD_SKUS.
    emulation_cfg.pop("uds_template", None)
    emulation_cfg |= cfg.get("emulation_sku", {})

    return {
        name: config,
        "{}_staging".format(name): staging_cfg,
        "{}_emulation".format(name): emulation_cfg,
    }

EXT_EARLGREY_SKUS = {
    sku_name: config
    for (sku, std_cfg) in STANDARD_SKUS.items()
    for (sku_name, config) in standard_sku(sku, std_cfg).items()
}

def _validate_skus_otp(skus, otps):
    """ Check that every SKU has an OTP and it is in otps. """
    for (sku, sku_cfg) in skus.items():
        sku_otp = sku_cfg.get("otp")
        if not sku_cfg:
            fail("{} does not define an OTP".format(sku))
        if sku_otp not in otps.keys():
            fail("OTP {} for SKU is not found in the OTPs list".format(sku_otp, sku))

_validate_skus_otp(EXT_EARLGREY_SKUS, EXT_EARLGREY_OTP_CFGS)

def print_skus(name):
    print_json_test(
        name = name,
        json = json.encode(EXT_EARLGREY_SKUS),
    )

def check_skus(name):
    check_skus_rule(
        name = name,
        json = json.encode(EXT_EARLGREY_SKUS),
    )

def print_sku_keys(name):
    print_line(
        name = name,
        text = " ".join(sorted(EXT_EARLGREY_SKUS.keys())) + "\n",
    )
