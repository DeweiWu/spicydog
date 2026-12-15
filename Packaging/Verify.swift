import CryptoKit
import Foundation

// Verify against the public key shipped to users, independently of the signing machine.
let args = CommandLine.arguments
guard let encoded = NSDictionary(contentsOfFile: "Info.plist")?["SUPublicEDKey"] as? String,
      let data = Data(base64Encoded: encoded), let signature = Data(base64Encoded: args[2]),
      try Curve25519.Signing.PublicKey(rawRepresentation: data).isValidSignature(
          signature, for: Data(contentsOf: URL(fileURLWithPath: args[1]), options: .mappedIfSafe))
else {
    FileHandle.standardError.write(Data("Sparkle signing key mismatch\n".utf8))
    exit(1)
}
