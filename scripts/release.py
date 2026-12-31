#!/usr/bin/env python3
# Copyright lowRISC contributors (OpenTitan project).
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0

import argparse
import ast
import base64
import json
import re
import sys
import tempfile
from pathlib import Path
from urllib.parse import (urlparse, unquote_plus, parse_qsl)

# Import functions which are common amongst several scripts
# Flake8 linter moans if just import "*" so explicitly list them all...
from common import (
    parse_json,
    print_debug,
    print_error,
    print_group,
    print_warning,
    push_commit,
    run_gh_or_exit,
    run_or_exit,
    get_common_args,
    get_file_content,
    get_file_content_on_current_checkout
)


def check_assets_match(*, archive_dict, asset_info_dict):
    """ Check two assets match by comparing URLSs and digest strings.
        URLs are parsed to eliminate possible formatting issues;
        Digests expected in the format HASH:DIGEST - we do
        not individually validate the hash algs match.
    """
    if archive_dict["digest"].lower() != asset_info_dict["digest"].lower():
        return False

    # There is an unlikely cause the digests match but the assets are from different
    # releases (this is really only a testing use case) so go ahead and check URLs
    a_ = urlparse(archive_dict["url"])
    b_ = urlparse(asset_info_dict["browser_download_url"])

    return (a_.scheme == b_.scheme and
            a_.netloc.lower() == b_.netloc.lower() and
            unquote_plus(a_.path).strip('/') == unquote_plus(b_.path).strip('/') and
            set(parse_qsl(a_.query)) == set(parse_qsl(b_.query))
            )


def read_extension_bzl(pargs, extension_bzl):

    # Parse given extension.bzl using AST and return tuple of (the object, _ARCHIVES statement)
    extension_ast = ast.parse(extension_bzl)
    # Look for an assignment to '_ARCHIVES'
    archives_assign = None
    for stmt in extension_ast.body:
        if (isinstance(stmt, ast.Assign) and
            len(stmt.targets) == 1 and
            isinstance(stmt.targets[0], ast.Name) and
                stmt.targets[0].id == '_ARCHIVES'):
            archives_assign = stmt
    if not archives_assign:
        print_error(pargs, "could not find assignement to _ARCHIVES in extension.bzl")
        sys.exit(1)

    # Evaluate the original dictionary.
    if not isinstance(archives_assign.value, ast.Dict):
        print_error(pargs, "Cannot process _ARCHIVES in extension.bzl: a dictionary was expected")
        sys.exit(1)
    # Note that `literal_eval` is safe, it will not execute any python code. The downside
    # is that it only works for constants expressions but we know this is the case since
    # the content of _ARCHIVES was generated in the presign step.
    try:
        return ast.literal_eval(archives_assign.value), archives_assign
    except Exception as e:
        print_error(pargs, "cannot parse _ARCHIVES in extension.bzl")
        print_group(pargs, "error", e)
        print_group(
            pargs, "content",
            "\n".join(extension_bzl[archives_assign.lineno - 1:archives_assign.end_lineno])
        )
        sys.exit(1)


def modify_extension_bzl(pargs, extension_bzl, archives):

    # Parse existing entries and then just overwrite the ones of interest.
    curr_archives, archives_assign = read_extension_bzl(pargs, extension_bzl)
    archives = curr_archives | {
        pargs.sku: archives
    }

    # Use the AST info to remove the old assignment and create a new one.
    extension_bzl = extension_bzl.splitlines(True)
    extension_bzl[archives_assign.lineno - 1:archives_assign.end_lineno] = \
        "_ARCHIVES = " + json.dumps(archives, indent="    ") + "\n"

    return ''.join(extension_bzl)


def modify_workflow_release(pargs, workflow_release, anchors):
    anchors = anchors.copy()
    workflow_release = workflow_release.splitlines(True)
    # Create a regex to search and edit anchors. # We look for lines of the form:
    # <spaces>default: <value> # <<< ANCHOR >>>
    anchor_re = re.compile(r"\s*default: (.*) # <<< (.*) >>>\s*\n")
    # Look for the anchors, not super efficient but there will be only a small number of them.
    for (i, line) in enumerate(workflow_release):
        res = anchor_re.fullmatch(line)
        if not res:
            continue
        value = anchors.pop(res.group(2), None)
        if not value:
            # Ignore anchors not in the dictionary.
            continue
        # Edit the value
        workflow_release[i] = line[:res.start(1)] + value + line[res.end(1):]

    # Make sure anchors were found.
    if anchors:
        print_error(pargs, "The following anchors were not found: {}".format(
            ','.join(anchors.keys())
        ))
        sys.exit(1)

    return ''.join(workflow_release)


def get_release_info(pargs, tag):
    # Get asset information so that we can update the archives in the extension.
    release_info = run_gh_or_exit(pargs, "cannot query release assets", [
        "release", "view", tag, "--json", "assets,targetCommitish,url"])
    return parse_json(pargs, "release asset", release_info)


def target_commitish_to_sha(pargs, commitish):
    return run_or_exit(
        pargs,
        "cannot retrieve release target SHA",
        [pargs.gh_bin, "api", "-H", "Accept: application/vnd.github.sha",
         f"repos/{pargs.release_repo}/commits/{commitish}"],
    ).decode('utf-8').strip()


def create_ref(pargs, msg_type, sha, ref):
    run_or_exit(
        pargs,
        f"cannot create {msg_type} on github",
        [pargs.gh_bin, "api", "--method", "POST",
         f"repos/{pargs.release_repo}/git/refs",
         "-f", f"ref={ref}",
         "-f", f'sha={sha}'],
    )


def create_branch(pargs, branch_sha, branch_name):
    create_ref(pargs, f"branch {branch_name}", branch_sha, f"refs/heads/{branch_name}")


def create_pr(pargs, head, base, title, body):
    pr_info = run_or_exit(
        pargs,
        "cannot create pull request on github",
        [pargs.gh_bin, "api", "--method", "POST",
         "-H", "Accept: application/vnd.github+json",
         f"repos/{pargs.release_repo}/pulls",
         "-f", f"title={title}",
         "-f", f"head={head}",
         "-f", f"base={base}",
         "-f", f"body={body}",
         ],
    )
    return parse_json(pargs, "pr info", pr_info)


def download_asset(pargs, asset_info):
    asset = run_or_exit(
        pargs,
        "cannot retrieve asset",
        [pargs.gh_bin, "api", "-H", "Accept: application/octet-stream",
         asset_info["url"]]
    )
    # TODO verify hash?
    return asset


def asset_name_match(candidate_name, asset_name_constraint):
    asset_name, allowed_exts = asset_name_constraint
    for ext in allowed_exts:
        if candidate_name.endswith(ext) and candidate_name.removesuffix(ext) == asset_name:
            return True
    return False


def get_release_asset_info(pargs, release_info, asset_names, allow_no_match=False):
    res = {}
    for (key, asset_name) in asset_names.items():
        # Expand SKU in asset name.
        name, allowed_exts = asset_name
        asset_name = (name.format(sku=pargs.sku), allowed_exts)
        assets = [
            asset
            for asset in release_info["assets"]
            if asset_name_match(asset["name"], asset_name)
        ]
        if len(assets) == 0:
            if allow_no_match:
                # Skip this item
                continue
            print_error(pargs, f"no asset matching {asset_name} in release {pargs.tag}")
            sys.exit(1)
        if len(assets) > 1:
            print_error(pargs, f"more than one asset matching {asset_name} in release {pargs.tag}")
            sys.exit(1)
        asset_info = run_or_exit(
            pargs,
            "cannot query asset info",
            [pargs.gh_bin, "api", assets[0]["apiUrl"]]
        )
        res[key] = parse_json(pargs, "release asset", asset_info)
    return res


def decode_github_integrity(digest):
    # The digest format of Github does not seem to be documented.
    # Experimentally, it seems to be 'sha256:<hash>'
    # We store the hash name along with the digest in the same format
    assert digest.startswith('sha256:'), 'release asset digest does not use SHA256'
    return {
        'digest': digest
    }


def check_repo_clean(pargs, repo_name, repo_path):
    # Make sure that git repository is clean.
    run_or_exit(
        pargs,
        f"cannot create a release because the {repo_name} repository is not clean",
        ["git", "diff-index", "--exit-code", "HEAD"],
        cwd=repo_path,
    )


def get_repo_head(pargs, repo_path):
    return run_or_exit(
        pargs,
        f"cannot parse HEAD in repository {repo_path}",
        ["git", "rev-parse", "HEAD"],
        cwd=repo_path,
    ).decode('utf-8').strip()


def cquery_path(pargs, label):
    output = run_or_exit(
        pargs,
        "bazel cquery failed",
        [pargs.bazelisk, "cquery", "--output=files"] + pargs.bazel_opts + [label],
        cwd=pargs.ot_repo,
    ).decode('utf-8').splitlines()
    if len(output) != 1:
        print_error(pargs, "bazel cquery output has unexpected format:")
        print_group(pargs, "cquery output", output)
        sys.exit(1)
    return (pargs.ot_repo / Path(output[0])).resolve()


ARCHIVES_EXTENSIONS = [
    ".zip", ".tar.xz",
]


ARTIFACTS = {
    "perso": {
        "presign_label": "@provisioning_exts//open/perso:presign_perso_{sku}",
        "presign_name": ("presign_perso_{sku}", ARCHIVES_EXTENSIONS),
        "presign_ext_repo": "presign_perso",
        "sig_test_label": "@provisioning_exts//open/perso:signature_test_{sku}",
        "release_label": "@provisioning_exts//open/perso:perso_release_{sku}",
        "release_name": ("perso_release_{sku}", ARCHIVES_EXTENSIONS),
        "release_ext_repo": "perso_release",
    },
    "rom_ext": {
        "presign_label": "@provisioning_exts//open/rom_ext:presign_rom_ext_{sku}",
        "presign_name": ("presign_rom_ext_{sku}", ARCHIVES_EXTENSIONS),
        "presign_ext_repo": "presign_rom_ext",
        "sig_test_label": "@provisioning_exts//open/rom_ext:signature_test_{sku}",
        "release_label": "@provisioning_exts//open/rom_ext:rom_ext_release_{sku}",
        "release_name": ("rom_ext_release_{sku}", ARCHIVES_EXTENSIONS),
        "release_ext_repo": "rom_ext_release",
    },
}


def run_buildifier_on(pargs, file_content):
    # Builidifier only runs on files so we need to create a temporary file.
    with tempfile.NamedTemporaryFile(suffix=".bzl") as f:
        f.write(file_content)
        f.flush()
        run_or_exit(
            pargs,
            "cannot format file using buildifier",
            [pargs.bazel_in_ot_sku, "run", "--",
             "@buildifier_prebuilt//:buildifier",
             f.name],
            cwd=pargs.ot_sku_repo,
        )
        f.seek(0)
        return f.read()


def verify_archives_in_artefacts(pargs, release_artifacts, presign_release_info):
    """
        verify that needed entries in _ARCHIVES have same URL as the presign assets.
        @param pargs: Command line arguments
        @param release_artifacts: List of artefacts which need to be released.
        @param presign_release_info: Info from the presign artefact release bundle
        @return True if all match, False if not
    """
    # First load _ARCHIVES oject from extension.bzl file in the current checkout
    curr_extension_bzl_content = \
        get_file_content_on_current_checkout(pargs, "extension.bzl")

    # Grab the _ARCHIVES object from the extension.bzl file.
    curr_archives, _ = read_extension_bzl(pargs, curr_extension_bzl_content)

    needed_asset_info = get_release_asset_info(
        pargs, presign_release_info,
        {
            ARTIFACTS[art]["presign_ext_repo"]: ARTIFACTS[art]["presign_name"]
            for art in release_artifacts
        }
    )

    # Sanity check for no assets (which is probably incorrect but we can't check them here)
    if not needed_asset_info:
        print_warning(pargs, "No presign assets in presign release - cannot check against codebase")
        return

    # For every and any asset entry in `needed_asset_info' there should be a matching entry in
    # _ARCHIVES with the same key, given that we asked for only those assets actually
    # placed into the release presign bundle.
    # We then need to confirm that in all cases the entries match, which we do by comparing
    # the digests and the URL for the resource. If any do not match then there is a problem.
    # We also check here for exceptions which could occur on mismatch in keys or lack of assets
    # (if other flows went wrong).
    try:
        if all(check_assets_match(archive_dict=curr_archives[pargs.sku][k], asset_info_dict=v)
               for k, v in needed_asset_info.items()
               ):
            return
        # else things failed, so exit out the script...
        print_error(pargs, "All presign assets do NOT match ARCHIVES; codebase out of sync. "
                    "This is likely caused by a mismatch between your branch and the pre-sign "
                    "release selected."
                    )

    except KeyError as e:
        print_error(pargs, "Structure of repository codebase or release assets is corrupt")
        print_group(pargs, "stderr", e)

    sys.exit(1)


def create_presign_release(pargs):
    artifact_labels = [
        ARTIFACTS[art]["presign_label"].format(sku=pargs.sku)
        for art in pargs.release_artifacts
    ]

    # Record HEAD of the opentitan and ot-sku repositories.
    ot_head = get_repo_head(pargs, pargs.ot_repo)
    ot_sku_head = get_repo_head(pargs, pargs.ot_sku_repo)

    # Build the artifacts.
    run_or_exit(pargs, "cannot build provisioning artifacts", [
        pargs.bazelisk, "build"] + pargs.bazel_opts + [
        "--stamp"] + artifact_labels,
        cwd=pargs.ot_repo,
    )

    # Obtain absolute paths to the artefacts.
    binaries = [cquery_path(pargs, label) for label in artifact_labels]

    # Record release information.
    release_info = pargs.release_info | {
        'ot_head': ot_head,
        'presign_ot_sku_head': ot_sku_head,
        'release_artifacts': pargs.release_artifacts,
        'sku': pargs.sku,
    }
    release_info_json_path = Path("release_info.json")
    release_info_json_path.write_text(json.dumps(release_info, indent="    "))

    # Create release.
    default_release_notes = "This is a presigning release of the following artifacts: {}".format(
        ",".join(pargs.release_artifacts)
    )
    run_gh_or_exit(pargs, "cannot create release", [
        "release",
        "create",
        # Pre-release.
        "-p",
        # Use tag as release notes if none is provided.
        "-n", pargs.release_notes or default_release_notes,
        # Use tag as title if none is provided.
        "-t", pargs.release_title or pargs.tag,
        # Target the commit at which we did the build.
        "--target", ot_sku_head,
        # Release tag
        pargs.tag,
        # Release a info file
        release_info_json_path.resolve(),
    ] + binaries,  # Binaries to release
    )


def create_presign_branch(pargs):
    # Important note:
    # this entire function is written in such a way that it does not need git
    # access. It only requires access the github API through `gh`.

    # Get asset information so that we can update the archives in the extension.
    release_info = get_release_info(pargs, pargs.tag)

    # Convert release target into a SHA.
    release_sha = target_commitish_to_sha(pargs, release_info["targetCommitish"])

    # Get asset information.
    artifact_info = get_release_asset_info(
        pargs, release_info, {
            ARTIFACTS[art]["presign_ext_repo"]: ARTIFACTS[art]["presign_name"]
            for art in pargs.release_artifacts
        }
    )

    # Get the content of the original extension file.
    orig_extension_bzl = get_file_content(pargs, release_sha, "extension.bzl")

    # Generate a modified extension file.
    new_extension_bzl = modify_extension_bzl(
        pargs,
        base64.b64decode(orig_extension_bzl["content"]).decode('utf-8'),
        {
            repo: {
                "url": art_info["browser_download_url"],
            } | decode_github_integrity(art_info['digest'])
            for (repo, art_info) in artifact_info.items()
        }
    ).encode('utf-8')

    # Run buildifier to make sure that it is formatted properly.
    new_extension_bzl = run_buildifier_on(
        pargs,
        new_extension_bzl
    )

    # Create a release branch.
    create_branch(pargs, release_sha, pargs.create_branch)

    # Push a commit to the branch.
    push_commit(
        pargs, pargs.create_branch,
        f"Update archives for presigning release {pargs.tag}",
        orig_extension_bzl, new_extension_bzl
    )


def create_postsign_release(pargs):
    # Get current ot-sku head for the target release.
    ot_sku_head = get_repo_head(pargs, pargs.ot_sku_repo)
    # Obtain the release_info.json file from the pre-sign release.
    presign_release_info = get_release_info(pargs, pargs.post_sign)
    # Get asset information.
    release_info_artifact = get_release_asset_info(
        pargs, presign_release_info, {
            "": ("release_info", [".json"])
        }
    )
    release_info = parse_json(pargs, "release_info.json",
                              download_asset(pargs, release_info_artifact[""]))

    # Release all artifacts which were requested and for which a pre-sign release was done.
    release_artifacts = [
        artifact for artifact in pargs.release_artifacts
        if artifact in release_info["release_artifacts"]
    ]

    # Switch the OpenTitan repository to the correct commit.
    run_or_exit(
        pargs,
        "cannot checkout {} in repository {}".format(release_info["ot_head"], pargs.ot_repo),
        ["git", "checkout", release_info["ot_head"]],
        cwd=pargs.ot_repo,
    )

    # Verify that the checked out ARCHIVES URLs link to the presign release assets
    print_debug(pargs, "Checking for pre-sign release and current branch mismatch...")
    verify_archives_in_artefacts(pargs, release_artifacts, presign_release_info)
    print_debug(pargs, "Pre-sign release does match current branch")

    # Run a signature test check.
    run_or_exit(pargs, "cannot verify the signatures", [
        pargs.bazelisk, "test"] + pargs.bazel_opts + [
        "--test_output=streamed"] + [
            ARTIFACTS[art]["sig_test_label"].format(sku=pargs.sku) for art in release_artifacts],
        cwd=pargs.ot_repo,
    )

    artifact_labels = [
        ARTIFACTS[art]["release_label"].format(sku=pargs.sku)
        for art in release_artifacts
    ]
    # Build the artifacts.
    run_or_exit(pargs, "cannot build release artifacts", [
        pargs.bazelisk, "build"] + pargs.bazel_opts + [
        "--stamp"] + artifact_labels,
        cwd=pargs.ot_repo,
    )

    # Obtain absolute paths to the artefacts.
    binaries = [cquery_path(pargs, label) for label in artifact_labels]

    # Record release information.
    release_info = release_info | pargs.release_info | {
        'postsign_ot_sku_head': ot_sku_head,
        # We might have a smaller list if we release only a subset.
        'release_artifacts': release_artifacts,
    }
    release_info_json_path = Path("release_info.json")
    release_info_json_path.write_text(json.dumps(release_info, indent="    "))

    # Create release.
    run_gh_or_exit(pargs, "cannot create release", [
        "release",
        "create",
        # Pre-release.
        "-p",
        # Use tag as release notes if none is provided.
        "-n", pargs.release_notes or pargs.tag,
        # Use tag as title if none is provided.
        "-t", pargs.release_title or pargs.tag,
        # Target the commit at which we did the build.
        "--target", ot_sku_head,
        # Release tag
        pargs.tag,
        # Release a info file
        release_info_json_path.resolve(),
    ] + binaries,  # Binaries to release
    )


def create_postsign_branch(pargs):
    # Important note:
    # this entire function is written in such a way that it does not need git
    # access. It only requires access the github API through `gh`.

    # Get asset information so that we can update the archives in the extension.
    release_info = get_release_info(pargs, pargs.tag)

    # Convert release target into a SHA.
    release_sha = target_commitish_to_sha(pargs, release_info["targetCommitish"])

    # Get asset information.
    artifact_info = get_release_asset_info(
        pargs, release_info, {
            art_info["release_ext_repo"]: art_info["release_name"]
            for art_info in ARTIFACTS.values()
        },
        allow_no_match=True,
    )

    # Get the content of the original extension file.
    orig_extension_bzl = get_file_content(pargs, release_sha, "extension.bzl")

    # Generate a modified extension file.
    new_extension_bzl = modify_extension_bzl(
        pargs,
        base64.b64decode(orig_extension_bzl["content"]).decode('utf-8'),
        {
            repo: {
                "url": art_info["browser_download_url"],
            } | decode_github_integrity(art_info['digest'])
            for (repo, art_info) in artifact_info.items()
        },
    ).encode('utf-8')

    # Run buildifier to make sure that it is formatted properly.
    new_extension_bzl = run_buildifier_on(
        pargs,
        new_extension_bzl
    )

    # Create a release branch.
    create_branch(pargs, release_sha, pargs.create_branch)

    # Push a commit to the branch.
    push_commit(
        pargs, pargs.create_branch,
        "Update archives for release",
        orig_extension_bzl, new_extension_bzl
    )


def main(argv):
    common_parser = get_common_args()
    parser = argparse.ArgumentParser(parents=[common_parser])
    parser.add_argument(
        '--ot-repo',
        type=Path,
        required=True,
        help="path to the opentitan repository",
    )
    parser.add_argument(
        '--release-notes',
        help="Github release notes (default is automatically generated)",
    )
    parser.add_argument(
        '--release-title',
        help="Github release title (default is the tag)",
    )
    parser.add_argument(
        '--release-repo',
        help="Github release repository (default is the same as ot-sku)",
    )
    parser.add_argument(
        '--release-artifacts',
        help="Comma separated list of artifacts to release (default is all, valid: {artiflist})",
        default=[],
        action='append',
    )
    parser.add_argument(
        '--create-branch',
        help="name of the release branch to create (optional)",
    )
    parser.add_argument(
        'tag',
        metavar='TAG',
        help="release tag",
    )
    parser.add_argument(
        '--skip-git-clean',
        action='store_true',
        help="skip checks that opentitan/ot-sku repositories are clean (development only)",
    )
    parser.add_argument(
        '--release-info',
        default=[],
        action='append',
        help="Add key-value pair to the release_info.json file. The format is KEY=VALUE"
    )
    parser.add_argument(
        '--sku',
        required=True,
        help="Which SKU to create a release for"
    )
    step_group = parser.add_mutually_exclusive_group(required=True)
    step_group.add_argument(
        '--pre-sign',
        action='store_true',
        help="Perform pre-signing steps"
    )
    step_group.add_argument(
        '--post-sign',
        metavar='TAG',
        help="Perform post-signing steps, using the provided GitHub release tag "
    )
    args = parser.parse_args()

    # Parse release info.
    release_info = {}
    for kvp in args.release_info:
        if '=' not in kvp:
            print_error(args, f"invalid key-value pair '{kvp}'")
            sys.exit(1)
        key, val = kvp.split('=', maxsplit=1)
        release_info[key] = val
    args.release_info = release_info

    # Parse artifacts list. An empty list means all.
    if not args.release_artifacts:
        args.release_artifacts = list(ARTIFACTS.keys())
    args.release_artifacts = list(set(art for x in args.release_artifacts for art in x.split(',')))
    if invalid := [art for art in args.release_artifacts if art not in ARTIFACTS.keys()]:
        print_error(args, "invalid artifact: {}".format(invalid[0]))
        sys.exit(1)

    # Resolve some paths since we are going to change the current directory.
    # Also do some sanity checks.
    args.ot_sku_repo = args.ot_sku_repo.resolve()
    if not (args.ot_sku_repo / 'MODULE.bazel').exists() or not (args.ot_sku_repo / 'extension.bzl').exists():  # noqa:E501
        print_error(args, f"{args.ot_sku_repo} does not seem to point to the ot-sku repository")
        sys.exit(1)
    args.ot_repo = args.ot_repo.resolve()
    if not (args.ot_repo / 'MODULE.bazel').exists() or not (args.ot_repo / 'bazelisk.sh').exists():
        print_error(args, f"{args.ot_sku_repo} does not seem to point to the opentitan repository")
        sys.exit(1)

    # Options to use when running bazel from opentitan repo
    # When running with installed bazelisk, use `args.bazel_in_ot_sku`
    args.bazelisk = args.ot_repo / 'bazelisk.sh'
    args.bazel_opts = [
        f"--override_module=ot_provisioning_exts={args.ot_sku_repo}",
    ]

    # Make sure that git repositories are clean.
    if not args.skip_git_clean:
        check_repo_clean(args, "ot-sku", args.ot_sku_repo)
        check_repo_clean(args, "opentitan", args.ot_repo)

    # Check if a release already exists.
    release_list = run_gh_or_exit(args, "cannot query release list", [
        "release", "list", "-L", "1000"]).decode('utf-8').split()
    # The format of each line of the output is:
    # <tag> ...
    if any(release.split()[0] == args.tag for release in release_list):
        print_error(args, f"release {args.tag} already exists")
        sys.exit(1)

    # Find the name of the current repository if none was provided:
    if not args.release_repo:
        repo_info = run_gh_or_exit(
            args, "cannot query repository information",
            ["repo", "view", "--json", "nameWithOwner"],
        ).decode('utf-8')
        repo_info = parse_json(args, "repository info", repo_info)
        args.release_repo = repo_info["nameWithOwner"]

    if args.pre_sign:
        create_presign_release(args)
        if args.create_branch:
            create_presign_branch(args)
    if args.post_sign:
        create_postsign_release(args)
        if args.create_branch:
            create_postsign_branch(args)


if __name__ == '__main__':
    sys.exit(main(sys.argv))
