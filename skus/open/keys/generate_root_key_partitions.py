# Copyright lowRISC contributors (OpenTitan project).
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0

""" Script to use OpenTitanTool to get OTP public key and make OTP partitions

    Input JSON format comprises a list of all keys which need to go into OTP, where each
    entry has the following structure:
    {
      "algorithm": "<OTP slot name type>",
      "index": <OTP slot number, for type>,
      "path": <filepath to the public key DER (or format accepted by opentitantool for this alg)>,
      "state": <value to write into auth state, e.g PROVISIONED>,
      "type": <value to write into type field e.g PROD>,
      ["config": <value to write into config field - SPX only, optional>]
    }

    Output JSON format is partition date formatted for jSON, for example:
    {
        "partitions": [
            {
                "name": "ROT_CREATOR_AUTH_CODESIGN",
                "items": [
                    {
                        "name": "ROT_CREATOR_AUTH_CODESIGN_ECDSA_KEY_TYPE0",
                        "value": "<value>"
                    },
                    {
                        "name": "ROT_CREATOR_AUTH_CODESIGN_ECDSA_KEY0",
                        "value": "<hexstring>"
                    }
                ]
            },
            {
                "name": "ROT_CREATOR_AUTH_STATE",
                "items": [
                    {
                        "name": "ROT_CREATOR_AUTH_STATE_ECDSA_KEY0",
                        "value": "<value>"
                    }
                ]
            }
        ]
    }
"""

import sys
import json
import subprocess
from argparse import (ArgumentParser, ArgumentTypeError)
from pathlib import Path

# This dictionary provides information about the key algorithm type
# which includes command info for opentitantool.
# They are used to construct the names of the OTP key slots.
# They are NOT the keytype passed to the keyset rule.
SUPPORTED_ALG_INFOS = {
    "ECDSA": {
        "config_supported": False,
        "ot_keytype": "ecdsa"
    },
    "SPX": {
        "config_supported": True,
        "ot_keytype": "spx"
    }
}

# Expected output key from opentitantool <alg> show key command that contains the pubkey value.
OTTOOL_JSON_KEY_FOR_PUBKEY_VALUE = "otp_encoded"


def _print_error_and_fail(msg):
    print(f"Error: {msg}", file=sys.stderr)
    sys.exit(1)


def _run_or_exit(msg, *args, **kwargs):
    kwargs["capture_output"] = True
    res = subprocess.run(
        *args,
        **kwargs,
    )
    if res.returncode != 0:
        _print_error_and_fail(f"{msg} - details: {res.stderr.decode(errors='replace')}")
    return res.stdout.decode('utf-8')


def _validate_file(filename_to_check):
    """ Check a file exists """

    filepath = Path(filename_to_check)

    if not filepath.is_file():
        raise ArgumentTypeError(f"Error: {filename_to_check} not found")

    return filepath


def main():
    parser = ArgumentParser(description="Generate OTP partitions with parse of public keys")
    parser.add_argument(
        "--opentitantool",
        type=_validate_file,
        required=True,
        help="Filepath of opentitantool to use",
    )
    parser.add_argument("--output", type=Path, required=True, help="Output JSON file to create")
    parser.add_argument("input", type=_validate_file, help="Input JSON file")

    args = parser.parse_args()

    # Load the input JSON file which represents a keyset_otp config dict for a single keyset.
    otp_keyset_entries = json.loads(args.input.read_text())

    codesign_slot_entries = dict()
    auth_state_slot_entries = dict()

    for entry in otp_keyset_entries:
        algorithm = entry["algorithm"]
        idx = entry["index"]
        keyconfig = None

        if algorithm not in SUPPORTED_ALG_INFOS:
            _print_error_and_fail(f"Unsupported OTP key algorithm: {algorithm}")

        algorithm_info = SUPPORTED_ALG_INFOS[algorithm]
        if "config" in entry and not algorithm_info["config_supported"]:
            _print_error_and_fail(f"Config is not supported for OTP key algorithm: {algorithm}")
        else:
            keyconfig = entry.get("config")

        # Run opentitantool <alg> key show <keyfile>
        result = _run_or_exit(
            f"Failed to encode {algorithm} public key",
            [str(args.opentitantool), "--rcfile=", "--format=json",
             algorithm_info["ot_keytype"], "key", "show", entry["path"]],
        )

        # Extract the hex string which is returned in the "otp_encoded" key of the JSON
        pubkey_value = json.loads(result)[OTTOOL_JSON_KEY_FOR_PUBKEY_VALUE]

        # Add the needed entries to the two otp partition dicts
        codesign_prefix = f"ROT_CREATOR_AUTH_CODESIGN_{algorithm}"
        auth_prefix = f"ROT_CREATOR_AUTH_STATE_{algorithm}"

        codesign_slot_entries[f"{codesign_prefix}_KEY_TYPE{idx}"] = entry["type"]
        codesign_slot_entries[f"{codesign_prefix}_KEY{idx}"] = pubkey_value
        if keyconfig:
            codesign_slot_entries[f"{codesign_prefix}_KEY_CONFIG{idx}"] = keyconfig

        auth_state_slot_entries[f"{auth_prefix}_KEY{idx}"] = entry["state"]

    # Prepare output JSON dict and write it
    partitions = {
        "partitions": [
            {
                "name": "ROT_CREATOR_AUTH_CODESIGN",
                "items": [
                    {"name": name, "value": value}
                    for name, value in codesign_slot_entries.items()
                ],
            },
            {
                "name": "ROT_CREATOR_AUTH_STATE",
                "items": [
                    {"name": name, "value": value}
                    for name, value in auth_state_slot_entries.items()
                ],
            }
        ]
    }

    args.output.write_text(json.dumps(partitions, indent=4))
    return 0


if __name__ == "__main__":
    sys.exit(main())
