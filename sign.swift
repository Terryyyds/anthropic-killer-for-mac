import Foundation
import CryptoKit
let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/AnthropicKiller/release.key")
if CommandLine.arguments.last == "init" {
    try FileManager.default.createDirectory(at:url.deletingLastPathComponent(),withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
    if !FileManager.default.fileExists(atPath:url.path) {
        try Curve25519.Signing.PrivateKey().rawRepresentation.write(to:url,options:.withoutOverwriting)
    }
}
let key = try Curve25519.Signing.PrivateKey(rawRepresentation:Data(contentsOf:url))
if CommandLine.arguments.last == "init" {print(key.publicKey.rawRepresentation.base64EncodedString())}
else {
    let path = CommandLine.arguments[1]
    try key.signature(for:Data(contentsOf:URL(fileURLWithPath:path))).write(to:URL(fileURLWithPath:path+".sig"))
}
