# Copyright lowRISC contributors (OpenTitan project).
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0

# Simple python script to check the generated SKUs with an existing
# EARLGREY_SKUS bazel dictionary.

import json
import pathlib
import argparse
import sys
import ast
from typing import Optional

EXT_EARLGREY_SKUS = "EXT_EARLGREY_SKUS"


def validate_filename(extensions=None):
    """ Check if filename valid, and if extension is in list if applicable """
    def inner(filename_to_check):
        filepath = pathlib.Path(filename_to_check)

        if not filepath.is_file():
            raise argparse.ArgumentTypeError(
                f"{filename_to_check} is not found or is not a valid file")

        if extensions and filepath.suffix.lower() not in extensions:
            raise argparse.ArgumentTypeError(
                "{} must have one of the following extensions: {}".format(
                    filename_to_check,
                    ", ".join(f"'{x}'" for x in extensions)
                )
            )

        return filepath
    return inner


def parse_ast_to_dict(bazel_cfg_file: pathlib.Path, reqd_dict_name: str) -> Optional[dict]:
    """ Parse an existing cfg.bzl to get a python dict of the object of interest. """
    try:
        needed_stmts = [
            stmt for stmt in ast.parse(bazel_cfg_file.read_text()).body
            if isinstance(stmt, ast.Assign) and len(stmt.targets) == 1 and
            isinstance(stmt.targets[0], ast.Name) and
            stmt.targets[0].id == reqd_dict_name
        ]

        if len(needed_stmts) == 1:
            return ast.literal_eval(needed_stmts[0].value)
        else:
            print(f"{bazel_cfg_file.name} does not appear to contain a '{reqd_dict_name}' dict")

    except Exception as e:
        print(f"{bazel_cfg_file.name} is not a valid cfg.bzl or contained errors: {e}")

    return None


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description="check_skus_dict")
    parser.add_argument(
        "json_file",
        help="JSON file containing generated SKUs dict",
        type=validate_filename([".json"])
    )
    parser.add_argument(
        "cfg_file",
        help="cfg.bzl file with existing SKUs dict to compare",
        type=validate_filename([".bzl"])
    )
    parser.add_argument(
        "--cfg_dict",
        help="Dictionary to find in cfg.bzl (optional, default=f'{EXT_EARLGREY_SKUS}')",
        required=False,
        default=EXT_EARLGREY_SKUS
    )

    args = parser.parse_args()

    skus_dict_json = json.loads(args.json_file.read_text())
    bazel_cfg_dict = parse_ast_to_dict(args.cfg_file, args.cfg_dict)
    if not bazel_cfg_dict:
        sys.exit(1)

    # Compare each entry; every one found in bazel_cfg_dict should match exactly
    # that in skus_dict_json. Skus_dict_json may contain other entries.

    # To allow dumps, look round rather than use "all()"
    matches = [(k, v) for k, v in skus_dict_json.items() if k in bazel_cfg_dict]

    result = True
    for k, v in matches:
        cfg_v = bazel_cfg_dict[k]
        if v != cfg_v:
            print(f"Generated SKU does not match cfg.bzl for '{k}'")

            # Check for generated SKU keys which are not in cfg.bzl one
            only_in_generated = v.keys() - cfg_v.keys()
            only_in_cfg = cfg_v.keys() - v.keys()

            if only_in_generated:
                print("The following settings were generated but not in cfg.bzl: {}".format(
                    ", ".join(only_in_generated)
                ))

            if only_in_cfg:
                print("The following settings were missing from generated: {}".format(
                    ", ".join(only_in_cfg)
                ))

            # Find alike keys with different settings
            differents = {
                setting: (generated, cfg_v[setting])
                for setting, generated in v.items()
                if setting in cfg_v and generated != cfg_v[setting]
            }

            if differents:
                print("The following setting values do not match:")
                for k, (val1, val2) in differents.items():
                    print(f"Setting {k}: {val1} != {val2}")
            result = False

    # Name any keys in skus_dict_json not in bazel_cfg_dict
    print(
        "The following SKUs were automatically generated and not found in the cfg.bzl:\n{}".format(
            '\n'.join(k for k in skus_dict_json if k not in bazel_cfg_dict)
        )
    )

    if result:
        print("Generated SKUs match those in the cfg.bzl")
        sys.exit(0)
    else:
        print("Generated SKUs do NOT match those in the cfg.bzl")
        sys.exit(1)
