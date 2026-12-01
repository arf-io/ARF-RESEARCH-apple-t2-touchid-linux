We’ve been testing Touch ID and APFS on an Intel T2 MacBook Pro with Catalina and Arch Linux.

Catalina used Touch ID to authorize P-256 signing and key agreement. On a cold boot, Arch accepted the macOS password, confirmed both account keybags opened and let the operator sign in with the built-in Touch ID sensor. We also had Catalina’s own EFI driver read files written by the Linux APFS driver.

Recovery reported both Data volumes already unlocked and listed the working Catalina Data root. The second root was untested. The operator reports FileVault off on both stores. Reading Catalina Data from Linux remains open. The release includes the results, filesystem fixtures and driver patches so others can reproduce the tests. [arf-io/apfs-fuse](https://github.com/arf-io/apfs-fuse)

The research also covers Thunderbolt Target Disk Mode. On one 10 Gb/s link, the driver author measured 510–534 MB/s with 1 MiB reads. The driver has a separate source and DKMS release. [arf-io/target-disk-mode v1.3](https://github.com/arf-io/target-disk-mode/releases/tag/v1.3)
