# Copyright lowRISC contributors (OpenTitan project).
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0

def _print_json(ctx):
    json_file = ctx.actions.declare_file(ctx.label.name + ".json")
    ctx.actions.write(json_file, json.indent(ctx.attr.json, indent = "    "))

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
