#!/usr/bin/env bash
# Copyright lowRISC contributors (OpenTitan project).
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0

set -eou pipefail

SCRIPTS_SRC_DIR="${BASH_SOURCE%/*}"/scripts
source "${SCRIPTS_SRC_DIR}/global_vars.sh" # Must come first
source "${SCRIPTS_SRC_DIR}/utils_funcs.sh"

# Commands we support
KEYGEN_CMD=keygen
KEYEXPORT_CMD=export
SIGN_CMD=sign

# Default bool arg values
USE_SOFT_HSM=0
FORCE_MODE=0

# Common init: Perform operations common to all commands
# For a softHSM this sets up the slots as needed.
# For a hard HSM it ensures you have a valid HSMTOOL_MODULE
# NOTE: Hard HSM will likely need a bespoke initialise script to be called
# which is out of scope here.
function common_init {
  echo "Checking paths..."
  check_ot_root_valid ${OT_REPO} || exit $?

  if [[ ${USE_SOFT_HSM} -eq 1 ]] ;then
    echo "SoftHSM in use - setting up tools..."
    setup_softhsm2 ${OT_REPO} ${TOKEN_PATH} || exit $?

    echo "Creating soft HSM slot as required..."   
    check_create_slot_softhsm ${TOKEN} ${FORCE_MODE}
  fi

  # At this point HSMTOOL_MODULE must be defined and exist
  [[ ! -v HSMTOOL_MODULE ]] && echo "Error: HSMTOOL_MODULE env var MUST be defined in order to use an HSM!" >&2 && exit 1

  # Presumably it is always a valid path on the disk?
  [[ ! -f "${HSMTOOL_MODULE}" ]] && echo "Error: HSMTOOL_MODULE library cannot be found!" >&2 && exit 1

  # If softhsm conf does not exist then declare it as a blank string
  [[ ! -v SOFTHSM_CONF ]] && declare -g SOFTHSM_CONF=""

  return 0
}
saved_IFS="$IFS"
IFS=','
USAGE="

Usage:
$0 [--soft] [--sku <sku>] [--ot_repo <ot_repo_root>] [--presign_type <presign_type>]
    [--presign_tarball <optional_presign_tarball>] [--force]
    ${KEYGEN_CMD}|${KEYEXPORT_CMD}|${SIGN_CMD}

Options:
  --soft Use a soft HSM (default to hardware HSM)
  --sku sku for tests (OT_SKU, current OT_SKU=${OT_SKU:-'undefined'})
  --ot_repo OpenTitan repository root (OT_REPO, current OT_REPO=${OT_REPO:-'undefined'})
  --presign_type Presign type needed for signature outputs and optionally to auto-fetch git artefacts for signing, one of '${PRESIGN_TYPES[*]}'
  --presign_tarball Optional tarball containing presign artefacts for signing (default uses auto-fetch)
  --force Non-interactive mode

Commands:
  ${KEYGEN_CMD}: Generates keys in the HSM (and initialises HSM for the softhsm)
  ${KEYEXPORT_CMD}: Exports keys for the given SKU in preparation for the presign action
  ${SIGN_CMD}: Instructs HSM to generates signatures of presigned binaries and prepares the repository for postsign.
      - Supply --presign_type to specify presign signing bundle.
      - Optionally supply your own predownloaded tarball file or github artefact URL.

NOTE: If not using a Soft HSM then HSMTOOL_MODULE must be defined in your environment.
"
echo "$USAGE"
IFS="$saved_IFS"
set -e
POS_ARGS=()

while [[ $# -gt 0 ]]; do
    case $1 in
      --soft)
        USE_SOFT_HSM=1
        shift
        ;;
      --sku)
        OT_SKU="$2"
        shift
        shift
        ;;
      --ot_repo)
        OT_REPO=$2
        shift
        shift
        ;;
      --presign_type)
        PRESIGN_TYPE=$2
        shift
        shift
        ;;
      --presign_tarball)
        PRESIGN_TARBALL=$2
        shift
        shift
        ;;
      --force)
        FORCE_MODE=1
        shift
        ;;
      -*|--*)
        echo "Unknown option $1"
        exit 1
        ;;
      *)
       POS_ARGS+=("$1")
       shift
       ;;
   esac
done

set -- "${POS_ARGS[@]}"

if [ ${#POS_ARGS[@]} != 1 ]; then
    echo "Please supply a single command to run" >&2
    exit 1
fi

# Check arguments which are always needed
: ${OT_SKU?Error: SKU must be supplied via --sku or OT_SKU environment variable}
: ${OT_REPO?Error: OpenTitan repository root must be supplied via --ot_repo or OT_REPO environment variable}
OT_REPO=$(realpath "${OT_REPO}")


# Process command
case "${POS_ARGS[0]}" in
  ${KEYGEN_CMD})
    # Process key generation steps
    common_init

    echo "Generating HSM keys..."
    key_gen ${OT_REPO} ${TOKEN} ${SCRIPTDIR}/root/${KEYGEN_JSON} ${SOFTHSM_CONF} ${FORCE_MODE}

    echo
    echo "KEYS GENERATED SUCCESSFULLY FOR HSM SLOT '${TOKEN}'"
    echo
    echo "You can now optionally export keys."
    
    ;;
  ${KEYEXPORT_CMD})
    # Export keys
    common_init

    echo "Deducing key export destination folder..."
    resolve_keys_path ${OT_REPO} ${OT_SKU} "KEY_EXPORT_PATH" || exit $?
    
    echo "Exporting public keys..."
    key_export ${OT_REPO} ${TOKEN} ${SCRIPTDIR}/root/${EXPORT_PUBLIC_JSON} ${KEY_EXPORT_PATH} ${SOFTHSM_CONF}

    if [[ ${USE_SOFT_HSM} -eq 1 ]] ;then
      # In the case of a SoftHSM we also export private keys
      echo "HSM is a softhsm so additionally exporting private keys..."
      key_export ${OT_REPO} ${TOKEN} ${SCRIPTDIR}/root/${EXPORT_PRIVATE_JSON} ${KEY_EXPORT_PATH} ${SOFTHSM_CONF}
    fi
    echo
    echo "YOUR KEYS ARE EXPORTED TO ${KEY_EXPORT_PATH}"
    echo
    echo "You can now optionally push new keys to the repository and run the presign action. To do this:
'git checkout -b <new_branch_name>' (Optionally - your current branch is $(git branch --show-current))
'git add $(realpath --relative-to=$(pwd) ${KEY_EXPORT_PATH})'
'git commit -m \"<your_message>\"'
'git push origin <your_branch_name>'

Then ensure to run the presign action against THE BRANCH YOU PUSHED."
    ;;
  ${SIGN_CMD})
    # Sign binaries to generate signatures
    # This command requires existing arguments so check them first.
    [[ ! -v PRESIGN_TYPE ]] && echo "Error: --presign_type must be supplied for sign command" >&2 && exit 1
    
    [[ -n "${PRESIGN_TYPE}" ]] && [[ ! " ${PRESIGN_TYPES[@]} " =~ " ${PRESIGN_TYPE} " ]] \
      && echo "Error: Invalid presign type '${PRESIGN_TYPE}', must be one of '${PRESIGN_TYPES[@]}'" >&2 && exit 1

    # Note if tarball supplied we'll use this, otherwise we fetch the artefacts from git. @ref extensions.bzl::_ARCHIVES
    common_init

    if [[ -v PRESIGN_TARBALL && ! -z ${PRESIGN_TARBALL} ]]; then
      echo "Artefacts will be sourced from ${PRESIGN_TARBALL} for ${PRESIGN_TYPE} signing..."
      extract_presign_tarball ${PRESIGN_TARBALL} "SIG_JSON_CONFIG" || exit $?
    else
      echo "No presign tarball supplied, will fetch artefacts from git for ${PRESIGN_TYPE} signing..." 
      fetch_presign_artefacts ${OT_REPO} ${PRESIGN_TYPE} ${OT_SKU} "SIG_JSON_CONFIG" || exit $?
    fi

    echo "Archive obtained, performing signing of presigned binaries..."
    sign_and_copy_sigs ${OT_REPO} ${TOKEN} ${SIG_JSON_CONFIG} ${SIGS_PATHS}/${PRESIGN_TYPE} ${SOFTHSM_CONF}

    echo
    echo "SIGNATURES WRITTEN TO ${SIGS_PATHS}/${PRESIGN_TYPE}"
    echo
    echo "You can now optionally push the signatures to the repository and run the postsign action. To do this:
'git checkout -b <new_branch_name>' (Optionally - your current branch is $(git branch --show-current))
'git add --force $(realpath --relative-to=$(pwd) ${SIGS_PATHS})'
'git commit -m \"<your_message>\"'
'git push origin <your_branch_name>'

Then ensure to run the postsign action against THE BRANCH YOU PUSHED.
NOTE: If you have multiple presign binary targets, generate signatures for all of them and THEN run the git steps."
    ;;
  *)
    echo "Error: invalid command ${POS_ARGS[0]}" >&2
    exit 1
    ;;
esac
exit 0
