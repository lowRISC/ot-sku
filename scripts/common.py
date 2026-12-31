#!/usr/bin/env python3
# Copyright lowRISC contributors (OpenTitan project).
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0

# Common utilities which are used in more than one script within this folder.

import argparse
import base64
import json
import subprocess
import sys
from pathlib import Path


def print_info(pargs, msg):
    if pargs.gha_console:
        print(f"::notice::{msg}")
    else:
        print(f"info: {msg}")


def print_warning(pargs, msg):
    if pargs.gha_console:
        print(f"::warning::{msg}")
    else:
        print(f"warning: {msg}")


def print_error(pargs, msg):
    if pargs.gha_console:
        print(f"::error::{msg}")
    else:
        print(f"error: {msg}")


def print_debug(pargs, msg):
    if not msg or pargs.verbose < 1:
        return
    print(f"debug: {msg}")


def print_group(pargs, name, content):
    if not content:
        return
    if pargs.gha_console:
        print(f"::group::{name}")
        print(content)
        print("::endgroup::")
    else:
        print(f"==== {name} ====")
        print(content)
        print("===============")


def parse_json(pargs, asset_msg, json_str):
    try:
        return json.loads(json_str)
    except Exception as e:
        print_error(pargs, f"cannot parse JSON of {asset_msg}")
        print_group(pargs, "error", e)
        print_group(pargs, "content info", json_str)
        sys.exit(1)


def run_or_exit(pargs, msg, *args, **kwargs):
    kwargs["capture_output"] = True
    print_debug(pargs, f"running: {args}")
    res = subprocess.run(
        *args,
        **kwargs,
    )
    print_debug(pargs, f"return code is {res.returncode}")
    print_debug(pargs, res.stderr.decode(errors='replace'))
    if res.returncode != 0:
        print_error(pargs, msg)
        print_group(pargs, "stderr", res.stderr.decode(errors='replace'))
        sys.exit(1)
    return res.stdout


def run_gh_or_exit(pargs, msg, cmd):
    pre_cmd = [pargs.gh_bin]
    if pargs.release_repo:
        pre_cmd.extend(["-R", pargs.release_repo])
    return run_or_exit(pargs, msg, pre_cmd + cmd, cwd=pargs.ot_sku_repo)


def push_commit(pargs, branch_name, commit_msg, file_info, content):
    filename = file_info["path"]
    run_or_exit(
        pargs,
        f"cannot push commit to branch {branch_name} on github",
        [pargs.gh_bin, "api", "--method", "PUT",
         f"repos/{pargs.release_repo}/contents/{filename}",
         "-f", f"message={commit_msg}",
         "-f", f"branch={branch_name}",
         "-f", "sha={}".format(file_info["sha"]),
         "-f", b"content=" + base64.b64encode(content),
         ],
    )


def get_file_content(pargs, ref, filename):
    file_info = run_or_exit(
        pargs,
        f"cannot retrieve the content of {filename}",
        [pargs.gh_bin, "api",
         f"repos/{pargs.release_repo}/contents/{filename}?ref={ref}"],
    ).decode('utf-8')
    return parse_json(pargs, "file info", file_info)


def get_file_content_on_current_checkout(pargs, filename):
    return run_or_exit(
        pargs,
        f"cannot retrieve the content of {filename}",
        ["git", "show", f"HEAD:{filename}"],
        cwd=pargs.ot_sku_repo,
    ).decode('utf-8').strip()


def get_common_args():
    """ Arguments which are common to all top-level parsers. """
    parser = argparse.ArgumentParser(add_help=False)
    parser.add_argument(
        '--gh-bin',
        default="gh",
        type=Path,
        help="path to the gh binary (default is to search in PATH)",
    )
    parser.add_argument(
        '--bazel-bin',
        default="bazelisk",
        dest="bazel_in_ot_sku",
        type=Path,
        help="path to the bazel/bazelisk binary to be used in the ot-sku repository " +
                "e.g for local buildifier (default is bazelisk, do NOT use OT bazelisk.sh " +
                "which is only used in opentitan repository!)",
    )
    parser.add_argument(
        '--ot-sku-repo',
        default=Path(__file__).parents[1],
        type=Path,
        help="path to the ot-sku repository (default is derived from the script path)",
    )
    parser.add_argument(
        '--gha-console',
        action='store_true',
        help="add Github action specific console workflow commands for debug/error messages",
    )
    parser.add_argument(
        '--verbose',
        '-v',
        action='count',
        default=0,
        help="increase verbosity level",
    )
    return parser
