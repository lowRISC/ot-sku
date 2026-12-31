# Copyright lowRISC contributors (OpenTitan project).
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0

"""Generate root-of-trust OTP partitions from public key files."""

load("@lowrisc_opentitan//rules:signing.bzl", "keyset")
load("@lowrisc_opentitan//rules/opentitan:toolchain.bzl", "LOCALTOOLS_TOOLCHAIN")

def _otp_json_rot_keys_from_keyset_info_impl(ctx):
    """ Decode the JSON OTP item data (used for transit)
        and build the JSON to pass to the opentitantool runner script.
    """

    # Item data, minus the keys
    entries = json.decode(ctx.attr.entries)
    if len(entries) != len(ctx.attr.keys):
        fail("Each key entry must have one public key file")

    # Process the key files
    # The keys were passed such that the first key is associated with the
    # first entry, and so on.
    key_files = []
    for entry, target in zip(entries, ctx.attr.keys):
        files = target.files.to_list()
        if len(files) != 1:
            fail("Public key {} must resolve to exactly one file".format(target.label))
        key_files.append(files[0])
        entry["path"] = files[0].path

    # At this point, entries also contains the path for each key file

    # Write the JSON into a file suitable to pass to our generate_root_key.py
    otp_keys_with_filenames_json = ctx.actions.declare_file("{}.otp_keys.json".format(ctx.label.name))
    ctx.actions.write(otp_keys_with_filenames_json, json.encode(entries))

    # Get the output partition json files
    # This mirrors the format from @ref _otp_json_builder() in @lowrisc_opentitan//rules//otp.bzl
    partitions_json_file = ctx.actions.declare_file("{}.json".format(ctx.label.name))

    # Finally, we need to run the gen_otp_rot_auth_json() tool ourselves in the same
    # way as is done in otp_json_rot_keys() in @lowrisc_opentitan//rules//otp.bzl.
    # That's because the implementation of that rule calls _otp_json_builder() directly

    # Declare the output file from the gen_otp_rot_auth_json() same format as
    # otp_json_rot_keys()
    output_file = ctx.actions.declare_file("{}.with_digest.json".format(ctx.label.name))
    tc = ctx.toolchains[LOCALTOOLS_TOOLCHAIN]

    # Run the local python tool to get OTP key hexstring from the file
    args = ctx.actions.args()
    args.add("--opentitantool", tc.tools.opentitantool.executable)
    args.add("--output", partitions_json_file)
    args.add(otp_keys_with_filenames_json)

    ctx.actions.run(
        executable = ctx.executable._generator,
        tools = [tc.tools.opentitantool],
        inputs = [otp_keys_with_filenames_json] + key_files,
        outputs = [partitions_json_file],
        arguments = [args],
    )

    # Run the gen_otp_rot_auth_json tool
    # The rest of this function is identical to _otp_json_rot_keys_impl()...
    # ... consider changing upstream opentitan to support the ability to
    # generate the input JSON at bazel execution time.
    gen_otp_rot_auth_json_args = ctx.actions.args()
    gen_otp_rot_auth_json_args.add("--input", partitions_json_file)
    gen_otp_rot_auth_json_args.add("--output", output_file)

    ctx.actions.run(
        outputs = [output_file],
        inputs = [partitions_json_file],
        arguments = [gen_otp_rot_auth_json_args],
        executable = tc.tools.gen_otp_rot_auth_json,
    )
    return [
        DefaultInfo(files = depset([output_file])),
        # Output the (internal) partitions JSON for printing it for test & debug purposes
        OutputGroupInfo(partitions_json = depset([partitions_json_file])),
    ]

_otp_json_rot_keys_from_keyset_info = rule(
    implementation = _otp_json_rot_keys_from_keyset_info_impl,
    attrs = {
        "entries": attr.string(mandatory = True),
        "keys": attr.label_list(allow_files = True, mandatory = True),
        "_generator": attr.label(
            default = Label(":generate_root_key_partitions"),
            executable = True,
            cfg = "exec",
        ),
    },
    toolchains = [LOCALTOOLS_TOOLCHAIN],
)

def make_otp_partitions(name, otp_keyset_info):
    """ Create the needed codesign and state OTP partitions
        Resolve public key file to hex representation of value via
        opentitantool.
    """

    # We require the keys and the other entries separate, because
    # keys are filepaths on the disk which bazel needs to treat as file
    # dependencies not just filename strings.
    # entries and keys MUST be correctly ordered so each entry corresponds
    # with each key.
    entries = []
    keys = []

    for algorithm, keyset in otp_keyset_info.items():
        # Loop round key info for this algorithm type
        for index, keyentry in enumerate(keyset["keydata"]):
            if len(keyentry["key"]) != 1:
                fail("Each key entry must specify exactly one public key")

            # The public key file for this OTP item
            keys.append(keyentry["key"].keys()[0])

            # The associated data for the partition item
            entry = {
                "algorithm": algorithm,
                "index": index,
                "type": keyentry["type"],
                "state": keyentry["state"],
            }
            if "config" in keyentry:
                entry["config"] = keyentry["config"]
            entries.append(entry)

    _otp_json_rot_keys_from_keyset_info(
        name = name,
        entries = json.encode(entries),
        keys = keys,
    )

def _print_otp_partitions_impl(ctx):
    files = ctx.attr.otp_partitions[OutputGroupInfo].partitions_json.to_list()
    json_file = files[0]

    # Note - blank echo adds a newline to the output since the generated JSON doesn't have one
    executable = ctx.actions.declare_file(ctx.label.name + ".sh")
    ctx.actions.write(executable, """#!/bin/sh
cat "{}"
echo
""".format(json_file.short_path), is_executable = True)

    return [DefaultInfo(executable = executable, runfiles = ctx.runfiles(files = [json_file]))]

# Print OTP Partitions, for test & debugging checks of the public key value as hex string
print_otp_partitions = rule(
    implementation = _print_otp_partitions_impl,
    doc = "Print the generated JSON partitions to stdout via bazel run",
    attrs = {
        "otp_partitions": attr.label(
            doc = "Target which was created by make_otp_partitions()",
            mandatory = True,
            providers = [OutputGroupInfo],
        ),
    },
    executable = True,
)

def make_keysets(name, keyset_config_dict):
    for keyname, key_cfg in keyset_config_dict.items():
        keyset(
            name = "{}_{}".format(name, keyname),
            build_setting_default = key_cfg.get("build_setting_default") or "",
            keys = dict([kv_pair for key_entry in key_cfg["keydata"] for kv_pair in key_entry["key"].items()]),
            keytype = key_cfg["keytype"],
            profile = key_cfg["profile"],
            tool = key_cfg["tool"],
        )
