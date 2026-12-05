<!--
# Copyright lowRISC contributors (OpenTitan project).
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0
-->

# Creating a release

Creating a release of the provisioning and ROM_EXT artifacts is a multi-step process, most of which is automated using Github Actions.
This document covers the user-facing part of the release flow which is accomplished using the [HSM Key and Signature Tool Helper](../skus/open/fake_keygen/key_sig_tool.md).  
See also the [Developer documentation](create_release_dev.md) for guidance on maintaining & developing this workflow.

## Setup
For testing, a softHSM can be used and this is automatically setup as part of the release process.  
If you are using a hard HSM you must run a bespoke setup program in order to log in to the HSM (with a passkey, smartcard or similar) and permit PKCS#11 access to the HSM. You will also require a suitable PKCS#11 library for the HSM, so the helper tool can use it.  

HSM setup is required before any operation which needs the HSM (i.e generating or exporting keys, or signing).  

Further steps involve obtaining needed repositories locally, as follows.  
Clone and checkout a suitable version of the opentitan repository to your disk, e.g:
```
git clone -b earlgrey_1.0.0 https://github.com/lowRISC/opentitan.git
```
*This path must be accessible to the ot-sku repository*.  

Checkout a suitable branch of *this* repository:
```
git checkout <release_branch_name>
```
You are now ready to run tools and github actions.  

## Step 1: Generating Keys (Optional)
You may need to generate new keys within your HSM - this is likely to happen infrequently, must be done ahead of the first release.  To generate keys:  

cd to the root of this repository (e.g `cd ~\ot-sku`).

Run:  
```
skus\open\fake_keygen\hsm_key_sig_tool.sh
    --sku <sku>
    --ot_repo <ot_repo_root>
    [--soft]
    [--force]
    keygen
```
Where:
`<sku>` is the SKU code to use, e.g `ot01`  
`<ot_repo_root>` is the absolute path to a the `opentitan` repository checked out above.  
`--soft` OPTIONAL flag indicates you are using the test SoftHSM
`--force` OPTIONAL flag to run in non-interactive mode (not recommended)

**Example usage:**
```
skus\open\fake_keygen\hsm_key_sig_tool.sh --sku ot01 \
    --ot_repo ~/opentitan keygen
```

The tool will create an HSM slot (soft HSM only) and generate new key objects.

## Step 2: Exporting Keys (Optional)
This step is required following generation of keys, and whenever the exported keys in the repository are or may be out of date.  
In general the HSM is the "single source of truth" of all key material and so if in any doubt, export your public keys.  (For the softHSM private keys are also exported for test purposes).

cd to the root of this repository (e.g `cd ~\ot-sku`).

Run:  
```
skus\open\fake_keygen\hsm_key_sig_tool.sh
    --sku <sku>
    --ot_repo <ot_repo_root>
    [--soft]
    [--force]
    export
```
Where:
- `<sku>` is the SKU code to use, e.g `ot01`  
- `<ot_repo_root>` is the absolute path to a the `opentitan` repository checked out above.  
- `--soft` OPTIONAL flag indicates you are using the test SoftHSM  
- `--force` OPTIONAL flag to run in non-interactive mode (not recommended)

**Example usage:**
```
skus\open\fake_keygen\hsm_key_sig_tool.sh --sku ot01 \
    --ot_repo ~/opentitan export
```

Keys are exported automatically to the correct folder for the next step.  

You now need to commit the new exported keys to the repository. **This information is also provided in the stdout of the tool** and is as follows:  

cd this repository root and optionally check out a new branch:  
```
cd <ot-sku-root>
git checkout [-b] <new_release_branch>
```

Add exported keys, commit and push:  
```
# Stage the exported key files
git add skus/open/keys/*

# Commit the keys
git commit -vs

# Push the keys  to the release branch (e.g. via a PR).
git push <remote>
```
When you run the presign action, the new keys will be inserted automatically into the manifest.

## Step 3: Create pre-signing release artifacts

This step consists of building the pre-signing artifacts.
This step is completely automated using Github Actions.

Select the `Create a pre-sign release` workflow in the `Actions` tab of the repository.
  ![Image of Github UI showing the Actions page](presign_release_workflow_actions.png).  

Click on the `Run workflow` button to open the form:  ![Image of Github UI showing the workflow parameters](presign_release_workflow_form.png)

Firstly choose the desired branch in the `Use workflow from` dropdown.  
**IMPORTANT:** Select the branch you pushed with exported keys (if applicable).  

Now complete the remaining fields as follows:  
  - **Git Release Tag:** will be used to tag the release of the pre-signing artifacts (the final release uses a different tag).
  - **Name of Branch to Create:** You will need this for the signing step, so choose a new branch.
    - The default choice is `lowRISC/opentitan` and `earlgrey_1.0.0`.
    - Make sure to choose an appropriate **release branch name**.
    > ⚠️ In particular, if you are doing a real release, make sure that this branch is covered by the **branch protection rules**.
    > It is suggested to make your branch name start with `release_` and to protect all such branches.

  - **Artefact checkboxes:** Choose selection (recommend leave both checked)
  - **Opentitan Repository to checkout:** and **Git branch or commit hash to checkout**
    
Finally, click on `Run workflow` to start the workflow process on a git runner.  
If the workflow runs successfully, a release will be created with the pre-signing artifacts:  
  ![Image of Github UI showing the release artifacts](presign_release_step1c.png)

## Step 4: Signing the artifacts

Signing the artifacts is a manual step that typically occurs in an offline environment once again using the [HSM Key and Signature Tool Helper](../skus/open/fake_keygen/key_sig_tool.md). The tool will use the newly generated pre-sign artefacts and updated git repository to assist you with the signing phase.  

Firstly, checkout the git branch that was created from the pre-sign action (this is the branch specified in the *Name of Branch to Create* field):

```git checkout <prerelease_branch_created>```

Now run the `sign` command, once for any artefacts. For avoidance of doubt, for the default you would run the tool once for `perso` and once again for `rom_ext`.  First cd the root of this repository and then:
```
skus\open\fake_keygen\hsm_key_sig_tool.sh
    --sku <sku>
    --ot_repo <ot_repo_root>
    --presign_type <presign_type>
    [--presign_tarball <optional_presign_tarball>]
    sign
```
Where:
- `<sku>` is the SKU code to use, e.g `ot01`  
- `<ot_repo_root>` is the absolute path to a the `opentitan` repository checked out previously.  
- `<presign_type>` is artefact selection, one of `perso` or `rom_ext`  
- `<optional_presign_tarball>` is a tarball containing the artefact, or the URL to one, if you don't want to use automated artefact fetching.  
- `--soft` OPTIONAL flag indicates you are using the test SoftHSM  
- `--force` OPTIONAL flag to run in non-interactive mode (not recommended)

**Example usage:**
```
skus\open\fake_keygen\hsm_key_sig_tool.sh --sku ot01 \
    --ot_repo ~/opentitan --presign_type perso sign

skus\open\fake_keygen\hsm_key_sig_tool.sh --sku ot01 \
    --ot_repo ~/opentitan --presign_type rom_ext sign
```

You now need to commit the new signatures to the repository. **This information is also provided in the stdout of the tool** and is as follows:  

cd this repository root and optionally check out a new branch:  
```
cd <ot-sku-root>
git checkout [-b] <new_release_branch>
```

Add signatures, commit and push:  
```
# Stage the signature files.
# These are protected by `.gitignore` to avoid unintentionally committing signatures, so you must manually add them with `--force`.
git add --force skus/open/signatures/*

# If applicable, add a signing ceremony log under e.g. `logs/20XX-XX-XX.md`
git add <log file>

# Commit the signatures
git commit -vs

# Push the signature to the release branch (e.g. via a PR).
git push <remote>
```

## Step 3: create the post-signing release artifacts

This step consists of building the final artifacts and releasing them.
It is completely automated using Github Actions.

Select the `Create a post-sign release` workflow in the `Actions` tab of the repository.
  ![Image of Github UI showing the Actions page](postsign_release_workflow_actions.png)

Click on the `Run workflow` button to open the form: ![Image of Github UI showing the workflow parameters](postsign_release_workflow_form.png)

Firstly choose the desired branch in the `Use workflow from` dropdown.  
**IMPORTANT:** Select the branch you pushed after generating signatures.

Now complete the remaining fields as follows:  
  - **GitHub release tag of the pre-sign release:** This must match the tag created in the `Create pre-sign release` action
  - **GitHub Release Tag:** will be used to tag this final release of the artifacts (must be different from the pre-sign tag!).
  - **Name of Branch to Create (optional):** Choose the new release branch as necessary
    > ⚠️ If you are doing a real release, make sure that this branch is covered by the **branch protection rules**.
    > It is suggested to make your branch name start with `release_` and to protect all such branches.

Finally, click on `Run workflow` to start the workflow process on a git runner.  
If the workflow runs successfully, the final release will be created with the post-sign artifacts
  
- If the workflow runs successfully, a release will be created with the final artifacts.
  ![Image of Github UI showing the release artifacts](postsign_release_step2.png)

## Troubleshooting

If you run into Bazel errors in the Github Actions that are responsible creating for the releases, it is advised to check the following:
1. Check that the `ot-sku` repository has not fallen out of sync with changes to the OpenTitan branch you are creating a release for.
   Ideally, these should stay the same - but it may be possible that upstream changes have caused these to become out of sync.
2. Ensure that the SKU configuration within this `ot-sku` repository is set up correctly.

For errors related to GitHub, see the [developer documentation](create_release_dev.md) - you may need to ensure that the required Github token is set up correctly and has not expired.
