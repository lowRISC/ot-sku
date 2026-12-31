#!/usr/bin/env python3
# Copyright lowRISC contributors (OpenTitan project).
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0

# Script to update the pre-sign workflow file with the list of SKUs as defined from
# running the print_sku_names rule.

# Note: YAML parsing is done with yq because PyYaml won't preserve comments are other
# python packages are not available in upstream OpenTitan. yq is available from any
# github runner.  To test locally, install with `sudo snap install yq`.

import argparse
import sys
from pathlib import Path

# Linter moans if just import "*" so explicitly list them all...
from common import (
    parse_json,
    print_error,
    print_debug,
    push_commit,
    run_gh_or_exit,
    run_or_exit,
    get_common_args,
    get_file_content,
)

# Constant strings
GET_SKUS_TARGET = "@provisioning_exts//:print_sku_names"
WORKFLOW_FILE_KEY = ".on.workflow_dispatch.inputs.sku.options"
GH_BOT_SIGNOFF_MSG = "\n\nSigned-off-by: github-actions[bot] <41898282+github-actions[bot]@users.noreply.github.com>"  # noqa:E501
PRESIGN_ACTIONS_YAML = r".github/workflows/pre-sign-release.yml"
SKUS_CFG_FILE = r"skus/cfg.bzl"


def validate_filename(pargs, filename_to_check, extensions=None):
    """ Check if filename valid, and if extension is in list if applicable """

    filepath = Path(filename_to_check)

    if not filepath.is_file():
        print_error(pargs, f"{filename_to_check} is not found or is not a valid file")
        return None

    if extensions and filepath.suffix.lower() not in extensions:
        print_error(pargs, "{} must have one of the following extensions: {}".format(
                    filename_to_check,
                    ", ".join(f"'{x}'" for x in extensions)
                    ))
        return None
    return filepath


def main(argv):
    common_parser = get_common_args()
    parser = argparse.ArgumentParser(parents=[common_parser])
    parser.add_argument(
        '--github_yaml',
        help="Github actions YAML to be checked and updated",
        required=False,
        default=PRESIGN_ACTIONS_YAML,
    )
    parser.add_argument(
        '--cfg_bzl',
        help="Bazel cfg file to parse for SKUs",
        required=False,
        default=SKUS_CFG_FILE,
    )

    args = parser.parse_args()

    # Resolve some paths since we are going to change the current directory.
    # Also do some sanity checks.
    args.ot_sku_repo = args.ot_sku_repo.resolve()
    if not (args.ot_sku_repo / 'MODULE.bazel').exists() or not (args.ot_sku_repo / 'extension.bzl').exists():  # noqa:E501
        print_error(args, f"{args.ot_sku_repo} does not seem to point to the ot-sku repository")
        return 1

    # Prepare full filenames now we have the repo path.
    args.github_yaml = validate_filename(args, Path(args.ot_sku_repo) / args.github_yaml, [".yml"])
    if not args.github_yaml:
        return 1

    args.cfg_bzl = validate_filename(args, Path(args.ot_sku_repo) / args.cfg_bzl, [".bzl"])
    if not args.cfg_bzl:
        return 1

    # Get current repo name
    args.release_repo = None
    repo_info = run_gh_or_exit(
        args, "cannot query repository information",
        ["repo", "view", "--json", "nameWithOwner"],
    ).decode('utf-8')

    repo_info = parse_json(args, "repository info", repo_info)
    args.release_repo = repo_info["nameWithOwner"]

    # Options to use when running bazel in this repo (ot-sku).
    # If not defined, attempt to fall back to bazelisk.sh.
    if not args.bazel_in_ot_sku:
        args.bazel_in_ot_sku = args.ot_sku_repo / 'bazelisk.sh'

    args.bazel_opts = []

    # Run bazel command to gather names of all SKUs defined in this repo
    skus_list = run_or_exit(args, "cannot deduce names of SKUs", [
        args.bazel_in_ot_sku, "run"] + args.bazel_opts + [GET_SKUS_TARGET],
        cwd=args.ot_sku_repo,
    )

    # Skus list comes back as a space separated string so format to list
    available_skus = skus_list.decode('utf-8').strip().split(' ')

    # Read the current options
    yaml_skus = run_or_exit(
        args,
        f"cannot read {args.github_yaml}",
        ["yq", "eval", f"{WORKFLOW_FILE_KEY}[]", str(args.github_yaml)],
        cwd=args.ot_sku_repo,
    ).decode('utf-8').strip().split()

    if sorted(available_skus) == sorted(yaml_skus):
        # Nothing to do!
        print_debug(args, "SKUs list is already up to date")
        return 0

    print_debug(args, "SKUs list requires updating...")
    # Ascertain current branch name
    curr_branch = run_or_exit(
        args,
        "cannot ascertain current branch",
        ["git", "branch", "--show-current"],
        cwd=args.ot_sku_repo,
    ).decode('utf-8').strip()

    # Get YAML to replace
    yaml_update_string = ','.join(f'"{sku}"' for sku in available_skus)
    new_yaml_content = run_or_exit(
        args,
        f"cannot write {args.github_yaml}",
        ["yq", "eval", f'{WORKFLOW_FILE_KEY}=[{yaml_update_string}]', str(args.github_yaml)],
        cwd=args.ot_sku_repo,
    ).decode('utf-8').strip()

    # Add an empty newline as yq doesn't seem to do so
    new_yaml_content += '\n'

    # Get the original - for this we must use the relative path within the repo
    orig_yaml = get_file_content(args,
                                 curr_branch,
                                 args.github_yaml.relative_to(Path(args.ot_sku_repo))
                                 )

    print_debug(args, "Push commit updated YAML...")
    push_commit(
        args, curr_branch,
        "Update SKUs list in pre-sign action YAML" + GH_BOT_SIGNOFF_MSG,
        orig_yaml, new_yaml_content.encode('utf-8')
    )

    print_debug(args, "Update complete")
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
