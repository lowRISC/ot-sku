# Copyright lowRISC contributors (OpenTitan project).
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0

load("@rules_python//python:defs.bzl", "py_binary")

def _write_json(ctx):
    json_file = ctx.actions.declare_file(ctx.label.name + ".json")
    ctx.actions.write(json_file, json.indent(ctx.attr.json, indent = "    "))
    return json_file

def _print_json(ctx):
    json_file = _write_json(ctx)
    executable = ctx.actions.declare_file(ctx.label.name + ".sh")
    ctx.actions.write(executable, """#!/bin/sh
cat "{}"
""".format(json_file.short_path))

    return [DefaultInfo(executable = executable, runfiles = ctx.runfiles(files = [json_file]))]

print_json_test = rule(
    implementation = _print_json,
    attrs = {
        "json": attr.string(
            doc = "encoded JSON to print",
            mandatory = True,
        ),
    },
    test = True,
)

def _check_skus(ctx):
    json_file = _write_json(ctx)
    return [DefaultInfo(files = depset([json_file]))]

_check_skus_json = rule(
    implementation = _check_skus,
    attrs = {
        "json": attr.string(
            doc = "encoded generated SKU data",
            mandatory = True,
        ),
    },
)

def check_skus_rule(name, json):
    # Generate the JSON file locally
    json_target = name + "_json"
    _check_skus_json(
        name = json_target,
        json = json,
    )

    # Then use it along with a cfg.bzl supplied on bazel args list
    py_binary(
        name = name,
        srcs = ["check_skus_dict.py"],
        main = "check_skus_dict.py",
        data = [":" + json_target],
        args = ["$(location :" + json_target + ")"],
    )

def _print_line(ctx):
    text_file = ctx.actions.declare_file(ctx.label.name + ".txt")
    ctx.actions.write(text_file, ctx.attr.text)
    executable = ctx.actions.declare_file(ctx.label.name + ".sh")
    ctx.actions.write(executable, """#!/bin/sh
cat "{}"
""".format(text_file.short_path), is_executable = True)
    return [DefaultInfo(executable = executable, runfiles = ctx.runfiles(files = [text_file]))]

print_line = rule(
    implementation = _print_line,
    attrs = {
        "text": attr.string(
            doc = "Line to print",
            mandatory = True,
        ),
    },
    executable = True,
)
