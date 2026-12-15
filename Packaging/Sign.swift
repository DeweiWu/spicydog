import Foundation
import CryptoKit

let args = CommandLine.arguments
guard args.count >= 3 else { fatalError("Use init or sign with a private key file outside the repository") }
let file = URL(fileURLWithPath: args[2]).standardizedFileURL
guard !file.path.hasPrefix(FileManager.default.currentDirectoryPath + "/") else { fatalError("Use an external key location") }
if args[1] == "init" {
    umask(0o077)
    let key = Curve25519.Signing.PrivateKey()
    try key.rawRepresentation.write(to: file, options: .withoutOverwriting)
    print(key.publicKey.rawRepresentation.base64EncodedString())
} else {
    let key = try Curve25519.Signing.PrivateKey(rawRepresentation: Data(contentsOf: file))
    let dmg = try Data(contentsOf: URL(fileURLWithPath: args[3]))
    let info = try PropertyListSerialization.propertyList(from: Data(contentsOf: URL(fileURLWithPath: "build/辣狗.app/Contents/Info.plist")), format:nil) as! [String:Any]
    guard key.publicKey.rawRepresentation.base64EncodedString() == info["UpdatePublicKey"] as? String else { fatalError("Wrong signing key") }
    let payload = try JSONSerialization.data(withJSONObject: [
        "version": info["CFBundleShortVersionString"] as! String,
        "build": Int(info["CFBundleVersion"] as! String)!,
        "sha256": Data(SHA256.hash(data:dmg)).base64EncodedString(),
        "notes": args.count > 4 ? args[4] : ""
    ], options: .sortedKeys)
    let envelope = try JSONSerialization.data(withJSONObject: ["payload":payload.base64EncodedString(),"signature":try key.signature(for: payload).base64EncodedString()])
    FileHandle.standardOutput.write(envelope)
}
