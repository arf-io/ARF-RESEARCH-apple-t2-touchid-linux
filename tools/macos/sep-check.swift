// SPDX-License-Identifier: GPL-2.0-only
// Disposable signing and ECIES controls for Intel T2 Macs.
import Foundation
import Security
import CryptoKit
import LocalAuthentication

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}
func securityFailure(_ operation: String, _ error: Unmanaged<CFError>?) -> Never {
    guard let detail = error?.takeRetainedValue() else { fail("\(operation) failed") }
    fail("\(operation) failed (\(CFErrorGetDomain(detail) as String), code \(CFErrorGetCode(detail)))")
}
let args = Array(CommandLine.arguments.dropFirst())
let sshSigning = args.count == 3 && args[0] == "sign-ssh"
let signing = args.count == 3 && (args[0] == "sign" || sshSigning)
guard signing || args == ["ecies"] else {
    fail("Usage: sep-check {sign|sign-ssh} MESSAGE NEW_DIRECTORY | sep-check ecies")
}
umask(0o077)
var error: Unmanaged<CFError>?
guard let acl = SecAccessControlCreateWithFlags(nil,
    kSecAttrAccessibleWhenUnlockedThisDeviceOnly, [.privateKeyUsage, .biometryCurrentSet],
    &error) else { securityFailure("Creating biometric access control", error) }
let context = LAContext()
context.touchIDAuthenticationAllowableReuseDuration = 0
context.localizedReason = signing ? "Sign the test message with Touch ID" : "Decrypt the test message with Touch ID"
let attrs: [CFString: Any] = [
    kSecAttrKeyType: kSecAttrKeyTypeECSECPrimeRandom,
    kSecAttrKeySizeInBits: 256, kSecAttrTokenID: kSecAttrTokenIDSecureEnclave,
    kSecUseAuthenticationContext: context,
    kSecPrivateKeyAttrs: [kSecAttrIsPermanent: false, kSecAttrAccessControl: acl] as [CFString: Any]
]
guard let key = SecKeyCreateRandomKey(attrs as CFDictionary, &error)
else { securityFailure("Creating the disposable Secure Enclave key", error) }
guard let pub = SecKeyCopyPublicKey(key) else { fail("Reading the public key failed") }
if signing {
    let message = try Data(contentsOf: URL(fileURLWithPath: args[1]))
    let digest = Data(SHA256.hash(data: message))
    let algorithm = SecKeyAlgorithm.ecdsaSignatureDigestX962SHA256
    guard SecKeyIsAlgorithmSupported(key, .sign, algorithm) else { fail("P-256 SHA-256 signing unavailable") }
    guard let signature = SecKeyCreateSignature(key, algorithm, digest as CFData, &error)
    else { securityFailure("Signing the message digest", error) }
    guard SecKeyVerifySignature(pub, algorithm, digest as CFData, signature, &error)
    else { securityFailure("Verifying the signature", error) }
    guard let point = SecKeyCopyExternalRepresentation(pub, &error)
    else { securityFailure("Exporting the public key", error) }
    let out = URL(fileURLWithPath: args[2], isDirectory: true)
    guard mkdir(out.path, 0o700) == 0 else { fail("A new output directory is required") }
    try message.write(to: out.appendingPathComponent("message.bin"), options: .withoutOverwriting)
    try (point as Data).write(to: out.appendingPathComponent("public-point.bin"), options: .withoutOverwriting)
    try (signature as Data).write(to: out.appendingPathComponent("signature.der"), options: .withoutOverwriting)
    if sshSigning {
        let ecdsa = try P256.Signing.ECDSASignature(derRepresentation: signature as Data)
        try ecdsa.rawRepresentation.write(to: out.appendingPathComponent("signature.raw"), options: .withoutOverwriting)
    }
    print("Signature verified. Saved the signed message, public point and DER signature.")
} else {
    let algorithm = SecKeyAlgorithm.eciesEncryptionCofactorVariableIVX963SHA256AESGCM
    let marker = Data("T2 ECIES round-trip control".utf8)
    guard SecKeyIsAlgorithmSupported(pub, .encrypt, algorithm),
          SecKeyIsAlgorithmSupported(key, .decrypt, algorithm),
          let ciphertext = SecKeyCreateEncryptedData(pub, algorithm, marker as CFData, &error),
          let plaintext = SecKeyCreateDecryptedData(key, algorithm, ciphertext, &error),
          (plaintext as Data) == marker else { fail("ECIES round trip failed or unsupported") }
    print("ECIES control passed.")
}
