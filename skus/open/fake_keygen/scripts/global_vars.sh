#!/usr/bin/env bash
# Copyright lowRISC contributors (OpenTitan project).
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0

# Common variables needed in the main script and utility functions.

# Path of the main script
SCRIPTDIR=$(dirname $(realpath $0))

CURRDIR=$(pwd)

: ${TOKEN:=temp}
: ${PIN:=123456}
: ${HSMUSER:=user}
: ${SO_PIN:=officer_pin}
: ${TOKEN_PATH:=${SCRIPTDIR}/data}

# The following are the expected presign types that can be used in the presign tarball
declare -a PRESIGN_TYPES=(perso rom_ext)

# Relative path to signature destinations
: ${SIGS_PATHS:=${SCRIPTDIR}/../signatures}

BAZEL=./bazelisk.sh
TEMP_DIR=`mktemp -d`

# Configs for HSMTool
KEYGEN_JSON=keygen.json5
EXPORT_PRIVATE_JSON=export.json5
EXPORT_PUBLIC_JSON=export_public.json5
PROVISIONING_EXTS_REPO=provisioning_exts
PROVISIONING_EXTS_EXTRA_REPO=provisioning_exts_extra

[[ ! "${TEMP_DIR}" || ! -d "${TEMP_DIR}" ]] && {echo "Error: could not create temp directory" >&2 && exit 1}

# Remove temp on exit
trap "rm -rf ${TEMP_DIR}" EXIT

# Library for softhsm
SOFTHSM_LIB=libsofthsm2.so

# softhsm2 configuration file which will be created (for soft HSM)
SOFTHSM_CONF_NAME=softhsm2.conf

# softhsm2-util which will be created (for soft HSM)
SOFTHSM_UTIL=${TEMP_DIR}/softhsm2-util
