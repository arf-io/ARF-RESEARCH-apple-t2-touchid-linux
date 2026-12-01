# Release manifest

The evidence directory holds the published observations. The tools directory contains the programs, fixtures, packaging and patches used in the research. The docs directory contains the technical report and the static notebook.

To verify the checkout, run `sha256sum -c SHA256SUMS` on Linux or `shasum -a 256 -c SHA256SUMS` on macOS from the repository root. The checksum list covers every file except itself. Subsequent local macOS proof runs write their receipts under `evidence/local/`, which Git ignores.

## Repository and integrity

| File | Purpose |
| --- | --- |
| [README.md](README.md) | Start here for hardware results, open questions and upstream repositories. |
| [MANIFEST.md](MANIFEST.md) | File inventory and provenance of the published observations. |
| [SHA256SUMS](SHA256SUMS) | SHA-256 digest of every other file in this release. |
| [.gitignore](.gitignore) | Keeps local receipts, machine-specific store settings and temporary build files out of Git. |
| [.nojekyll](.nojekyll) | Tells GitHub Pages to serve the static repository tree. |
| [index.html](index.html) | Opens the research notebook from the site root. |

## Documentation and notebook

| File | Purpose |
| --- | --- |
| [docs/RESEARCH.md](docs/RESEARCH.md) | Technical report covering the cold boot, APFS fixture tests, credential controls and outstanding hardware proofs. |
| [docs/POST.md](docs/POST.md) | Short announcement of findings for sharing. |
| [docs/SITE.md](docs/SITE.md) | Preview instructions, GitHub Pages settings and pinned SDK rebuild command. |
| [docs/index.html](docs/index.html) | Rendered notebook with the cold-boot journal sequence. |
| [docs/report.html](docs/report.html) | Rendered technical report. |
| [docs/assets/site.css](docs/assets/site.css) | Styles shared by the two notebook pages. |
| [docs/templates/notebook.html](docs/templates/notebook.html) | Notebook source template for the static site build. |

## Evidence

| File | Purpose |
| --- | --- |
| [evidence/boot-events.json](evidence/boot-events.json) | Six observations from one boot. The start and end fields give hundredths of a second since boot (617 means 6.17 seconds). |
| [evidence/summary.json](evidence/summary.json) | Hardware observations, the native Recovery lock states and catalog result, operator-reported FileVault setting, fixture checks, hashes and negative controls. An open account keybag and a readable encrypted Data catalog are recorded separately. |

## macOS tools

| File | Purpose |
| --- | --- |
| [tools/macos/Prove-Catalina-Data.command](tools/macos/Prove-Catalina-Data.command) | Selects a configured Data volume, requests native authorization when locked and checks catalog access. |
| [tools/macos/apfs-store.sh](tools/macos/apfs-store.sh) | Resolves configured physical GPT identifiers to internal APFS volume identifiers and lock state. |
| [tools/macos/stores.tsv.example](tools/macos/stores.tsv.example) | Template for the local physical-store settings used by the FileVault proof. |
| [tools/macos/tests/test_filevault_selection.py](tools/macos/tests/test_filevault_selection.py) | Exercises volume selection, failed authorization and already-open stores with simulated macOS utilities. |
| [tools/macos/Prove-T2-SSH.command](tools/macos/Prove-T2-SSH.command) | Finder launcher for the disposable hardware-backed SSH signing proof. |
| [tools/macos/p256-ssh-proof.py](tools/macos/p256-ssh-proof.py) | Builds and verifies an OpenSSH signature and checks rejection of an altered challenge. |
| [tools/macos/sep-check.swift](tools/macos/sep-check.swift) | Uses macOS Security APIs for Secure Enclave key generation, signing and ECIES controls. |

## APFS fixture tools

| File | Purpose |
| --- | --- |
| [tools/apfs/fixture.sh](tools/apfs/fixture.sh) | Shared file and extended-attribute operations on the disposable fixture. |
| [tools/apfs/guest-init.sh](tools/apfs/guest-init.sh) | Runs fixture operations in the Linux test guest. |
| [tools/apfs/linux-run.sh](tools/apfs/linux-run.sh) | Builds the guest environment, runs the file-backed Linux test and records its checks. |
| [tools/apfs/efi-readback.py](tools/apfs/efi-readback.py) | Reads known fixture files through the Catalina APFS EFI driver in a VM. |
| [tools/apfs/inspect-result.py](tools/apfs/inspect-result.py) | Reads fixture contents with an independent APFS parser. |
| [tools/apfs/recovery.sh](tools/apfs/recovery.sh) | Creates or verifies the disposable APFS fixture in native Catalina Recovery. |
| [tools/apfs/recovery-attr.pl](tools/apfs/recovery-attr.pl) | Reads and writes the fixture attribute on Catalina Recovery. |

## Credential controls

| File | Purpose |
| --- | --- |
| [tools/credential-proofs/certificate.sh](tools/credential-proofs/certificate.sh) | Issues and verifies a disposable client certificate and exercises a negative control. |
| [tools/credential-proofs/check-passkey.py](tools/credential-proofs/check-passkey.py) | Checks the recorded WebAuthn registration and assertion. |
| [tools/credential-proofs/gnome-login-keyring.py](tools/credential-proofs/gnome-login-keyring.py) | Tests a disposable GNOME Login collection with correct and incorrect secrets. |
| [tools/credential-proofs/platform-passkey.html](tools/credential-proofs/platform-passkey.html) | Browser test for platform passkey creation, assertions and optional PRF output. |
| [tools/credential-proofs/virtual-fingerprints.py](tools/credential-proofs/virtual-fingerprints.py) | Exercises enrollment and removal for synthetic users with a virtual fingerprint reader. |

## Source patches

| File | Purpose |
| --- | --- |
| [tools/patches/apfs-fuse.patch](tools/patches/apfs-fuse.patch) | Published changes to APFS container, volume and keybag handling in apfs-fuse. |
| [tools/patches/touchid-retry-limit.patch](tools/patches/touchid-retry-limit.patch) | Touch ID driver and boot-helper retry changes with their tests. |
| [tools/patches/kait2en-arch-fonts.patch](tools/patches/kait2en-arch-fonts.patch) | Upstream candidate for resolving Touch Bar font paths on Arch. |
| [tools/patches/kait2en-explicit-uid.patch](tools/patches/kait2en-explicit-uid.patch) | Upstream candidate for consistent, explicit biometric account selection. |

## Arch packaging snapshot

| File | Purpose |
| --- | --- |
| [tools/arch-package/README.md](tools/arch-package/README.md) | Packaging instructions and provenance of the pinned Arch recipe. |
| [tools/arch-package/PKGBUILD](tools/arch-package/PKGBUILD) | Arch build recipe for the downstream packages. |
| [tools/arch-package/.SRCINFO](tools/arch-package/.SRCINFO) | Arch package metadata matching the recipe. |
| [tools/arch-package/LICENSE](tools/arch-package/LICENSE) | License notice distributed with the Arch packaging snapshot. |
| [tools/arch-package/stage_components.py](tools/arch-package/stage_components.py) | Stages KaiT2en components for packaging. |
| [tools/arch-package/audit_staging.py](tools/arch-package/audit_staging.py) | Checks the staged package contents. |
| [tools/arch-package/0001-strict-uid-tests.patch](tools/arch-package/0001-strict-uid-tests.patch) | Package patch adding tests for account selection. |
| [tools/arch-package/0002-strict-uid-selection.patch](tools/arch-package/0002-strict-uid-selection.patch) | Package patch implementing account selection. |
| [tools/arch-package/0003-touchbar-arch-font-paths.patch](tools/arch-package/0003-touchbar-arch-font-paths.patch) | Package patch for Touch Bar font discovery. |

## Notebook build

| File | Purpose |
| --- | --- |
| [tools/site/build.mjs](tools/site/build.mjs) | Renders the notebook and report using the pinned Nocturne SDK. |

## Upstream licenses and notices

| File | Purpose |
| --- | --- |
| [licenses/apfs-fuse.txt](licenses/apfs-fuse.txt) | License supplied by apfs-fuse. |
| [licenses/t2-touchid-linux.txt](licenses/t2-touchid-linux.txt) | License supplied by the Touch ID driver project. |
| [licenses/kait2en-project.txt](licenses/kait2en-project.txt) | KaiT2en project license and notices. |
| [licenses/kait2en-touchid.txt](licenses/kait2en-touchid.txt) | KaiT2en Touch ID component license. |
| [licenses/kait2en-touchbar.txt](licenses/kait2en-touchbar.txt) | KaiT2en Touch Bar component license. |
| [licenses/kait2en-touchbar-third-party.md](licenses/kait2en-touchbar-third-party.md) | Third-party notices for the Touch Bar component. |
| [licenses/kait2en-gpl.txt](licenses/kait2en-gpl.txt) | GPL text supplied with KaiT2en. |
| [licenses/nocturne-sdk.txt](licenses/nocturne-sdk.txt) | License supplied with the Nocturne SDK. |
