//
//  EphemeralJWEDecrypterTests.swift
//  logic-api
//

import CryptoKit
import Foundation
import JOSESwift
import Security
import Testing

@testable import logic_api

struct EphemeralJWEDecrypterTests {

  private let type = "test+jwe"

  @Test
  func decrypt_WhenEncryptedToPublicKey_ReturnsPlaintext() throws {
    let sut = EphemeralJWEDecrypter()
    let jwe = try makeJWE("secret", to: sut.publicKeyDERBase64, type: type)

    #expect(try sut.decrypt(jwe, type: type) == "secret")
  }

  @Test
  func decrypt_WhenTypeDiffers_ThrowsDecodingFailed() throws {
    let sut = EphemeralJWEDecrypter()
    let jwe = try makeJWE("secret", to: sut.publicKeyDERBase64, type: "other+jwe")

    #expect(throws: BackendError.decodingFailed) {
      _ = try sut.decrypt(jwe, type: type)
    }
  }

  @Test
  func decrypt_WhenKeyManagementAlgorithmDiffers_ThrowsDecodingFailed() throws {
    let sut = EphemeralJWEDecrypter()
    let jwe = try makeJWE("secret", to: sut.publicKeyDERBase64, type: type, algorithm: .ECDH_ES_A256KW)

    #expect(throws: BackendError.decodingFailed) {
      _ = try sut.decrypt(jwe, type: type)
    }
  }

  @Test
  func decrypt_WhenContentEncryptionAlgorithmDiffers_ThrowsDecodingFailed() throws {
    let sut = EphemeralJWEDecrypter()
    let jwe = try makeJWE("secret", to: sut.publicKeyDERBase64, type: type, encryption: .A128GCM)

    #expect(throws: BackendError.decodingFailed) {
      _ = try sut.decrypt(jwe, type: type)
    }
  }

  @Test
  func decrypt_WhenCompressed_ThrowsDecodingFailed() throws {
    let sut = EphemeralJWEDecrypter()
    let jwe = try makeJWE("secret", to: sut.publicKeyDERBase64, type: type, zip: CompressionAlgorithm.DEFLATE.rawValue)

    #expect(throws: BackendError.decodingFailed) {
      _ = try sut.decrypt(jwe, type: type)
    }
  }

  @Test
  func decrypt_WhenHeaderHasUnexpectedParameter_ThrowsDecodingFailed() throws {
    let sut = EphemeralJWEDecrypter()
    let jwe = try makeJWE("secret", to: sut.publicKeyDERBase64, type: type, kid: "1")

    #expect(throws: BackendError.decodingFailed) {
      _ = try sut.decrypt(jwe, type: type)
    }
  }

  @Test
  func decrypt_WhenHeaderHasCriticalParameters_ThrowsDecodingFailed() throws {
    let sut = EphemeralJWEDecrypter()
    let jwe = try makeJWE("secret", to: sut.publicKeyDERBase64, type: type, crit: ["exp"])

    #expect(throws: BackendError.decodingFailed) {
      _ = try sut.decrypt(jwe, type: type)
    }
  }

  @Test
  func decrypt_WhenEncryptedKeyIsNotEmpty_ThrowsDecodingFailed() throws {
    let sut = EphemeralJWEDecrypter()
    var parts = try makeJWE("secret", to: sut.publicKeyDERBase64, type: type).components(separatedBy: ".")
    try #require(parts.count == 5 && parts[1].isEmpty)
    parts[1] = "AQID"

    #expect(throws: BackendError.decodingFailed) {
      _ = try sut.decrypt(parts.joined(separator: "."), type: type)
    }
  }

  @Test
  func decrypt_WhenEncryptedToOtherKey_ThrowsDecodingFailed() throws {
    let sut = EphemeralJWEDecrypter()
    let jwe = try makeJWE("secret", to: EphemeralJWEDecrypter().publicKeyDERBase64, type: type)

    #expect(throws: BackendError.decodingFailed) {
      _ = try sut.decrypt(jwe, type: type)
    }
  }

  @Test
  func decrypt_WhenNotAJWE_ThrowsDecodingFailed() {
    #expect(throws: BackendError.decodingFailed) {
      _ = try EphemeralJWEDecrypter().decrypt("plain-value", type: type)
    }
  }

  @Test
  func publicKeyDERBase64_IsP256SubjectPublicKeyInfo() throws {
    let der = try #require(Data(base64Encoded: EphemeralJWEDecrypter().publicKeyDERBase64))

    #expect(throws: Never.self) {
      _ = try P256.KeyAgreement.PublicKey(derRepresentation: der)
    }
  }

  private func makeJWE(
    _ plaintext: String,
    to publicKeyDERBase64: String,
    type: String,
    algorithm: KeyManagementAlgorithm = .ECDH_ES,
    encryption: ContentEncryptionAlgorithm = .A256GCM,
    zip: String? = nil,
    kid: String? = nil,
    crit: [String]? = nil
  ) throws -> String {
    let der = try #require(Data(base64Encoded: publicKeyDERBase64))
    let publicKey = try P256.KeyAgreement.PublicKey(derRepresentation: der)
    let attributes: [String: Any] = [
      kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
      kSecAttrKeyClass as String: kSecAttrKeyClassPublic
    ]
    let secKey = try #require(SecKeyCreateWithData(publicKey.x963Representation as CFData, attributes as CFDictionary, nil))
    var header = JWEHeader(keyManagementAlgorithm: algorithm, contentEncryptionAlgorithm: encryption)
    header.typ = type
    header.zip = zip
    header.kid = kid
    header.crit = crit
    let encrypter = try #require(Encrypter(
      keyManagementAlgorithm: algorithm,
      contentEncryptionAlgorithm: encryption,
      encryptionKey: try ECPublicKey(publicKey: secKey)
    ))
    return try JWE(header: header, payload: Payload(Data(plaintext.utf8)), encrypter: encrypter).compactSerializedString
  }
}
