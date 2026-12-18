//
//  MDVMRepositoryTests.swift
//  logic-api
//
//  Created by Tamas Dancsi on 18.02.26.
//

import Foundation
import Security
import Testing

@testable import logic_api
@testable import logic_business
@testable import logic_test

struct MDVMRepositoryTests {

  @Test
  func register_WhenResponseIsValid_SavesRegistration() async throws {
    let mockNetworkManager = FakeNetworkManager()
    let secureEnclaveController = FakeSecureEnclaveController()
    let sut: MDVMRepository = MDVMRepositoryImpl(
      networkManager: mockNetworkManager,
      httpSignatureService: HTTPSignatureServiceImpl(),
      secureEnclaveController: secureEnclaveController,
      responseSignatureVerifier: SpyResponseSignatureVerifier()
    )

    let responseData = """
      {
        "mdvm_wi_id": "mdvm-id-123",
        "mdvm_token": "mdvm-token-xyz"
      }
      """.data(using: .utf8)
    mockNetworkManager.mockResponse = NetworkResponse(data: responseData, headers: nil)

    let payload = MDVMRegistrationPayload(
      wiDeviceClass: MDVMDeviceClass(
        systemVersion: "18.0",
        model: "iPhone",
        hardwareModel: "iPhone17,1",
        osVersion: "Version 18.0",
        appVersion: "1.0.0",
        appBuild: "1"
      ),
      wiMDVMAuthPubk: "public-key",
      papDeviceCheckAttestation: "attestation",
      papDeviceCheckAssertion: "assertion"
    )

    try await sut.register(
      payload: payload,
      challenge: makeChallenge(),
      skipIntegrityChecks: false,
      privateKey: makePrivateKey()
    )

    #expect(try sut.getStoredRegistration() == MDVMStoredRegistration(mdvmWIID: "mdvm-id-123", mdvmToken: "mdvm-token-xyz"))
  }

  @Test
  func register_WhenTokenCannotBeStored_ThrowsAndClearsRegistration() async throws {
    let mockNetworkManager = FakeNetworkManager()
    let secureEnclaveController = FakeSecureEnclaveController()
    secureEnclaveController.storeStringInKeychain(value: "old-mdvm-id", keyTag: .mdvmWIID)
    secureEnclaveController.storeStringInKeychain(value: "old-mdvm-token", keyTag: .mdvmToken)
    secureEnclaveController.failingStoreKeyTag = .mdvmToken
    let sut: MDVMRepository = MDVMRepositoryImpl(
      networkManager: mockNetworkManager,
      httpSignatureService: HTTPSignatureServiceImpl(),
      secureEnclaveController: secureEnclaveController,
      responseSignatureVerifier: SpyResponseSignatureVerifier()
    )

    let responseData = """
      {
        "mdvm_wi_id": "mdvm-id-123",
        "mdvm_token": "mdvm-token-xyz"
      }
      """.data(using: .utf8)
    mockNetworkManager.mockResponse = NetworkResponse(data: responseData, headers: nil)

    let payload = MDVMRegistrationPayload(
      wiDeviceClass: MDVMDeviceClass(
        systemVersion: "18.0",
        model: "iPhone",
        hardwareModel: "iPhone17,1",
        osVersion: "Version 18.0",
        appVersion: "1.0.0",
        appBuild: "1"
      ),
      wiMDVMAuthPubk: "public-key",
      papDeviceCheckAttestation: "attestation",
      papDeviceCheckAssertion: "assertion"
    )

    await #expect(throws: SecureEnclaveControllerError.keychainWriteFailed) {
      try await sut.register(
        payload: payload,
        challenge: makeChallenge(),
        skipIntegrityChecks: false,
        privateKey: makePrivateKey()
      )
    }

    #expect(secureEnclaveController.retrieveStringFromKeychain(keyTag: .mdvmWIID) == nil)
    #expect(secureEnclaveController.retrieveStringFromKeychain(keyTag: .mdvmToken) == nil)
  }

  @Test
  func register_WhenWIIDCannotBeStored_ThrowsAndKeepsPreviousRegistration() async throws {
    let mockNetworkManager = FakeNetworkManager()
    let secureEnclaveController = FakeSecureEnclaveController()
    secureEnclaveController.storeStringInKeychain(value: "old-mdvm-id", keyTag: .mdvmWIID)
    secureEnclaveController.storeStringInKeychain(value: "old-mdvm-token", keyTag: .mdvmToken)
    secureEnclaveController.failingStoreKeyTag = .mdvmWIID
    let sut: MDVMRepository = MDVMRepositoryImpl(
      networkManager: mockNetworkManager,
      httpSignatureService: HTTPSignatureServiceImpl(),
      secureEnclaveController: secureEnclaveController,
      responseSignatureVerifier: SpyResponseSignatureVerifier()
    )

    let responseData = """
      {
        "mdvm_wi_id": "mdvm-id-123",
        "mdvm_token": "mdvm-token-xyz"
      }
      """.data(using: .utf8)
    mockNetworkManager.mockResponse = NetworkResponse(data: responseData, headers: nil)

    let payload = MDVMRegistrationPayload(
      wiDeviceClass: MDVMDeviceClass(
        systemVersion: "18.0",
        model: "iPhone",
        hardwareModel: "iPhone17,1",
        osVersion: "Version 18.0",
        appVersion: "1.0.0",
        appBuild: "1"
      ),
      wiMDVMAuthPubk: "public-key",
      papDeviceCheckAttestation: "attestation",
      papDeviceCheckAssertion: "assertion"
    )

    await #expect(throws: SecureEnclaveControllerError.keychainWriteFailed) {
      try await sut.register(
        payload: payload,
        challenge: makeChallenge(),
        skipIntegrityChecks: false,
        privateKey: makePrivateKey()
      )
    }

    #expect(try sut.getStoredRegistration() == MDVMStoredRegistration(mdvmWIID: "old-mdvm-id", mdvmToken: "old-mdvm-token"))
  }

  @Test
  func renew_WhenResponseIsValid_UpdatesStoredToken() async throws {
    let mockNetworkManager = FakeNetworkManager()
    let secureEnclaveController = FakeSecureEnclaveController()
    secureEnclaveController.storeStringInKeychain(value: "mdvm-id-123", keyTag: .mdvmWIID)
    secureEnclaveController.storeStringInKeychain(value: "old-token", keyTag: .mdvmToken)

    let sut: MDVMRepository = MDVMRepositoryImpl(
      networkManager: mockNetworkManager,
      httpSignatureService: HTTPSignatureServiceImpl(),
      secureEnclaveController: secureEnclaveController,
      responseSignatureVerifier: SpyResponseSignatureVerifier()
    )

    let responseData = """
      {
        "mdvm_token": "new-mdvm-token"
      }
      """.data(using: .utf8)
    mockNetworkManager.mockResponse = NetworkResponse(data: responseData, headers: nil)

    let payload = MDVMRenewalPayload(
      wiDeviceClass: MDVMDeviceClass(
        systemVersion: "18.0",
        model: "iPhone",
        hardwareModel: "iPhone17,1",
        osVersion: "Version 18.0",
        appVersion: "1.0.0",
        appBuild: "1"
      ),
      papDeviceCheckAssertion: "assertion"
    )

    try await sut.renew(
      payload: payload,
      mdvmWIID: "mdvm-id-123",
      challenge: makeChallenge(),
      skipIntegrityChecks: false,
      privateKey: makePrivateKey()
    )

    #expect(try sut.getStoredRegistration() == MDVMStoredRegistration(mdvmWIID: "mdvm-id-123", mdvmToken: "new-mdvm-token"))
  }

  @Test
  func fetchChallenge_WhenResponseDataIsMissing_ThrowsInvalidResponse() async {
    let mockNetworkManager = FakeNetworkManager()
    let sut = makeSUT(networkManager: mockNetworkManager)
    mockNetworkManager.mockResponse = NetworkResponse(data: nil, headers: nil)

    await #expect(throws: MDVMRepositoryError.invalidResponse) {
      _ = try await sut.fetchChallenge(payload: MDVMChallengePayload(wiRASPSymkKid: "rasp-kid"))
    }
  }

  @Test
  func fetchChallenge_WhenResponseIsValid_ReturnsBothChallenges() async throws {
    let mockNetworkManager = MockNetworkManager()
    let sut = makeSUT(networkManager: mockNetworkManager)
    let responseData = """
      {
        "mdvm_auth_challenge": "auth-challenge",
        "mdvm_rasp_challenge": "rasp-challenge"
      }
      """.data(using: .utf8)
    stub(mockNetworkManager) { mock in
      when(mock.execute(with: any(MDVMChallengeRequest.self), parameters: any()))
        .thenReturn(NetworkResponse(data: responseData, headers: nil))
    }

    let result = try await sut.fetchChallenge(payload: MDVMChallengePayload(wiRASPSymkKid: "rasp-kid"))

    #expect(result == MDVMChallenge(mdvmAuthChallenge: "auth-challenge", mdvmRaspChallenge: "rasp-challenge"))
  }

  @Test
  func fetchChallenge_WhenRASPChallengeIsMissing_ReturnsNilRASPChallenge() async throws {
    let mockNetworkManager = MockNetworkManager()
    let sut = makeSUT(networkManager: mockNetworkManager)
    let responseData = """
      {
        "mdvm_auth_challenge": "auth-challenge"
      }
      """.data(using: .utf8)
    stub(mockNetworkManager) { mock in
      when(mock.execute(with: any(MDVMChallengeRequest.self), parameters: any()))
        .thenReturn(NetworkResponse(data: responseData, headers: nil))
    }

    let result = try await sut.fetchChallenge(payload: MDVMChallengePayload(wiRASPSymkKid: "rasp-kid"))

    #expect(result == MDVMChallenge(mdvmAuthChallenge: "auth-challenge", mdvmRaspChallenge: nil))
  }

  @Test
  func fetchChallenge_SendsKeyIDAsJSONBody() async throws {
    let mockNetworkManager = MockNetworkManager()
    let sut: MDVMRepository = MDVMRepositoryImpl(
      networkManager: mockNetworkManager,
      httpSignatureService: HTTPSignatureServiceImpl(),
      secureEnclaveController: FakeSecureEnclaveController(),
      responseSignatureVerifier: SpyResponseSignatureVerifier()
    )
    let responseData = """
      {
        "mdvm_auth_challenge": "auth-challenge"
      }
      """.data(using: .utf8)
    stub(mockNetworkManager) { mock in
      when(mock.execute(with: any(MDVMChallengeRequest.self), parameters: any()))
        .thenReturn(NetworkResponse(data: responseData, headers: nil))
    }

    _ = try await sut.fetchChallenge(payload: MDVMChallengePayload(wiRASPSymkKid: "rasp-kid"))

    let captor = ArgumentCaptor<MDVMChallengeRequest>()
    verify(mockNetworkManager).execute(with: captor.capture(), parameters: any())
    let request = try #require(captor.value)
    let body = try #require(request.body)
    let json = try #require(try JSONSerialization.jsonObject(with: body) as? [String: String])
    #expect(json == ["wi_rasp_symk_kid": "rasp-kid"])
    #expect(request.additionalHeaders == ["Content-Type": "application/json"])
  }

  @Test
  func register_WhenServerReturnsBusinessError_ThrowsMappedServerError() async {
    let mockNetworkManager = FakeNetworkManager()
    let secureEnclaveController = FakeSecureEnclaveController()
    let sut: MDVMRepository = MDVMRepositoryImpl(
      networkManager: mockNetworkManager,
      httpSignatureService: HTTPSignatureServiceImpl(),
      secureEnclaveController: secureEnclaveController,
      responseSignatureVerifier: SpyResponseSignatureVerifier()
    )

    let errorData = """
      {
        "code": "MDVM_REGISTER_ERROR",
        "description": "registration failed",
        "trace_id": "trace-123"
      }
      """.data(using: .utf8)
    mockNetworkManager.mockResponse = NetworkResponse(data: errorData, headers: nil)

    let payload = MDVMRegistrationPayload(
      wiDeviceClass: MDVMDeviceClass(
        systemVersion: "18.0",
        model: "iPhone",
        hardwareModel: "iPhone17,1",
        osVersion: "Version 18.0",
        appVersion: "1.0.0",
        appBuild: "1"
      ),
      wiMDVMAuthPubk: "public-key",
      papDeviceCheckAttestation: "attestation",
      papDeviceCheckAssertion: "assertion"
    )

    await #expect(
      throws: MDVMRepositoryError.serverError(
        code: "MDVM_REGISTER_ERROR",
        description: "registration failed",
        traceID: "trace-123"
      )
    ) {
      try await sut.register(
        payload: payload,
        challenge: makeChallenge(),
        skipIntegrityChecks: false,
        privateKey: makePrivateKey()
      )
    }
  }

  @Test
  func getStoredRegistration_WhenNoStoredValuesExist_ReturnsNil() throws {
    let mockNetworkManager = FakeNetworkManager()
    let secureEnclaveController = FakeSecureEnclaveController()
    let sut: MDVMRepository = MDVMRepositoryImpl(
      networkManager: mockNetworkManager,
      httpSignatureService: HTTPSignatureServiceImpl(),
      secureEnclaveController: secureEnclaveController,
      responseSignatureVerifier: SpyResponseSignatureVerifier()
    )

    #expect(try sut.getStoredRegistration() == nil)
  }

  @Test
  func getStoredRegistration_WhenTokenAndWIIDExist_ReturnsStoredRegistration() throws {
    let mockNetworkManager = FakeNetworkManager()
    let secureEnclaveController = FakeSecureEnclaveController()
    secureEnclaveController.storeStringInKeychain(value: "mdvm-token", keyTag: .mdvmToken)
    secureEnclaveController.storeStringInKeychain(value: "mdvm-wi-id", keyTag: .mdvmWIID)

    let sut: MDVMRepository = MDVMRepositoryImpl(
      networkManager: mockNetworkManager,
      httpSignatureService: HTTPSignatureServiceImpl(),
      secureEnclaveController: secureEnclaveController,
      responseSignatureVerifier: SpyResponseSignatureVerifier()
    )

    #expect(try sut.getStoredRegistration() == MDVMStoredRegistration(mdvmWIID: "mdvm-wi-id", mdvmToken: "mdvm-token"))
  }

  @Test
  func getStoredRegistration_WhenStoredValueIsUnreadable_ThrowsDecryptionError() {
    let secureEnclaveController = FakeSecureEnclaveController()
    secureEnclaveController.storeStringInKeychain(value: "mdvm-token", keyTag: .mdvmToken)
    secureEnclaveController.storeStringInKeychain(value: "mdvm-wi-id", keyTag: .mdvmWIID)
    secureEnclaveController.decryptionError = SecureEnclaveControllerError.encryptedValueAuthenticationFailed
    let sut: MDVMRepository = MDVMRepositoryImpl(
      networkManager: FakeNetworkManager(),
      httpSignatureService: HTTPSignatureServiceImpl(),
      secureEnclaveController: secureEnclaveController,
      responseSignatureVerifier: SpyResponseSignatureVerifier()
    )

    #expect(throws: SecureEnclaveControllerError.encryptedValueAuthenticationFailed) {
      _ = try sut.getStoredRegistration()
    }
    // Fail-close: the unreadable value is never written back as plaintext.
    #expect(secureEnclaveController.storeEncryptedCallCount == 0)
  }

  private func makePrivateKey() -> SecKey {
    let attributes: [String: Any] = [
      kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
      kSecAttrKeySizeInBits as String: 256
    ]
    var error: Unmanaged<CFError>?
    guard let key = SecKeyCreateRandomKey(attributes as CFDictionary, &error) else {
      fatalError("Failed to create test key: \(String(describing: error))")
    }
    return key
  }

  @Test
  func fetchChallenge_WhenKeyIDIsNil_SendsAnEmptyJSONObject() async throws {
    let mockNetworkManager = MockNetworkManager()
    let sut = makeSUT(networkManager: mockNetworkManager)
    let response = #"{"mdvm_auth_challenge": "auth-challenge"}"#
    stubResponse(response, for: MDVMChallengeRequest.self, on: mockNetworkManager)

    _ = try await sut.fetchChallenge(payload: MDVMChallengePayload(wiRASPSymkKid: nil))

    let request = try capturedRequest(MDVMChallengeRequest.self, on: mockNetworkManager)
    #expect(try jsonBody(request.body).isEmpty)
  }

  @Test
  func fetchChallenge_WhenAuthChallengeIsMissing_ThrowsDecodingFailed() async {
    let mockNetworkManager = MockNetworkManager()
    let sut = makeSUT(networkManager: mockNetworkManager)
    let response = #"{"mdvm_rasp_challenge": "rasp-challenge"}"#
    stubResponse(response, for: MDVMChallengeRequest.self, on: mockNetworkManager)

    await #expect(throws: MDVMRepositoryError.decodingFailed) {
      _ = try await sut.fetchChallenge(payload: MDVMChallengePayload(wiRASPSymkKid: "rasp-kid"))
    }
  }

  @Test
  func register_WhenPayloadHasRASPFields_SendsThemNextToTheAuthChallengeHeader() async throws {
    let mockNetworkManager = MockNetworkManager()
    let sut = makeSUT(networkManager: mockNetworkManager)
    let response = #"{"mdvm_wi_id": "mdvm-id-123", "mdvm_token": "mdvm-token-xyz"}"#
    stubResponse(response, for: MDVMRegisterRequest.self, on: mockNetworkManager)

    try await sut.register(
      payload: .fixture(wiRASPSymkKid: "rasp-kid", wiRASPResponse: "rasp-response"),
      challenge: makeChallenge(),
      skipIntegrityChecks: false,
      privateKey: makePrivateKey()
    )

    let request = try capturedRequest(MDVMRegisterRequest.self, on: mockNetworkManager)
    let json = try jsonBody(request.body)
    #expect(json["wi_rasp_symk_kid"] as? String == "rasp-kid")
    #expect(json["wi_rasp_response"] as? String == "rasp-response")
    // The RASP challenge must never replace the signed auth challenge
    #expect(request.additionalHeaders["auth-challenge"] == "challenge-value")
  }

  @Test
  func register_WhenPayloadHasNoRASPFields_OmitsThemFromTheBody() async throws {
    let mockNetworkManager = MockNetworkManager()
    let sut = makeSUT(networkManager: mockNetworkManager)
    let response = #"{"mdvm_wi_id": "mdvm-id-123", "mdvm_token": "mdvm-token-xyz"}"#
    stubResponse(response, for: MDVMRegisterRequest.self, on: mockNetworkManager)

    try await sut.register(
      payload: .fixture(),
      challenge: makeChallenge(),
      skipIntegrityChecks: false,
      privateKey: makePrivateKey()
    )

    let json = try jsonBody(capturedRequest(MDVMRegisterRequest.self, on: mockNetworkManager).body)
    #expect(json["wi_rasp_symk_kid"] == nil)
    #expect(json["wi_rasp_response"] == nil)
  }

  @Test
  func renew_WhenPayloadHasRASPFields_SendsThemNextToTheAuthChallengeHeader() async throws {
    let mockNetworkManager = MockNetworkManager()
    let sut = makeSUT(networkManager: mockNetworkManager)
    stubResponse(#"{"mdvm_token": "mdvm-token-xyz"}"#, for: MDVMRenewalRequest.self, on: mockNetworkManager)

    try await sut.renew(
      payload: .fixture(wiRASPSymkKid: "rasp-kid", wiRASPResponse: "rasp-response"),
      mdvmWIID: "mdvm-id-123",
      challenge: makeChallenge(),
      skipIntegrityChecks: false,
      privateKey: makePrivateKey()
    )

    let request = try capturedRequest(MDVMRenewalRequest.self, on: mockNetworkManager)
    let json = try jsonBody(request.body)
    #expect(json["wi_rasp_symk_kid"] as? String == "rasp-kid")
    #expect(json["wi_rasp_response"] as? String == "rasp-response")
    #expect(request.additionalHeaders["auth-challenge"] == "challenge-value")
  }

  @Test
  func renew_VerifiesResponseSignatureWithRequestChallenge() async throws {
    let mockNetworkManager = FakeNetworkManager()
    mockNetworkManager.mockResponse = NetworkResponse(data: Data(#"{"mdvm_token": "new-mdvm-token"}"#.utf8), headers: nil)
    let verifier = SpyResponseSignatureVerifier()
    let sut = MDVMRepositoryImpl(
      networkManager: mockNetworkManager,
      httpSignatureService: HTTPSignatureServiceImpl(),
      secureEnclaveController: FakeSecureEnclaveController(),
      responseSignatureVerifier: verifier
    )

    try await sut.renew(
      payload: .fixture(),
      mdvmWIID: "mdvm-id-123",
      challenge: makeChallenge(),
      skipIntegrityChecks: false,
      privateKey: makePrivateKey()
    )

    #expect(verifier.calls == [
      .init(label: "mdvm-resp-sig", method: "POST", path: "/v1/mdvm/ios/renewal", authChallenge: "challenge-value")
    ])
  }

  @Test
  func renew_WhenResponseSignatureIsInvalid_ThrowsAndKeepsStoredToken() async throws {
    let mockNetworkManager = FakeNetworkManager()
    mockNetworkManager.mockResponse = NetworkResponse(data: Data(#"{"mdvm_token": "new-mdvm-token"}"#.utf8), headers: nil)
    let secureEnclaveController = FakeSecureEnclaveController()
    secureEnclaveController.storeStringInKeychain(value: "mdvm-id-123", keyTag: .mdvmWIID)
    secureEnclaveController.storeStringInKeychain(value: "old-token", keyTag: .mdvmToken)
    let verifier = SpyResponseSignatureVerifier()
    verifier.error = MDVMRepositoryError.invalidResponseSignature
    let sut = MDVMRepositoryImpl(
      networkManager: mockNetworkManager,
      httpSignatureService: HTTPSignatureServiceImpl(),
      secureEnclaveController: secureEnclaveController,
      responseSignatureVerifier: verifier
    )

    await #expect(throws: MDVMRepositoryError.invalidResponseSignature) {
      try await sut.renew(
        payload: .fixture(),
        mdvmWIID: "mdvm-id-123",
        challenge: makeChallenge(),
        skipIntegrityChecks: false,
        privateKey: makePrivateKey()
      )
    }
    #expect(try sut.getStoredRegistration() == MDVMStoredRegistration(mdvmWIID: "mdvm-id-123", mdvmToken: "old-token"))
  }

  @Test
  func renew_WhenRevokedErrorIsNotSigned_ThrowsInvalidResponseSignatureInsteadOfRevoked() async {
    let mockNetworkManager = FakeNetworkManager()
    let revoked = #"{"code": "ACCOUNT_REVOKED", "description": "revoked", "trace_id": "trace-123"}"#
    mockNetworkManager.mockResponse = NetworkResponse(data: Data(revoked.utf8), headers: nil, statusCode: 403)
    let verifier = SpyResponseSignatureVerifier()
    verifier.error = MDVMRepositoryError.invalidResponseSignature
    let sut = MDVMRepositoryImpl(
      networkManager: mockNetworkManager,
      httpSignatureService: HTTPSignatureServiceImpl(),
      secureEnclaveController: FakeSecureEnclaveController(),
      responseSignatureVerifier: verifier
    )

    await #expect(throws: MDVMRepositoryError.invalidResponseSignature) {
      try await sut.renew(
        payload: .fixture(),
        mdvmWIID: "mdvm-id-123",
        challenge: makeChallenge(),
        skipIntegrityChecks: false,
        privateKey: makePrivateKey()
      )
    }
  }

  // MARK: - Helpers

  private func makeChallenge() -> MDVMChallenge {
    .init(mdvmAuthChallenge: "challenge-value", mdvmRaspChallenge: "rasp-challenge-value")
  }

  private func makeSUT(networkManager: NetworkManager) -> MDVMRepository {
    MDVMRepositoryImpl(
      networkManager: networkManager,
      httpSignatureService: HTTPSignatureServiceImpl(),
      secureEnclaveController: FakeSecureEnclaveController(),
      responseSignatureVerifier: SpyResponseSignatureVerifier()
    )
  }

  private func stubResponse<R: NetworkRequest>(_ json: String, for type: R.Type, on mock: MockNetworkManager) {
    stub(mock) { stubbing in
      when(stubbing.execute(with: any(type), parameters: any()))
        .thenReturn(NetworkResponse(data: Data(json.utf8), headers: nil))
    }
  }

  private func capturedRequest<R: NetworkRequest>(_ type: R.Type, on mock: MockNetworkManager) throws -> R {
    let captor = ArgumentCaptor<R>()
    verify(mock).execute(with: captor.capture(), parameters: any())
    return try #require(captor.value)
  }

  private func jsonBody(_ body: Data?) throws -> [String: Any] {
    let body = try #require(body)
    return try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
  }
}

private final class FakeSecureEnclaveController: SecureEnclaveController {
  private var stringStorage: [SecureEnclaveKeys: String] = [:]
  var decryptionError: Error?
  var failingStoreKeyTag: SecureEnclaveKeys?
  private(set) var storeEncryptedCallCount = 0

  func createPrivateKey(with keyTag: SecureEnclaveKeys) -> SecKey? { nil }
  func storePrivateKey(_ privateKey: SecKey, with keyTag: SecureEnclaveKeys) -> Bool { false }
  func retrievePrivateKey(with keyTag: SecureEnclaveKeys) -> SecKey? { nil }
  func deletePrivateKey(with keyTag: SecureEnclaveKeys) -> Bool { true }

  @discardableResult
  func storeStringInKeychain(value: String, keyTag: SecureEnclaveKeys) -> Bool {
    stringStorage[keyTag] = value
    return true
  }

  func retrieveStringFromKeychain(keyTag: SecureEnclaveKeys) -> String? {
    stringStorage[keyTag]
  }

  // The fake does not actually encrypt; it shares the same backing store as the plain variants.
  func storeEncryptedString(value: String, keyTag: SecureEnclaveKeys) throws {
    storeEncryptedCallCount += 1
    if keyTag == failingStoreKeyTag { throw SecureEnclaveControllerError.keychainWriteFailed }
    stringStorage[keyTag] = value
  }

  func retrieveDecryptedString(keyTag: SecureEnclaveKeys) throws -> String? {
    if let decryptionError { throw decryptionError }
    return stringStorage[keyTag]
  }

  func deleteKeychainItem(keyTag: SecureEnclaveKeys) {
    stringStorage.removeValue(forKey: keyTag)
  }

  func generateECPrivateKey(from pin: String, and salt: String) throws -> SecKey {
    throw NSError(domain: "unused", code: -1)
  }

  func generatePublicKey(from privateKey: SecKey) throws -> SecKey {
    throw NSError(domain: "unused", code: -1)
  }

  func getOrCreatePrivateKey(with keyTag: SecureEnclaveKeys) throws -> SecKey {
    throw NSError(domain: "unused", code: -1)
  }

  func getPublicKeyInfo(from privateKey: SecKey) throws -> PublicKeyInfo {
    throw NSError(domain: "unused", code: -1)
  }
}

extension MDVMDeviceClass {
  static func fixture() -> MDVMDeviceClass {
    MDVMDeviceClass(
      systemVersion: "18.0",
      model: "iPhone",
      hardwareModel: "iPhone17,1",
      osVersion: "Version 18.0",
      appVersion: "1.0.0",
      appBuild: "1"
    )
  }
}

extension MDVMRegistrationPayload {
  static func fixture(wiRASPSymkKid: String? = nil, wiRASPResponse: String? = nil) -> MDVMRegistrationPayload {
    MDVMRegistrationPayload(
      wiDeviceClass: .fixture(),
      wiMDVMAuthPubk: "public-key",
      papDeviceCheckAttestation: "attestation",
      papDeviceCheckAssertion: "assertion",
      wiRASPSymkKid: wiRASPSymkKid,
      wiRASPResponse: wiRASPResponse
    )
  }
}

extension MDVMRenewalPayload {
  static func fixture(wiRASPSymkKid: String? = nil, wiRASPResponse: String? = nil) -> MDVMRenewalPayload {
    MDVMRenewalPayload(
      wiDeviceClass: .fixture(),
      papDeviceCheckAssertion: "assertion",
      wiRASPSymkKid: wiRASPSymkKid,
      wiRASPResponse: wiRASPResponse
    )
  }
}
