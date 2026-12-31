# Copyright lowRISC contributors (OpenTitan project).
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0

load("@lowrisc_opentitan//rules:signing.bzl", "keyset")
load("ca_configs.bzl", "CA_CONFIGS")

package(default_visibility = ["//visibility:public"])

exports_files(glob(["**"]))

[
    filegroup(
        name = "ca_data_{}".format(ca),
        srcs = ca_cfg["srcs"] + [ca_cfg["certificate"]],
    )
    for (ca, ca_cfg) in CA_CONFIGS.items()
]

[
    keyset(
        name = "endorsement_{}".format(ca),
        build_setting_default = "",
        keys = ca_cfg["keys"],
        keytype = ca_cfg["keytype"],
        profile = ca_cfg["profile"],
        tool = ca_cfg["tool"],
    )
    for (ca, ca_cfg) in CA_CONFIGS.items()
]

# Rule to read the subjectKeyIdentifier from the CA certificate for a defined CA in the CA_CFG to
# a text file. Runs for every defined CA.
[
    genrule(
        name = "subject_key_identifier_{}".format(ca),
        srcs = [ca_cfg["certificate"]],
        outs = ["subject_key_identifier_{}.txt".format(ca)],
        cmd = """
set -euo pipefail
$(location @openssl) x509 -in $(SRCS) -noout -ext subjectKeyIdentifier |
    sed -n '/Subject Key Identifier:/{
        n
        s/[^[:xdigit:]]//g
        /^[[:xdigit:]]\\{40\\}$$/{
            y/abcdef/ABCDEF/
            s/^/0x/
            p
        }
    }' > $(OUTS)
test -s $(OUTS)
""",
        tags = ["manual"],
        tools = ["@openssl"],
    )
    for (ca, ca_cfg) in CA_CONFIGS.items()
]

# Rule to read the subjectKeyIdentifier value that is generated to a text file and compare with
# the provided key_id field, for every entry in CA_CONFIGS.
[
    genrule(
        name = "check_key_id_{}".format(ca),
        srcs = [":subject_key_identifier_{}".format(ca)],
        outs = ["key_id_checked_{}.txt".format(ca)],
        cmd = """
set -euo pipefail
IFS= read -r actual < $(SRCS)
expected="{}"
if [ "$$actual" != "$$expected" ]; then
    printf 'CA {} key_id mismatch: expected a subjectKeyIdentifier of %s, but actual value is %s\\n' "$$actual" "$$expected" >&2
    exit 1
fi
: > $(OUTS)
""".format(
            ca_cfg["key_id"],
            ca,
        ),
        tags = ["manual"],
    )
    for (ca, ca_cfg) in CA_CONFIGS.items()
]

filegroup(
    name = "check_all_ca_key_ids",
    srcs = [
        ":check_key_id_{}".format(ca)
        for ca in CA_CONFIGS.keys()
    ],
    tags = ["manual"],
)
