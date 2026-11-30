# KaiT2en ports for Arch Linux

Arch packaging for KaiT2en on Intel Macs with the Apple T2 chip. The package builds the bridge service, bridgeOS journal reader, Touch ID service and Touch Bar from a pinned upstream revision. Arch-specific patches handle biometric user selection, font discovery and device permissions.

Build on an x86-64 Arch Linux machine with the devtools package installed. From this repository, run the following command in a clean Arch build environment.

```sh
extra-x86_64-build
```

Install the resulting package with pacman. The system service and Touch Bar user service can then be configured for the target Mac. Touch ID needs a compatible bridgeOS biometric identity. Kernel modules and device firmware are separate dependencies of a complete T2 installation.

The PKGBUILD pins the upstream commit and checksums the Arch patches and staging scripts. Its check phase runs the upstream Rust tests. The package phase checks the staged file layout and carries the upstream license notices into the package. This is an independent Arch port. [KaiT2en upstream sources](https://github.com/kaiT2en/KaiT2en-Fedora)
