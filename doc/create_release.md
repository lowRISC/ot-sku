<!--
# Copyright lowRISC contributors (OpenTitan project).
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0
-->

# Creating a release

Creating a release of the provisioning and ROM_EXT artifacts is a multi-step process, most of which is automated using Github Actions.
This document covers the user-facing part of the release flow.
See also the [Developer documentation](create_release_dev.md) for guidance on maintaining & developing this workflow.

## Prerequisites
Before running through the release processes described here you should already [have added a SKU](./creating_a_new_sku.md). You also require suitable keys to perform the offline signing process, which would need to be generated and exported (likely ahead of the initial release). For testing purposes a softHSM can be used to generate fake keys and for these the private and public part can be exported. For real, production keysets a hard HSM will keep the private parts secret and so only the public parts can be exported. Key generation and exporting is described [here](../skus/open/keygen_templates/README.md).

## Step 1: Create pre-signing release artifacts

This step consists of building the pre-signing artifacts.
This step is completely automated using Github Actions.

Select the `Create a pre-sign release` workflow in the `Actions` tab of the repository.
  ![Image of Github UI showing the Actions page](presign_release_workflow_actions.png).  

Click on the `Run workflow` button to open the form:  

![Image of Github UI showing the workflow parameters](presign_release_workflow_form.png)

Firstly choose the desired branch in the `Use workflow from` dropdown.  
**IMPORTANT:** Select the branch you pushed with exported keys (if applicable).  

You must now ensure you choose your SKU from the `SKU to release` dropdown. All available SKUs are listed including test SKUs, so choose carefully.

Now complete the remaining fields as follows:  
  - **Git Release Tag:** will be used to tag the release of the pre-signing artifacts (the final release uses a different tag).
    - Apply appropriate naming semantics, such as all upper case.
  - **Name of Branch to Create:** You will need this for the signing step, so choose a new branch.
  - **Artefact checkboxes:** Choose selection (recommend leave both checked)
  - **Opentitan Repository to checkout:** and **Git branch or commit hash to checkout**
    - The default choice is `lowRISC/opentitan` and `earlgrey_1.0.0`.
    
Finally, click on `Run workflow` to start the workflow process on a git runner.  
If the workflow runs successfully, a release will be created with the pre-signing artifacts:  
  ![Image of Github UI showing the release artifacts](presign_release_assets.png)
 - Note the name of the chosen SKU is embedded in the filename of the generated artefact tarballs.

## Step 2: signing the artifacts

Signing the artifacts is a manual step that typically occurs in an offline environment.
The `presign_perso_<sku>.tar.xz` and `presign_rom_ext_<sku>.tar.xz` archives provided by the release contain the digests and relevant `hsmtool` instructions to execute.

**Important Note:** On completion you must ensure signature files are copied to subfolders in `skus/open/signatures/perso` and (optionally) `skus/open/signatures/rom_ext` whereby **the subfolder name matches the name of your chosen sku** and note **the subfolder name is case-sensitive**. This is because the system will automatically pick up the signature files from the subfolder for your SKU, if you do not copy files correctly then the post-sign step will fail.

To proceed, first checkout the git branch that was created from the pre-sign action (this is the branch specified in the *Name of Branch to Create* field):

```
   git fetch  
   git checkout <prerelease_branch_created>
```

You must now manually sign binaries and the flow to do this typically looks like this:
```bash
# Setup the SKU that you are making a release for
# IMPORTANT: Ensure this matches your SKU exactly and note this IS case sensitive!
export OT_SKU=ot01
export OT_SKU_PATH=/path/to/your/ot-sku  # Your ot-sku repository
export HSMTOOL=/path/to/your/hsmtool

# Setup your hsmtool environment to use either SoftHSM or a real HSM.
# Download presign_perso_$OT_SKU.tar.xz and presign_rom_ext_$OT_SKU.tar.xz from the pre-signing release created in step (1) and verify their hashes.
# When you are happy with the contents and have prepared your environment, extract the archives:
mkdir presign_perso presign_rom_ext
tar -xvf presign_perso_${OT_SKU}.tar.xz -C presign_perso
tar -xvf presign_rom_ext_${OT_SKU}.tar.xz -C presign_rom_ext

# Ensure that the expected signature files are present, and then execute the signing.
pushd presign_perso
$HSMTOOL $HSMTOOL_CUSTOM_ARG exec provisioning_${OT_SKU}.json
popd
pushd presign_rom_ext
$HSMTOOL $HSMTOOL_CUSTOM_ARG exec rom_ext_${OT_SKU}.json
popd

# Checkout the release branch of ot-sku repository.
# If you are checking out a new branch use `git checkout -b <branch>` instead

git fetch  # Not needed for a new branch
git checkout <release branch>

# Make new subfolders for your SKU, if applicable
mkdir -p ${OT_SKU_PATH}/skus/open/signatures/perso/${OT_SKU}
mkdir -p ${OT_SKU_PATH}/skus/open/signatures/rom_ext/${OT_SKU}

# Copy the signatures to the repository.
cp presign_perso/*_sig ${OT_SKU_PATH}/skus/open/signatures/perso/${OT_SKU}
cp presign_rom_ext/*_sig ${OT_SKU_PATH}/skus/open/signatures/rom_ext/${OT_SKU}

# Prepare the signing artifacts. First, stage the signature files.
# These are protected by `.gitignore` to avoid unintentionally committing signatures, so you must manually add them with `--force`.
# Make sure you check that the files staged for commit are correct!
git add --force ${OT_SKU_PATH}/skus/open/signatures/*
# Add a signing ceremony log under e.g. `logs/20XX-XX-XX.md`
git add <log file>
# Commit the signing artifacts
git commit -vs

# Push the signature to the release branch (e.g. via a PR).
git push <remote>
```
At the end of this step, the release branch must contain the correct signatures in the `skus/open/signatures/perso/<sku>` and/or `skus/open/signatures/rom_ext/<sku>` directories.  For example, for a SKU called `My_Fake_SKU` these would be:
 - `skus/open/signatures/perso/My_Fake_SKU`
 - `skus/open/signatures/rom_ext/My_Fake_SKU`

## Step 3: Create the post-signing release artifacts

This step consists of building the final artifacts and releasing them.
It is completely automated using Github Actions.

Select the `Create a post-sign release` workflow in the `Actions` tab of the repository.
  ![Image of Github UI showing the Actions page](postsign_release_workflow_actions.png)

Click on the `Run workflow` button to open the form:  

![Image of Github UI showing the workflow parameters](postsign_release_workflow_form.png)

Firstly choose the desired branch in the `Use workflow from` dropdown.  
**IMPORTANT:** Select the branch you pushed after generating signatures.

Now complete the remaining fields as follows:  
  - **GitHub release tag of the pre-sign release:** This MUST match the tag created in the `Create pre-sign release` action
  - **GitHub Release Tag:** will be used to tag this final release of the artifacts (must be different from the pre-sign tag!).
    - Follow any release naming conventions e.g all upper-case
  - **Name of Branch to Create (optional):** Choose the new release branch as necessary
    > ⚠️ If you are doing a real release, make sure that this branch is covered by the **branch protection rules**.
    > It is suggested to make your branch name start with `release_` and to protect all such branches.

Finally, click on `Run workflow` to start the workflow process on a git runner.  
If the workflow runs successfully, the final release will be created with the post-sign artifacts
  
- If the workflow runs successfully, a release will be created with the final artifacts.
  ![Image of Github UI showing the release artifacts](postsign_release_assets.png)

 - Note that the `perso` and `rom_ext` assets have the name of the SKU embedded into their filenames.
## Troubleshooting

If you run into Bazel errors in the Github Actions that are responsible creating for the releases, it is advised to check the following:
1. Check that the `ot-sku` repository has not fallen out of sync with changes to the OpenTitan branch you are creating a release for.
   Ideally, these should stay the same - but it may be possible that upstream changes have caused these to become out of sync.
2. Ensure that the SKU configuration within this `ot-sku` repository is set up correctly.

For errors related to GitHub, see the [developer documentation](create_release_dev.md) - you may need to ensure that the required Github token is set up correctly and has not expired.

If the name of your SKU was not found in the presign workflow drop-down then this could also be caused by a Github token issue as these names are generated automatically. See [developer documentation](create_release_dev.md) for more details.
