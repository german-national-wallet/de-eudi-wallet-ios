//
//  WPBRepositoryTests.swift
//  wallet-backend
//

import CryptoKit
import Foundation
import JOSESwift
import Security
import Testing

@testable import wallet_backend
@testable import logic_api
@testable import logic_business
@testable import logic_test

struct WPBRepositoryTests {

  private let wiaPrivateKey = makePrivateKey()

  // MARK: - fetchChallenge

  @Test
  func fetchChallenge_WhenResponseIsValid_ReturnsChallenge() async throws {
    let network = FakeNetworkManager()
    let sut = makeSUT(network: network)

    network.mockResponse = NetworkResponse(
      data: #"{"wpb_auth_challenge":"challenge-abc"}"#.utf8Data,
      headers: nil
    )

    let result = try await sut.fetchChallenge()

    #expect(result == "challenge-abc")
  }

  @Test
  func fetchChallenge_WhenResponseDataIsNil_ThrowsInvalidResponse() async {
    let network = FakeNetworkManager()
    let sut = makeSUT(network: network)
    network.mockResponse = NetworkResponse(data: nil, headers: nil)

    await #expect(throws: WPBRepositoryError.invalidResponse) {
      _ = try await sut.fetchChallenge()
    }
  }

  // MARK: - getStoredWIID / storeWIID / deleteWIID

  @Test
  func getStoredWIID_WhenNothingStored_ReturnsNil() throws {
    #expect(try makeSUT().getStoredWIID() == nil)
  }

  @Test
  func storeWIID_ThenGetStoredWIID_ReturnsStoredValue() throws {
    let sut = makeSUT()
    try sut.storeWIID("wi-id-123")
    #expect(try sut.getStoredWIID() == "wi-id-123")
  }

  @Test
  func deleteWIID_AfterStoring_ReturnsNil() throws {
    let sut = makeSUT()
    try sut.storeWIID("wi-id-123")
    sut.deleteWIID()
    #expect(try sut.getStoredWIID() == nil)
  }

  @Test
  func getStoredWIID_WhenStoredValueIsUnreadable_ThrowsDecryptionError() {
    let secureEnclave = FakeSecureEnclaveController()
    secureEnclave.storeStringInKeychain(value: "wi-id-123", keyTag: .wbWIID)
    secureEnclave.decryptionError = SecureEnclaveControllerError.encryptedValueAuthenticationFailed
    let sut = makeSUT(secureEnclave: secureEnclave)

    #expect(throws: SecureEnclaveControllerError.encryptedValueAuthenticationFailed) {
      _ = try sut.getStoredWIID()
    }
  }

  // MARK: - register

  @Test
  func register_WhenRevocationCodeIsEncryptedToSentKey_ReturnsDecryptedRevocationCode() async throws {
    let network = FakeNetworkManager()
    let sut = makeSUT(network: network)

    network.makeResponse = { body in
      try Self.registerResponse(revocationCode: Self.encrypt("rev-code-123", toKeyIn: body))
    }

    let result = try await sut.register(mdvmToken: "token", authChallenge: "challenge")

    #expect(result.wbWIID == "wi-id-123")
    #expect(result.wpbWiRevocationCode == "rev-code-123")
  }

  @Test
  func register_SendsEncryptionKeyInSignedBody() async throws {
    let network = FakeNetworkManager()
    let sut = makeSUT(network: network)
    network.makeResponse = { body in
      try Self.registerResponse(revocationCode: Self.encrypt("rev-code-123", toKeyIn: body))
    }

    _ = try await sut.register(mdvmToken: "token", authChallenge: "challenge")

    let body = try #require(network.capturedBody)
    let payload = try #require(JSONSerialization.jsonObject(with: body) as? [String: String])
    let publicKeyDER = try #require(payload["wi_wpb_enc_pubk"].flatMap { Data(base64Encoded: $0) })
    #expect(throws: Never.self) {
      _ = try P256.KeyAgreement.PublicKey(derRepresentation: publicKeyDER)
    }
    #expect(network.capturedHeaders[WPBConstants.Header.contentDigest] == HTTPSignatureServiceImpl().createContentDigest(for: body))
    #expect(network.capturedHeaders["Signature-Input"]?.contains("\"content-digest\"") == true)
  }

  @Test
  func register_WhenRevocationCodeIsNotEncrypted_ThrowsDecodingFailed() async {
    let network = FakeNetworkManager()
    let sut = makeSUT(network: network)
    network.makeResponse = { _ in try Self.registerResponse(revocationCode: "rev-code-123") }

    await #expect(throws: WPBRepositoryError.decodingFailed) {
      _ = try await sut.register(mdvmToken: "token", authChallenge: "challenge")
    }
  }

  @Test
  func register_WhenJWETypeIsWrong_ThrowsDecodingFailed() async {
    let network = FakeNetworkManager()
    let sut = makeSUT(network: network)
    network.makeResponse = { body in
      try Self.registerResponse(revocationCode: Self.encrypt("rev-code-123", toKeyIn: body, type: "other+jwe"))
    }

    await #expect(throws: WPBRepositoryError.decodingFailed) {
      _ = try await sut.register(mdvmToken: "token", authChallenge: "challenge")
    }
  }

  @Test
  func register_WhenServerReturnsError_ThrowsServerError() async {
    let network = FakeNetworkManager()
    let sut = makeSUT(network: network)

    network.mockResponse = NetworkResponse(
      data: #"{"code":"WPB_REG_ERROR","description":"failed","trace_id":"t-1"}"#.utf8Data,
      headers: nil
    )

    await #expect(
      throws: WPBRepositoryError.serverError(code: "WPB_REG_ERROR", description: "failed", traceID: "t-1")
    ) {
      _ = try await sut.register(mdvmToken: "token", authChallenge: "challenge")
    }
  }

  // MARK: - issueAttestation

  @Test
  func issueAttestation_WhenResponseIsValid_ReturnsWIA() async throws {
    let network = FakeNetworkManager()
    let sut = makeSUT(network: network)

    network.mockResponse = NetworkResponse(
      data: #"{"wpb_wia":"wia-token-xyz"}"#.utf8Data,
      headers: nil
    )

    let result = try await sut.issueAttestation(
      mdvmToken: "token",
      authChallenge: "challenge",
      wbWIID: "wi-id-123",
      wiaPrivateKey: wiaPrivateKey
    )

    #expect(result.wbWIA == "wia-token-xyz")
  }

  @Test
  func issueAttestation_WhenResponseDataIsNil_ThrowsInvalidResponse() async {
    let network = FakeNetworkManager()
    let sut = makeSUT(network: network)
    network.mockResponse = NetworkResponse(data: nil, headers: nil)

    await #expect(throws: WPBRepositoryError.invalidResponse) {
      _ = try await sut.issueAttestation(
        mdvmToken: "token",
        authChallenge: "challenge",
        wbWIID: "wi-id-123",
        wiaPrivateKey: wiaPrivateKey
      )
    }
  }

  // MARK: - response signatures

  @Test
  func register_VerifiesResponseSignatureWithRequestChallenge() async throws {
    let network = FakeNetworkManager()
    network.makeResponse = { try Self.registerResponse(revocationCode: try Self.encrypt("rev1code", toKeyIn: $0)) }
    let verifier = SpyResponseSignatureVerifier()
    let sut = makeSUT(network: network, responseSignatureVerifier: verifier)

    _ = try await sut.register(mdvmToken: "token", authChallenge: "challenge")

    #expect(verifier.calls == [.init(label: "wpb-resp-sig", method: "POST", path: "/v1/wpb/register", authChallenge: "challenge")])
  }

  @Test
  func register_WhenResponseSignatureIsInvalid_ThrowsInvalidResponseSignature() async {
    let network = FakeNetworkManager()
    network.makeResponse = { try Self.registerResponse(revocationCode: try Self.encrypt("rev1code", toKeyIn: $0)) }
    let verifier = SpyResponseSignatureVerifier()
    verifier.error = WPBRepositoryError.invalidResponseSignature
    let sut = makeSUT(network: network, responseSignatureVerifier: verifier)

    await #expect(throws: WPBRepositoryError.invalidResponseSignature) {
      _ = try await sut.register(mdvmToken: "token", authChallenge: "challenge")
    }
  }

  @Test
  func issueAttestation_DoesNotVerifyResponseSignature() async throws {
    let network = FakeNetworkManager()
    network.mockResponse = NetworkResponse(data: #"{"wpb_wia":"wia-token-xyz"}"#.utf8Data, headers: nil)
    let verifier = SpyResponseSignatureVerifier()
    let sut = makeSUT(network: network, responseSignatureVerifier: verifier)

    _ = try await sut.issueAttestation(mdvmToken: "token", authChallenge: "challenge", wbWIID: "wi-id-123", wiaPrivateKey: wiaPrivateKey)

    #expect(verifier.calls.isEmpty)
  }

  // MARK: - deleteAccount

  @Test
  func deleteAccount_WhenResponseIsEmpty_CompletesWithoutThrowing() async throws {
    let network = FakeNetworkManager()
    let sut = makeSUT(network: network)
    network.mockResponse = NetworkResponse(data: Data(), headers: nil)

    try await sut.deleteAccount(mdvmToken: "token", authChallenge: "challenge", wbWIID: "wi-id-123")
  }

  @Test
  func deleteAccount_WhenServerReturnsError_ThrowsServerError() async {
    let network = FakeNetworkManager()
    let sut = makeSUT(network: network)

    network.mockResponse = NetworkResponse(
      data: #"{"code":"WPB_DEL_ERROR","description":"not found","trace_id":"t-2"}"#.utf8Data,
      headers: nil
    )

    await #expect(
      throws: WPBRepositoryError.serverError(code: "WPB_DEL_ERROR", description: "not found", traceID: "t-2")
    ) {
      try await sut.deleteAccount(mdvmToken: "token", authChallenge: "challenge", wbWIID: "wi-id-123")
    }
  }

  // MARK: - Helpers

  private func makeSUT(
    network: FakeNetworkManager = FakeNetworkManager(),
    secureEnclave: FakeSecureEnclaveController = FakeSecureEnclaveController(),
    responseSignatureVerifier: SpyResponseSignatureVerifier = SpyResponseSignatureVerifier()
  ) -> WPBRepositoryImpl {
    WPBRepositoryImpl(
      networkManager: network,
      httpSignatureService: HTTPSignatureServiceImpl(),
      secureEnclaveController: secureEnclave,
      responseSignatureVerifier: responseSignatureVerifier
    )
  }

  private static func registerResponse(revocationCode: String) throws -> NetworkResponse {
    let json = try JSONSerialization.data(withJSONObject: [
      "wpb_wi_id": "wi-id-123",
      "wpb_wi_revocation_code": revocationCode
    ])
    return NetworkResponse(data: json, headers: nil)
  }

  private static func encrypt(
    _ revocationCode: String,
    toKeyIn body: Data?,
    type: String = WPBConstants.JWEType.revocationCode
  ) throws -> String {
    let body = try #require(body)
    let payload = try #require(JSONSerialization.jsonObject(with: body) as? [String: String])
    let der = try #require(payload["wi_wpb_enc_pubk"].flatMap { Data(base64Encoded: $0) })
    let publicKey = try P256.KeyAgreement.PublicKey(derRepresentation: der)
    let attributes: [String: Any] = [
      kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
      kSecAttrKeyClass as String: kSecAttrKeyClassPublic
    ]
    let secKey = try #require(SecKeyCreateWithData(publicKey.x963Representation as CFData, attributes as CFDictionary, nil))
    var header = JWEHeader(keyManagementAlgorithm: .ECDH_ES, contentEncryptionAlgorithm: .A256GCM)
    header.typ = type
    let encrypter = try #require(Encrypter(
      keyManagementAlgorithm: .ECDH_ES,
      contentEncryptionAlgorithm: .A256GCM,
      encryptionKey: try ECPublicKey(publicKey: secKey)
    ))
    return try JWE(header: header, payload: Payload(Data(revocationCode.utf8)), encrypter: encrypter).compactSerializedString
  }

  private static func makePrivateKey() -> SecKey {
    let attributes: [String: Any] = [
      kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
      kSecAttrKeySizeInBits as String: 256
    ]
    var error: Unmanaged<CFError>?
    guard let key = SecKeyCreateRandomKey(attributes as CFDictionary, &error) else {
      fatalError("Failed to create key: \(String(describing: error))")
    }
    return key
  }
}

private final class SpyResponseSignatureVerifier: HTTPResponseSignatureVerifier {
  struct Call: Equatable {
    let label: String
    let method: String
    let path: String
    let authChallenge: String?
  }

  var error: Error?
  private(set) var calls: [Call] = []

  func verify(
    _ response: NetworkResponse,
    label: String,
    method: String,
    path: String,
    authChallenge: String?
  ) throws {
    calls.append(Call(label: label, method: method, path: path, authChallenge: authChallenge))
    if let error { throw error }
  }
}

private final class FakeNetworkManager: NetworkManager {
  var mockResponse: NetworkResponse?
  var makeResponse: ((Data?) throws -> NetworkResponse)?
  var error: Error?
  private(set) var capturedBody: Data?
  private(set) var capturedHeaders: [String: String] = [:]

  func prepare<R: NetworkRequest>(request: R, parameters: [NetworkParameter]?, baseHost: String) async -> URLRequest {
    URLRequest(url: URL(string: "https://example.com")!)
  }

  func execute<R: NetworkRequest>(with request: R, parameters: [NetworkParameter]?) async throws -> NetworkResponse {
    capturedBody = request.body
    capturedHeaders = request.additionalHeaders
    if let error { throw error }
    if let makeResponse { return try makeResponse(request.body) }
    if let mockResponse { return mockResponse }
    throw NetworkError.invalidResponse
  }

  func log(request: URLRequest, responseData: Data?, responseHeader: HTTPURLResponse?) {}
}

private final class FakeSecureEnclaveController: SecureEnclaveController {
  private var stringStorage: [SecureEnclaveKeys: String] = [:]
  var decryptionError: Error?
  private(set) var storeEncryptedCallCount = 0

  func createPrivateKey(with keyTag: SecureEnclaveKeys) -> SecKey? { nil }
  func storePrivateKey(_ privateKey: SecKey, with keyTag: SecureEnclaveKeys) -> Bool { false }
  func retrievePrivateKey(with keyTag: SecureEnclaveKeys) -> SecKey? { nil }
  func deletePrivateKey(with keyTag: SecureEnclaveKeys) -> Bool { true }
  @discardableResult
  func storeStringInKeychain(value: String, keyTag: SecureEnclaveKeys) -> Bool {
    stringStorage[keyTag] = value; return true
  }
  func retrieveStringFromKeychain(keyTag: SecureEnclaveKeys) -> String? { stringStorage[keyTag] }
  // The fake does not actually encrypt; it shares the same backing store as the plain variants.
  func storeEncryptedString(value: String, keyTag: SecureEnclaveKeys) throws {
    storeEncryptedCallCount += 1
    stringStorage[keyTag] = value
  }
  func retrieveDecryptedString(keyTag: SecureEnclaveKeys) throws -> String? {
    if let decryptionError { throw decryptionError }
    return stringStorage[keyTag]
  }
  func deleteKeychainItem(keyTag: SecureEnclaveKeys) { stringStorage.removeValue(forKey: keyTag) }
  func generateECPrivateKey(from pin: String, and salt: String) throws -> SecKey { throw NSError(domain: "unused", code: -1) }
  func generatePublicKey(from privateKey: SecKey) throws -> SecKey { throw NSError(domain: "unused", code: -1) }
  func getOrCreatePrivateKey(with keyTag: SecureEnclaveKeys) throws -> SecKey {
    let attributes: [String: Any] = [kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom, kSecAttrKeySizeInBits as String: 256]
    var error: Unmanaged<CFError>?
    guard let key = SecKeyCreateRandomKey(attributes as CFDictionary, &error) else { throw NSError(domain: "SecKey", code: -1) }
    return key
  }
  func getPublicKeyInfo(from privateKey: SecKey) throws -> PublicKeyInfo {
    guard let publicKey = SecKeyCopyPublicKey(privateKey) else { throw NSError(domain: "SecKey", code: -1) }
    var error: Unmanaged<CFError>?
    guard let derData = SecKeyCopyExternalRepresentation(publicKey, &error) as Data? else { throw NSError(domain: "SecKey", code: -2) }
    return PublicKeyInfo(x963: derData, derBase64: derData.base64EncodedString())
  }
}

private extension String {
  var utf8Data: Data? { data(using: .utf8) }
}
