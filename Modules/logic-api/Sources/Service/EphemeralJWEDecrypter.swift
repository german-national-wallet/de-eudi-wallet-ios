//
//  EphemeralJWEDecrypter.swift
//  logic-api
//

import CryptoKit
import Foundation
import JOSESwift
import Security

public struct EphemeralJWEDecrypter {
  // Only what our backend sends, zip, crit, kid and anything else are rejected rather than interpreted
  private static let expectedHeaderParameters: Set<String> = ["alg", "enc", "typ", "epk"]

  private let privateKey = P256.KeyAgreement.PrivateKey()

  public init() {}

  public var publicKeyDERBase64: String {
    privateKey.publicKey.derRepresentation.base64EncodedString()
  }

  public func decrypt(_ compactSerialization: String, type: String) throws -> String {
    guard let jwe = try? JWE(compactSerialization: compactSerialization),
          jwe.header.typ == type,
          jwe.header.keyManagementAlgorithm == .ECDH_ES,
          jwe.header.contentEncryptionAlgorithm == .A256GCM,
          Self.hasOnlyExpectedParameters(jwe.header),
          jwe.encryptedKey.isEmpty,
          let decrypter = makeDecrypter(),
          let payload = try? jwe.decrypt(using: decrypter),
          let plaintext = String(data: payload.data(), encoding: .utf8) else {
      throw BackendError.decodingFailed
    }
    return plaintext
  }

  private static func hasOnlyExpectedParameters(_ header: JWEHeader) -> Bool {
    guard let parameters = try? JSONSerialization.jsonObject(with: header.data()) as? [String: Any] else {
      return false
    }
    return expectedHeaderParameters.isSuperset(of: parameters.keys)
  }

  private func makeDecrypter() -> Decrypter? {
    let attributes: [String: Any] = [
      kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
      kSecAttrKeyClass as String: kSecAttrKeyClassPrivate
    ]
    guard let secKey = SecKeyCreateWithData(privateKey.x963Representation as CFData, attributes as CFDictionary, nil),
          let decryptionKey = try? ECPrivateKey(privateKey: secKey) else {
      return nil
    }
    return Decrypter(keyManagementAlgorithm: .ECDH_ES, contentEncryptionAlgorithm: .A256GCM, decryptionKey: decryptionKey)
  }
}
