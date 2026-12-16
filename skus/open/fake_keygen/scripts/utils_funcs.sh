#!/usr/bin/env bash
# Copyright lowRISC contributors (OpenTitan project).
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0

# Helper functions for the main script to perform the required operations.

# prompt_or_force: prompt for "yes" response unless force default
# @param force if set to 1, else prompt
# @param Prompt string
# @return 0 for "yes", -1 for "no"
function prompt_or_force {
  local force=$1
  local prompt_str=$2

  [[ $force -eq 1 ]] && return 0

  echo ""
  echo ""
  read -p "${prompt_str}? (y/n): " -n 1 -r resp_var
  echo
  [[ $resp_var =~ ^[Yy]$ ]] && return 0

  return -1
}


# check_for_files: returns number of files matching pattern
# @param Folder to search
# @param Filematch pattern
# @return number of files or -1 for error
function check_for_files {
  local folder=$1
  local pattern=$2

  [[ ! -d "${folder}" ]] && echo "Error: Search folder ${folder} does not exist" && return -1

  shopt -s nullglob

  # Store matching files in an array
  local files_match=( ${folder}/${pattern} )

  local matchnum=${#files_match[@]}

  shopt -u nullglob  
  return matchnum
}


# check_ot_root_valid: Check for opentitan root seeming to be a bazel repo
# @param the path to the OpenTitan repository root
# @return 0 if successful, -1 if ot_root not valid
function check_ot_root_valid {
  local ot_root=$(realpath $1)

  if [ ! -f "${ot_root}/${BAZEL}" ]; then
    echo "${ot_root} does not appear to be a valid bazel repository root. Please check the path and try again." >&2
    return -1
  fi
  return 0
}


# Setup softhsm2: Create softhsm library, config file & token folder if needed
# NOTE: SOFTHSM_CONF and SOFTHSM_UTIL must be defined already!
# HSMTOOL_MODULE will be defined here
# @param the path to the OpenTitan repository root
# @param the path to the desired token folder
# @return 0 if successful, 1 if generated targets are not valid
function setup_softhsm2 {
  local ot_root=$(realpath $1)
  local token_root=$(realpath $2)
  
  [[ -v HSMTOOL_MODULE ]] && echo && echo "WARNING: HSMTOOL_MODULE is being overwritten to the softhsm library" && echo

  # softhsm2 library which will be created is set up here
  declare -g HSMTOOL_MODULE=${TEMP_DIR}/${SOFTHSM_LIB}

  # softhsm2 conf which will be created is set up here
  declare -g SOFTHSM_CONF=${TEMP_DIR}/${SOFTHSM_CONF_NAME}

  # Attempt to make the token folder if needed - do this first before trying anything else
  mkdir -p ${token_root}
  [ ! -d "${token_root}" ] && echo "Error: could not create HSM token folder" >&2 && return -1

  echo "Building softhsm2 and collating targets..."
  ${ot_root}/${BAZEL} build @softhsm2//:softhsm2
  local softhsm_targets
  readarray -t softhsm_targets < <(${ot_root}/${BAZEL} cquery @softhsm2//:softhsm2 --output="files")
  
  for f in "${softhsm_targets[@]}"; do
    local fullpath
    local destpath
    if [[ ${f} == *"libsofthsm2.so" ]]; then
      destpath=${HSMTOOL_MODULE}
    elif [[ ${f} == *"softhsm2-util" ]]; then
      destpath=${SOFTHSM_UTIL}
    else
      continue
    fi
    
    fullpath=${ot_root}/${f}
    echo "Copying ${fullpath} to temp folder..."
    cp ${fullpath} ${destpath}
  done

  [ ! -f "${HSMTOOL_MODULE}" ] && echo "Error: could not create softhsm2 library" >&2 && return -1
  [ ! -f "${SOFTHSM_UTIL}" ] && echo "Error: could not create softhsm2 utility" >&2 && return 1
  
  echo "Creating softhsm2 configuration file..."
  cat >${SOFTHSM_CONF} <<EOF
  # Temporary SoftHSM v2 Configuration file
  directories.tokendir = ${token_root}
  objectstore.backend = file
  log.level = WARNING
  slots.removable = false
  slots.mechanisms = ALL
  library.reset_on_fork = true
EOF

  [ ! -f "${SOFTHSM_CONF}" ] && echo "Error: could not create softhsm2 configuration file" >&2 && return -1
  return 0
}


# check_create_slot: Check if the soft HSM token folder actually contains the token we want.
# If not, we'll create the slot.
# NOTE: SOFTHSM_UTIL, SOFTHSM_CONF, HSMTOOL_MODULE must have been setup already!
# @param token we want
function check_create_slot_softhsm {
  local token=$1
  local force=$2
  
  if SOFTHSM2_CONF=${SOFTHSM_CONF} ${SOFTHSM_UTIL} --show-slots --module ${HSMTOOL_MODULE} | grep -qP "Label:\s+${token}"; then
    echo "Token '${token}' already exists in the (soft) HSM"
    return 0
  fi

  # Else we need to create it...
  if ! prompt_or_force $force "Token ${token} does not exist in a soft HSM slot - go ahead and create it"; then
    echo "Cancelling the token creation process"
    return 1
  fi

  echo "Creating ${token} token in the (soft) HSM in first available virtual slot..."  
  SOFTHSM2_CONF=${SOFTHSM_CONF} ${SOFTHSM_UTIL} --module ${HSMTOOL_MODULE} --label ${token} --so-pin ${SO_PIN} --pin ${PIN} --init-token --free
  return 0
}


# key_gen: Generate key objects in the HSM
# NOTE: HSMTOOL_MODULE must have been setup already!
# @param the path to the opentitan repository root (must exist!)
# @param existing token in the HSM
# @param JSON file to be executed to generate keys
# @param SOFTHSM_CONF for a softhsm else blank string
# @param 1 if force behaviour is set
# @return 0 if successful, 1 on keys potentially already existing, -1 on error
function key_gen {
  local ot_dir=$(realpath $1)
  local token=$2
  local exec_json=$(realpath $3)
  local softhsm_conf=$4
  local force=$5

  local currdir=$(pwd)

  local softhsm_conf_string=

  [[ ! -z "${softhsm_conf}" ]] && softhsm_conf_string="SOFTHSM2_CONF=${softhsm_conf}"

  # First check if any objects already exist, if so prompt user to not generate new keys
  local num_objects=$(env -S ${softhsm_conf_string} ${ot_dir}/${BAZEL} run //sw/host/hsmtool:hsmtool -- \
    --module=${HSMTOOL_MODULE} --token=${token} --user=${HSMUSER} --pin=${PIN} object list | grep -c "CKA_LABEL")
  
  if [[ "$num_objects" -gt 0 ]]; then
    if ! prompt_or_force $force "Objects already exist in the HSM for token '${token}'.
Creating additional key objects with the same label is not recommended.
Depending on your HSM, this operation may fail - but it may succeed and lead to ambiguity.
If there is any doubt whether these keys already exist in the HSM, recommended to abort this process.

Continue with the key generation process"; then
      echo "KeyGen cancelled by user"
      return 0
    fi
  fi

  [[ ! -f "${exec_json}" ]] && \
      echo "Error: could not find required keygen config: ${exec_json}" >&2 && return -1

  echo "Generating keys..."
  env -S ${softhsm_conf_string} ${ot_dir}/${BAZEL} run //sw/host/hsmtool:hsmtool -- \
    --module=${HSMTOOL_MODULE} --token=${token} --user=${HSMUSER} --pin=${PIN} exec ${exec_json}

  # Check number of objects is more than it was
  local updated_num_objects=$(env -S ${softhsm_conf_string} ${ot_dir}/${BAZEL} run //sw/host/hsmtool:hsmtool -- \
    --module=${HSMTOOL_MODULE} --token=${token} --user=${HSMUSER} --pin=${PIN} object list | grep -c "CKA_LABEL")

  [[ ! ${updated_num_objects} -gt ${num_objects} ]] && echo "Error: New objects in HSM have not been created successfully" && return -1

  return 0
}


# key_export: Exported generated key objects from the HSM
# NOTE: HSMTOOL_MODULE must have been setup already!
# @param the path to the opentitan repository root (must exist!)
# @param existing token in the HSM
# @param JSON file to be executed to generate keys
# @param the path to the folder where we want to export the keys (created if not exist)#
# @param SOFTHSM_CONF for a softhsm else blank string
# @return 0 if successful, 1 on no keys, -1 on error
function key_export {
  local ot_dir=$(realpath $1)
  local token=$2
  local exec_json=$(realpath $3)
  local export_dir=$4  
  local softhsm_conf=$5

  local currdir=$(pwd)
  local softhsm_conf_string=

  [[ ! -z "${softhsm_conf}" ]] && softhsm_conf_string="SOFTHSM2_CONF=${softhsm_conf}"

  # First check if any objects already exist, if none we cannot export
  local num_objects=$(env -S ${softhsm_conf_string} ${ot_dir}/${BAZEL} run //sw/host/hsmtool:hsmtool -- \
    --module=${HSMTOOL_MODULE} --token=${token} --user=${HSMUSER} --pin=${PIN} object list | grep -c "CKA_LABEL")

  [[ "$num_objects" -eq 0 ]] && echo "Cannot export keys, no ojects found in HSM for token '${token}'" && return 1

  # Attempt to make the export folder
  # (if possible and not exists) and then check the export folder exists and the JSON file exists
  mkdir -p "${export_dir}"
  [[ ! -d "${export_dir}" ]] && echo "Error: could not find or create export folder: ${export_dir}" >&2 && return -1

  echo "Made export dir"
  [[ ! -f "${exec_json}" ]] && \
    echo "Error: could not find required config: ${exec_json}" >&2 && return -1
  
  cd ${export_dir}

  local num_files_before=$(find . -maxdepth 1 -type f | wc -l)

  echo "Running key export command..."
  env -S ${softhsm_conf_string} ${ot_dir}/${BAZEL} run --run_under="cd $(pwd) &&" //sw/host/hsmtool:hsmtool -- \
    --module=${HSMTOOL_MODULE} --token=${token} --user=${HSMUSER} --pin=${PIN} exec ${exec_json}

  local num_files_after=$(find . -maxdepth 1 -type f | wc -l)

  [[ ${num_files_before} -eq ${num_files_after} ]] && echo && echo &&
    echo "NOTE: Exported key files have all replaced existing exported keys in the folder" && echo

  cd ${currdir}
  return 0
}


# resolve_keys_path: Lookup the keys output folder from the EXT_EARLGREY_SKUS[] dict
# NOTE: SOFTHSM_CONF, HSMTOOL_MODULE must have been setup already!
# @param the path to the opentitan repository root (must exist!)
# @param SKU in use
# @param the name of the global environment variable to create to hold the resolved output path
# @return 0 if successful, -1 on folders not found
# On success
function resolve_keys_path {
  local ot_dir=$1
  local ot_sku=$2
  local path_name_out_var=$3
  local currdir=$(pwd)

  # Prepare the bazel command
  local repo_rootdir=$(git rev-parse --show-toplevel)
  local override_module_arg="ot_provisioning_exts=${repo_rootdir}"

  # Switch to where the BUILD file actually is after verifying it exists
  [[ ! -f ${SCRIPTDIR}/scripts/BUILD ]] &&
    echo "Error: Needed bazel BUILD file missing, the codebase is corrupt" && exit -1

  cd ${SCRIPTDIR}/scripts
  
  # The path to the BUILD file in this repo relative to the git root
  local repo_rel_path=$(git rev-parse --show-prefix)

  cd ${currdir}

  # As above minus the first part (probably "skus/"), to be relative to @provisioning_ext
  local prov_ext_rel_path_with_trailing_sep="${repo_rel_path#*/}"
  local prov_ext_rel_path="${prov_ext_rel_path_with_trailing_sep%/}"

  # And the first part itself
  local skus_path_part="${repo_rel_path[0]%%/*}"

  # The bazel target and flag args
  local bazel_target="@${PROVISIONING_EXTS_REPO}//${prov_ext_rel_path}:keyfile_targets"
  local bazel_sku_flag="--@${PROVISIONING_EXTS_REPO}//${prov_ext_rel_path}:ot_sku=${ot_sku}"

  # Run the bazel command to get a list of keyset targets
  local keyset_targets

  readarray -t keyset_targets < <(${ot_dir}/${BAZEL} cquery --override_module=${override_module_arg} \
    ${bazel_sku_flag} \
    ${bazel_target} \
    --output="files")
  
  # Make sure there were actually some targets otherwise it's an error
  [[ ${#keyset_targets[@]} -eq 0 ]] && echo "Error: could not derive any keysets for SKU ${ot_sku}" >&2 && return -1

  # We only need one path from the list as they are assumed to be in the same folder.
  # They should be either in the opentitan repo, or in some external repo.
  # If the external repo isn't this one then we cannot proceed as we don't know the original location (or likely
  # cannot access it) so check.
  local first_entry="${keyset_targets[0]}"
  local first_component="${first_entry%%/*}"

  local target_folder

  if [[ "${first_component}" == "external" ]]; then
    echo "Target key folder detected as SKUS repo..."

    # Now check for THIS repo otherwise we cannot proceed
    local rest_of_path="${first_entry#*/}"

    [[ ! "${rest_of_path%%/*}" =~ provisioning_exts ]] && \
      echo "Error: Cannot generate keys to external repo ${rest_of_path} as source unknown" >&2 && return -1

    # Figure out the absolute path
    target_folder=$(realpath "${repo_rootdir}"/"${skus_path_part}"/"${rest_of_path#*/}")
  else
    echo "Target key folder detected as opentitan repo..."

    # Absolute path is entire path combined with ot_root
    target_folder=$(realpath "${ot_dir}"/"${keyset_targets[0]}")
  fi  

  # Finally, we need the folder not a specific key
  target_folder=$(dirname "${target_folder}")
  echo "Target key folder set to ${target_folder}"

  declare -g "${path_name_out_var}"=${target_folder}
  return 0
}


# fetch_presign_artefacts: Retrieves the presign artefacts from git archives and copies to
# a temporary folder for signing.
# @param ot_dir OpenTitan repository root (must exist!)
# @param presign type (must match a bazel presign target and signature output folder, must have already been checked)
# @param SKU in use (used to find the correct JSON config file in the presign artefact)
# @param the name of the global environment variable to write extracted JSON file into
function fetch_presign_artefacts {
  local ot_dir=$1
  local presign_type=$2
  local ot_sku=$3
  local path_name_out_var=$4

  # Prepare for bazel commands
  local repo_rootdir=$(git rev-parse --show-toplevel)
  local override_module_arg="ot_provisioning_exts=${repo_rootdir}"
  local bazel_target="@${PROVISIONING_EXTS_EXTRA_REPO}//presign_${presign_type}:presigned"

  # First work out where bazel will put everything
  echo "Determine bazel download root..."
  bazel_base_root=$( ${ot_dir}/${BAZEL} info --override_module=${override_module_arg} output_base )
  [[ $? -ne 0 || -z "${bazel_base_root}" ]] && echo "Error: could not find bazel base root" >&2 && return -1

  # Now run the command to fetch the relevant artefact
  echo "Fetching presign artefact for ${presign_type}..."

  if ! ${ot_dir}/${BAZEL} fetch --override_module=${override_module_arg} ${bazel_target}; then
    echo "Error: could not fetch presign artefact for ${presign_type}" >&2
    return -1
  fi

  # If that worked, figure out what files we have and copy them to a temporary folder for signing
  echo "Obtaining presign binary list..."
  readarray -t presign_files < <(${ot_dir}/${BAZEL} cquery --override_module=${override_module_arg} \
    ${bazel_target} \
    --output="files")
  
  [[ ${#presign_files[@]} -eq 0 ]] && echo "Error: could not find any presign artefacts for ${presign_type}" >&2 && return -1

  # Make a temp folder for it
  arch_temp=${TEMP_DIR}/${presign_type}
  mkdir -p ${arch_temp}

  for f in "${presign_files[@]}"; do
    local fullpath=${bazel_base_root}/${f}
    [[ ! -f "${fullpath}" ]] && echo "Error: could not find presign artefact ${fullpath}" >&2 && return -1
    cp ${fullpath} ${arch_temp}/
  done

  # We also need to find the JSON file in the presign artefact, so we can use it for signing
  # This won't be a target in the rule since the rule only targets the presigned binaries
  # Get path of one of the presign files (there was at least 1 of them)

  echo "Finding HSMTool JSON config to use..."
  local presign_file=${bazel_base_root}/${presign_files[0]}
  local presign_files_dir=$(dirname ${presign_file})

  [[ ! -d "${presign_files_dir}" ]] && echo "Error: could not find presign artefact folder ${presign_files_dir}" >&2 && return -1
  # Find all JSON files in the resulting presign artefact folder
  readarray -d $'\0' json_files < <(find ${presign_files_dir}/ -name "*.json" -print0)

  [[ ${#json_files[@]} -eq 0 ]] && echo "Error: Cannot find a JSON config in the artefact bundle" >&2 && return -1
  
  # If for some strange reason there are more than one JSON then try and find one with the ot_sku in its name, else
  # give up in error.

  local found_json=  
  if [[ ${#json_files[@]} -gt 1 ]]; then
    for f in "${json_files[@]}"; do
      if [[ "${f}" =~ ${ot_sku} ]]; then
        found_json=${f}
        break
      fi
    done
  else
    found_json=${json_files[0]}
  fi

  [[ -z "${found_json}" ]] && echo "Error: Found multiple JSON configs in the artefact bundle" \
      " and unable to match on the SKU, so cannot continue" >&2 && return -1

  # We can now copy the JSON file to the temp folder as well
  cp ${found_json} ${arch_temp}/

  # Set the output to the found JSON file
  declare -g "${path_name_out_var}"=${found_json}

  echo "Presign artefacts for ${presign_type} copied to temp folder ok"
  echo "Provisioning JSON config sourced from ${found_json}"
  return 0
}


# extract_presign_tarball: Retrieves the presign artefacts directly from a tarball either
# on disk or download from a URL and copy to a temporary folder for signing.
# @param Desired artefact (must match a bazel presign target)
# @param the name of the global environment variable to write extracted JSON file into
function extract_presign_tarball {
  local tarball=$1
  local path_name_out_var=$2

  local tarball_filepart=${tarball##*/}
  tarball_temp=${TEMP_DIR}/${tarball_filepart%.*}
  mkdir -p ${tarball_temp}
  
  # Does it look like a URL?
  if [[ "$tarball" =~ ^[a-zA-Z]+:// ]]; then
    echo "Supplied tarball appears to be a URL link, downloading..."
    
    if ! wget -O ${tarball_temp}/${tarball_filepart} ${tarball}; then
      echo "Download of '${tarball}' failed!" && return -1
    fi

    echo "Downloaded '${tarball}' ok"
    echo "Extracting tarball..."
    tar -xf ${tarball_temp}/${tarball_filepart} -C ${tarball_temp}
  else
    echo "Supplied tarball appears to be a file, checking..."
    [ ! -f "${tarball}" ] && echo "Error: '${tarball}' not found, please check download location" >&2 && return -1

    echo "Extracting tarball..."
    tar -xf ${tarball} -C ${tarball_temp}
  fi

  # Find JSON file in the extracted tarball
  # We expect precisely one of these
  readarray -d $'\0' json_files < <(find ${tarball_temp} -name "*.json" -print0)

  [[ ${#json_files[@]} -eq 0 ]] && echo "Error: '${tarball}' does not contain a JSON config" >&2 && return -1
  [[ ${#json_files[@]} -gt 1 ]] && echo "Error: Expected only one JSON config in ${tarball}" >&2 && return -1

  # Set output
  declare -g "${path_name_out_var}"=${json_files[0]}
  return 0
}


# sign_and_copy_sigs: Generate the signatures for the presign binaries and copy them to
# the desired output folder.
# NOTE: HSMTOOL_MODULE must have been setup already!
# @param the path to the opentitan repository root (must exist!)
# @param existing token in the soft HSM
# @param the JSON configuration file to use for signing (will be used to derive binaries folder)
# @param the path to the folder where we want to copy the signatures
# @param SOFTHSM_CONF for a softhsm else blank string
# @return 0 if successful, -1 on folders not found
function sign_and_copy_sigs {
  local ot_dir=$(realpath $1)
  local token=$2
  local exec_json=$(realpath $3)
  local sig_dir=$4  
  local softhsm_conf=$5  

  local currdir=$(pwd)

  [[ ! -z "${softhsm_conf}" ]] && softhsm_conf_string="SOFTHSM2_CONF=${softhsm_conf}"

  # Ensure the target signature folder exists, because it must already contain bazel files
  [ ! -d "${sig_dir}" ] && echo "Error: could not find desired signature folder: ${sig_dir}" >&2 && return -1

  echo "Signatures will be copied to ${sig_dir} after generation. Any duplicates will be overwritten"

  # Ensure the json config file exists, and if so derive it's path
  [ ! -f "${exec_json}" ] && echo "Error: could not find required config: ${exec_json}" >&2 && return -1

  local presign_dir=$(dirname ${exec_json})
  local json_file_only="${exec_json##*/}"

  cd ${presign_dir}

  echo "Attempting to generate signatures, all presign binaries must already exist..."

  # For some reason, hsmtool seems to lose the path when running under bazel and so we force
  # it to choose the current path with --run_under.
  # This would seem to be a fault with hsmtool.
  env -S ${softhsm_conf_string} ${ot_dir}/${BAZEL} run --run_under="cd $(pwd) &&" //sw/host/hsmtool:hsmtool -- \
    --module=${HSMTOOL_MODULE} --token=${token} --user=${HSMUSER} --pin=${PIN} exec ${json_file_only}

  # Check for at least *some* signature files, if none exist then we have a problem
  local num_sigs=$(ls *_sig 2>/dev/null | wc -l)

  cd ${currdir}

  if [ "$num_sigs" -eq 0 ]; then
    echo "Error: no signature files generated for ${json_file_only}" >&2
    return -1
  fi

  echo "Copying signature files to ${sig_dir}..."
  cp ${presign_dir}/*_sig ${sig_dir}/

  return 0
}
