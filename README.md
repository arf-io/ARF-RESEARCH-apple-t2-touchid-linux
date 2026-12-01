# ARF-RESEARCH-apple-t2-touchid-linux

On an Intel MacBook Pro with an Apple T2 chip (MacBookPro16,1), we cold-booted Arch Linux, entered the macOS account password, and signed in to GNOME with the built-in Touch ID sensor. The boot record confirmed that both account keybags opened. macOS Recovery later listed the working Catalina Data volume. Reading the same catalog from Arch remains open.

This repository collects the tests, source patches and evidence behind those results. For the installable Touch ID driver and the biometric bridge used on Arch, see [t2-touchid-linux](https://github.com/jmurth1234/t2-touchid-linux) and [KaiT2en](https://github.com/kaiT2en/KaiT2en-Fedora).

Open the [research notebook](docs/index.html) for the cold-boot journal transcript, findings, full report and evidence. The static site is ready for GitHub Pages. [Site configuration and rebuild](docs/SITE.md)

Two upstream patch candidates and their before-and-after tests are in the [KaiT2en contribution notes](docs/RESEARCH.md#arch-changes-for-kait2en). The [original Arch package](tools/arch-package/README.md) preserves the pinned distribution recipe. The patches are independent downstream modifications based on KAIT2EN. [Upstream project](https://github.com/kaiT2en/KaiT2en-Fedora)

The [release manifest](MANIFEST.md) lists every file, its purpose, and the origin of the evidence.

## What works on this Mac

| Capability | Result |
| --- | --- |
| Touch ID login on Arch | After the password opened the normal and special account keybags, the bridge reported a fingerprint match to fprintd and GDM opened the session. LUKS root had already been unlocked. |
| GNOME Login keyring | GDM recorded an unlock failure after fingerprint sign-in. A disposable encrypted keyring accepted its enrolled secret and rejected another. Hardware-backed keyring unlock on Linux is pending. |
| Internal APFS Data | The operator reports FileVault off on both installations. Recovery reported both volumes unlocked and listed the working Catalina Data root. The second catalog was untested. In Arch the FUSE reader stopped at the container keybag checksum before a password prompt. [Recovery and Linux results](docs/RESEARCH.md#catalina-apfs-compatibility) |
| Secure Enclave P-256 | Catalina produced a Touch ID-authorized signature and completed ECDH key agreement. The disposable OpenSSH signature test has passed with a software key. A hardware SSH-format signature and a reusable Linux SSH identity are still pending. |
| Passkeys and enrollment | A virtual authenticator passed registration, signing and repeatable passkey-derived output (WebAuthn PRF). The Tahoe test with the built-in sensor and enrollment of a second user from Linux are pending. |
| APFS writes | Catalina’s EFI driver read files written by Linux to a disposable, unencrypted fixture. Native Recovery filesystem checks and encrypted writes remain unverified. |

The [technical report](docs/RESEARCH.md) covers the boot sequence, test environment, APFS fixtures and credential controls. The [evidence summary](evidence/summary.json) includes the positive and negative controls and file hashes.

## Reproduce a result

From the repository root on Linux, run the simulated APFS volume-selection test. It uses Bash, Python 3 and temporary directories and can run on a machine without T2 hardware.

```sh
python3 tools/macos/tests/test_filevault_selection.py
```

- **Native Data catalog check.** In Catalina or Recovery, configure the physical GPT partition UUIDs using the example layout. Run the launcher in Terminal. It records both lock states and checks one catalog. When both volumes are open it checks the working Catalina store. It calls Apple’s `diskutil apfs unlockVolume` only if the selected volume is locked. [Example layout](tools/macos/stores.tsv.example) · [Data catalog launcher](tools/macos/Prove-Catalina-Data.command)
- **P-256 signing.** In a signed-in Catalina desktop with Touch ID, double-click the SSH proof in Finder. It requires Xcode Command Line Tools, Python 3 and OpenSSH with `ssh-keygen -Y verify`. It saves the public key, challenge, signature and allowed-signers file after verifying the signature and rejecting an altered challenge. [SSH proof](tools/macos/Prove-T2-SSH.command)
- **Safari passkeys.** Run `python3 -m http.server 8765 --bind 127.0.0.1 --directory tools/credential-proofs`, then open `http://localhost:8765/platform-passkey.html` in Safari. Register a disposable passkey with the built-in sensor and sign a challenge. If the credential supports PRF, sign again to test repeatability.

## Thunderbolt Target Disk Mode

A separate Linux driver exposes a second Intel Mac as a block device over Thunderbolt and attaches read-only by default. This gives Linux block access for filesystem inspection. FileVault-enabled volumes require separate authorization. [arf-io/target-disk-mode](https://github.com/arf-io/target-disk-mode) · [Driver releases](https://github.com/arf-io/target-disk-mode/releases)

The [checksums](SHA256SUMS) cover the release files. Run `sha256sum -c SHA256SUMS` on Linux or `shasum -a 256 -c SHA256SUMS` on macOS. The [licenses directory](licenses/) contains the upstream notices for the source patches.
