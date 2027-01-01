// Update signature (Ed25519). swift sign.swift <key file> <file> -> <file>.sig; without <file> creates the key if needed and prints the public one
import CryptoKit
import Foundation
let a = CommandLine.arguments, k = URL(fileURLWithPath: a[1])
if !FileManager.default.fileExists(atPath: k.path) {
    guard a.count == 2 else { print("no key"); exit(1) }
    FileManager.default.createFile(atPath: k.path, contents: Data(Curve25519.Signing.PrivateKey().rawRepresentation.base64EncodedString().utf8), attributes: [.posixPermissions: 0o600])
}
let key = try Curve25519.Signing.PrivateKey(rawRepresentation: Data(base64Encoded: String(contentsOf: k, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines))!)
if a.count == 2 { print(key.publicKey.rawRepresentation.base64EncodedString()) }
else { try Data(key.signature(for: Data(contentsOf: URL(fileURLWithPath: a[2]))).base64EncodedString().utf8).write(to: URL(fileURLWithPath: a[2] + ".sig")) }
