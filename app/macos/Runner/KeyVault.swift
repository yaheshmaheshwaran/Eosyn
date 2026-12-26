import CryptoKit
import FlutterMacOS
import Foundation

/// Encrypts the user's API key with a private key that lives in this Mac's Secure Enclave and can't leave it.
/// The result goes into the Keychain, so a copied Keychain or backup is useless on any other computer.
enum KeyVault {
  private static let purpose = Data("eosyn.ai.key.v1".utf8)

  static func register(with messenger: FlutterBinaryMessenger) -> FlutterMethodChannel {
    let channel = FlutterMethodChannel(name: "eosyn/vault", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard let text = call.arguments as? String else { return result(FlutterMethodNotImplemented) }
      do {
        switch call.method {
        case "seal": result(SecureEnclave.isAvailable ? try seal(text) : nil)  // nil: a Mac without the chip
        case "open": result(try open(text))
        default: result(FlutterMethodNotImplemented)
        }
      } catch {
        // Never includes the text itself.
        result(FlutterError(code: "vault", message: "\(type(of: error))", details: nil))
      }
    }
    return channel
  }

  private static func derive(_ shared: SharedSecret, _ sender: P256.KeyAgreement.PublicKey) -> SymmetricKey {
    shared.hkdfDerivedSymmetricKey(
      using: SHA256.self, salt: sender.rawRepresentation, sharedInfo: purpose, outputByteCount: 32)
  }

  /// Three parts: the chip's wrapped key, a one-time public key, and the AES-256-GCM encrypted text.
  static func seal(_ text: String) throws -> String {
    let chip = try SecureEnclave.P256.KeyAgreement.PrivateKey()
    let once = P256.KeyAgreement.PrivateKey()
    let key = derive(try once.sharedSecretFromKeyAgreement(with: chip.publicKey), once.publicKey)
    let box = try AES.GCM.seal(Data(text.utf8), using: key, authenticating: purpose)
    return [chip.dataRepresentation, once.publicKey.rawRepresentation, box.combined!]
      .map { $0.base64EncodedString() }.joined(separator: ".")
  }

  static func open(_ sealed: String) throws -> String {
    let parts = sealed.split(separator: ".").compactMap { Data(base64Encoded: String($0)) }
    guard parts.count == 3 else { throw CocoaError(.coderInvalidValue) }
    let chip = try SecureEnclave.P256.KeyAgreement.PrivateKey(dataRepresentation: parts[0])
    let sender = try P256.KeyAgreement.PublicKey(rawRepresentation: parts[1])
    let key = derive(try chip.sharedSecretFromKeyAgreement(with: sender), sender)
    let data = try AES.GCM.open(AES.GCM.SealedBox(combined: parts[2]), using: key, authenticating: purpose)
    return String(decoding: data, as: UTF8.self)
  }
}
