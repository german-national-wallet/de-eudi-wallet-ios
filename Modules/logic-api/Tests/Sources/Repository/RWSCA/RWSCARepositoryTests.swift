//
//  RWSCARepositoryTests.swift
//  logic-api
//
//  Created by Pankaj Sachdeva on 11.03.26.
//

import Foundation
import Security
import CryptoKit
import Testing
import Cuckoo
import JOSESwift

@testable import logic_api
@testable import logic_business
@testable import logic_test

private func signatures(count: Int) -> ParameterMatcher<[HTTPMessageSignature]> {
  ParameterMatcher { $0.count == count }
}

private func makeValidChallengeData() throws -> Data {
  try JSONEncoder().encode(RWSCAChallengeResponse(rwscaAuthChallenge: "challenge-abc"))
}

private func makeValidRegistrationData() throws -> Data {
  try JSONEncoder().encode(RWSCARegistrationResponse(rwscaAccountID: "account-123"))
}

private func makeValidCreateKeysData() throws -> Data {
  try JSONEncoder().encode(
    RWSCACreateKeysResponse(
      rwscaWIKeys: [
        .init(
          rwscdWIPubk: "MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEpubk",
          rwscaWIWrappedPrvk: "wrapped-prvk-1"
        )
      ],
      rwscaWTE: "mock-wte"
    )
  )
}

private func makeValidSignDataData() throws -> Data {
  try JSONEncoder().encode(
    RWSCASignDataResponse(rwscdKeyBindingSignature: "MEYCIQDmock-signature")
  )
}

private func makeServerErrorData(
  code: String = "ERR_001",
  description: String = "Something went wrong",
  traceID: String = "trace-xyz"
) throws -> Data {
  try JSONEncoder().encode(MDVMErrorResponse(code: code, description: description, traceID: traceID))
}

private func makeMockPrivateKey() -> SecKey {
  let attributes: [String: Any] = [
    kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
    kSecAttrKeySizeInBits as String: 256
  ]
  return SecKeyCreateRandomKey(attributes as CFDictionary, nil)!
}

private func makeSUT(
  networkManager: FakeNetworkManager = FakeNetworkManager(),
  httpSignatureService: MockHTTPSignatureService = makeSigningServiceMock(),
  secureEnclaveController: FakeSecureEnclaveController = FakeSecureEnclaveController(),
  responseSignatureVerifier: HTTPResponseSignatureVerifier = SpyResponseSignatureVerifier()
) -> RWSCARepositoryImpl {
  RWSCARepositoryImpl(
    networkManager: networkManager,
    httpSignatureService: httpSignatureService,
    secureEnclaveController: secureEnclaveController,
    responseSignatureVerifier: responseSignatureVerifier
  )
}

private func makeSigningServiceMock(
  contentDigest: String = "sha-256=:mock-digest:",
  signatureHeaders: [String: String] = [
    MDVMConstants.Header.contentDigest: "sha-256=:mock-digest:",
    MDVMConstants.Header.signatureInput: "rwsca-auth-sig=mock-signature-input",
    MDVMConstants.Header.signature: "rwsca-auth-sig=:mock-signature:"
  ],
  multiSignatureHeaders: [String: String] = [
    MDVMConstants.Header.contentDigest: "sha-256=:mock-digest:",
    MDVMConstants.Header.signatureInput: "rwsca-auth-sig=mock-auth-input,rwsca-pin-sig=mock-pin-input",
    MDVMConstants.Header.signature: "rwsca-auth-sig=:mock-auth-signature:,rwsca-pin-sig=:mock-pin-signature:"
  ]
) -> MockHTTPSignatureService {
  let mock = MockHTTPSignatureService()
  stub(mock) { stub in
    when(stub.createContentDigest(for: any())).thenReturn(contentDigest)
    when(stub.makeSignatureHeaders(context: any(), signatures: signatures(count: 1)))
      .thenReturn(signatureHeaders)
    when(stub.makeSignatureHeaders(context: any(), signatures: signatures(count: 2)))
      .thenReturn(multiSignatureHeaders)
  }
  return mock
}

private func makeTestPinEncryptionKey() throws -> ECPublicKey {
  try ECPublicKey(publicKey: SecKeyCopyPublicKey(makeMockPrivateKey())!, additionalParameters: ["kid": "1"])
}

private func encrypt(_ plaintext: String, toKeyIn publicKeyDERBase64: String, type: String) throws -> String {
  let der = try #require(Data(base64Encoded: publicKeyDERBase64))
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
  return try JWE(header: header, payload: Payload(Data(plaintext.utf8)), encrypter: encrypter).compactSerializedString
}

/// Answers session-start requests like the RWSCA: the token is encrypted to the `wi_rwsca_enc_pubk` sent in the body.
private final class PinSessionNetworkManager: FakeNetworkManager {
  let token = "eyJraWQiOiIxIiwidHlwIjoicndzY2EtcGluLXNlc3Npb24tdG9rZW4iLCJhbGciOiJIUzI1NiJ9.test.signature"
  var jweType = RWSCAConstants.JWEType.pinSessionTokenResponse
  var encryptsToken = true
  private(set) var capturedBody: Data?
  private(set) var capturedHeaders: [String: String] = [:]

  override func execute<R: NetworkRequest>(
    with request: R,
    parameters: [NetworkParameter]?
  ) async throws -> NetworkResponse {
    capturedBody = request.body
    capturedHeaders = request.additionalHeaders
    let body = try #require(request.body)
    let payload = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
    let publicKey = try #require(payload["wi_rwsca_enc_pubk"] as? String)
    let returnedToken = encryptsToken ? try encrypt(token, toKeyIn: publicKey, type: jweType) : token
    return NetworkResponse(
      data: try JSONEncoder().encode(RWSCAPinSessionResponse(rwscaPinSessionToken: returnedToken)),
      headers: nil
    )
  }
}

/// Serves the RWSCA metadata with a key the test holds, and `mockResponse` for every other request.
private final class SignDataNetworkManager: FakeNetworkManager {
  let encryptionPrivateKey = makeMockPrivateKey()
  private(set) var metadataRequestCount = 0
  private(set) var capturedBody: Data?
  private(set) var capturedHeaders: [String: String] = [:]

  override func execute<R: NetworkRequest>(
    with request: R,
    parameters: [NetworkParameter]?
  ) async throws -> NetworkResponse {
    if request is RWSCAWiMetaDataRequest {
      metadataRequestCount += 1
      let key = try ECPublicKey(publicKey: SecKeyCopyPublicKey(encryptionPrivateKey)!, additionalParameters: ["kid": "1"])
      let jwk = try #require(key.jsonString())
      return NetworkResponse(data: Data(#"{"rwsca_wi_enc_pubk":\#(jwk)}"#.utf8), headers: nil)
    }
    capturedBody = request.body
    capturedHeaders = request.additionalHeaders
    return try await super.execute(with: request, parameters: parameters)
  }
}

@Suite("RWSCARepositoryImpl")
struct RWSCARepositoryImplTests {

  @Suite("fetchChallenge")
  struct FetchChallengeTests {

    @Test("returns challenge string on success")
    func success() async throws {
      let network = FakeNetworkManager()
      network.mockResponse = NetworkResponse(data: try makeValidChallengeData(), headers: [:])
      let sut = makeSUT(networkManager: network)

      let result = try await sut.fetchChallenge()

      #expect(result == "challenge-abc")
    }

    @Test("throws invalidResponse when data is nil")
    func nilData() async throws {
      let network = FakeNetworkManager()
      network.mockResponse = NetworkResponse(data: nil, headers: nil)
      let sut = makeSUT(networkManager: network)

      await #expect(throws: RWSCARepositoryError.invalidResponse) {
        try await sut.fetchChallenge()
      }
    }

    @Test("throws decodingFailed when response JSON is malformed")
    func malformedJSON() async throws {
      let network = FakeNetworkManager()
      network.mockResponse = NetworkResponse(data: "not-json".data(using: .utf8), headers: nil)
      let sut = makeSUT(networkManager: network)

      await #expect(throws: RWSCARepositoryError.decodingFailed) {
        try await sut.fetchChallenge()
      }
    }

    @Test("throws serverError when server returns error payload")
    func serverErrorPayload() async throws {
      let network = FakeNetworkManager()
      network.mockResponse = NetworkResponse(data: try makeServerErrorData(
        code: "ERR_001",
        description: "Unauthorized",
        traceID: "trace-xyz"
      ), headers: nil)
      let sut = makeSUT(networkManager: network)

      await #expect(throws: RWSCARepositoryError.serverError(
        code: "ERR_001",
        description: "Unauthorized",
        traceID: "trace-xyz"
      )) {
        try await sut.fetchChallenge()
      }
    }

    @Test("propagates network errors")
    func networkFailure() async throws {
      let network = FakeNetworkManager()
      network.error = URLError(.notConnectedToInternet)
      let sut = makeSUT(networkManager: network)

      await #expect(throws: URLError.self) {
        try await sut.fetchChallenge()
      }
    }
  }

  // MARK: register

  @Suite("fetchPinEncryptionKey")
  struct FetchPinEncryptionKeyTests {

    @Test("fetches the key once and reuses it")
    func fetchesOnce() async throws {
      class SpyNetworkManager: FakeNetworkManager {
        var executeCount = 0
        override func execute<R: NetworkRequest>(
          with request: R,
          parameters: [NetworkParameter]?
        ) async throws -> NetworkResponse {
          executeCount += 1
          return try await super.execute(with: request, parameters: parameters)
        }
      }
      let spy = SpyNetworkManager()
      spy.mockResponse = NetworkResponse(
        data: Data(#"{"rwsca_wi_enc_pubk":{"kty":"EC","crv":"P-256","x":"qQNMuzMT08YiDVgoayr6glNk_uaIQ2DAJli7ybBOJJA","y":"kehDTJKvD16PZ4QRE7Te-Ecm99y8plrLaINnqabvjj8","kid":"1"}}"#.utf8),
        headers: nil
      )
      let sut = makeSUT(networkManager: spy)

      _ = try await sut.fetchPinEncryptionKey()
      _ = try await sut.fetchPinEncryptionKey()

      #expect(spy.executeCount == 1)
    }
  }

  @Suite("register")
  struct RegisterTests {

    @Test("succeeds and saves rwscaAccountId to secure storage")
    func success_savesAccountId() async throws {
      let network = FakeNetworkManager()
      network.mockResponse = NetworkResponse(data: try makeValidRegistrationData(), headers: nil)
      let secureEnclave = FakeSecureEnclaveController()
      let sut = makeSUT(networkManager: network, secureEnclaveController: secureEnclave)

      try await sut.register(
        mdvmToken: "my-token",
        authChallenge: "my-challenge",
        privateKey: makeMockPrivateKey()
      )

      #expect(secureEnclave.retrieveStringFromKeychain(keyTag: .rwscaAccountID) == "account-123")
    }

    @Test("throws invalidResponse when network returns nil data")
    func nilData() async throws {
      let network = FakeNetworkManager()
      network.mockResponse = NetworkResponse(data: nil, headers: nil)
      let sut = makeSUT(networkManager: network)

      await #expect(throws: RWSCARepositoryError.invalidResponse) {
        try await sut.register(
          mdvmToken: "token",
          authChallenge: "challenge",
          privateKey: makeMockPrivateKey()
        )
      }
    }

    @Test("throws serverError when API returns error payload")
    func serverErrorPayload() async throws {
      let network = FakeNetworkManager()
      network.mockResponse = NetworkResponse(data: try makeServerErrorData(
        code: "REG_FAIL",
        description: "Registration denied",
        traceID: "trace-xyz"
      ), headers: nil)
      let sut = makeSUT(networkManager: network)

      await #expect(throws: RWSCARepositoryError.serverError(
        code: "REG_FAIL",
        description: "Registration denied",
        traceID: "trace-xyz"
      )) {
        try await sut.register(
          mdvmToken: "token",
          authChallenge: "challenge",
          privateKey: makeMockPrivateKey()
        )
      }
    }

    @Test("throws decodingFailed when registration response is malformed")
    func malformedRegistrationResponse() async throws {
      let network = FakeNetworkManager()
      network.mockResponse = NetworkResponse(data: "bad-json".data(using: .utf8), headers: nil)
      let sut = makeSUT(networkManager: network)

      await #expect(throws: RWSCARepositoryError.decodingFailed) {
        try await sut.register(
          mdvmToken: "token",
          authChallenge: "challenge",
          privateKey: makeMockPrivateKey()
        )
      }
    }

    @Test("does NOT save account ID when signing fails")
    func noAccountIdOnSigningFailure() async throws {
      let signingService = makeSigningServiceMock()
      stub(signingService) { stub in
        when(
          stub.makeSignatureHeaders(context: any(), signatures: signatures(count: 1))
        ).thenThrow(HTTPMessageSigningError.signingFailed)
      }
      let secureEnclave = FakeSecureEnclaveController()
      let sut = makeSUT(httpSignatureService: signingService, secureEnclaveController: secureEnclave)

      try? await sut.register(
        mdvmToken: "token",
        authChallenge: "challenge",
        privateKey: makeMockPrivateKey()
      )

      #expect(secureEnclave.retrieveStringFromKeychain(keyTag: .rwscaAccountID) == nil)
    }

    @Test("does NOT save account ID when network fails")
    func noAccountIdOnNetworkFailure() async throws {
      let network = FakeNetworkManager()
      network.error = URLError(.timedOut)
      let secureEnclave = FakeSecureEnclaveController()
      let sut = makeSUT(networkManager: network, secureEnclaveController: secureEnclave)

      try? await sut.register(
        mdvmToken: "token",
        authChallenge: "challenge",
        privateKey: makeMockPrivateKey()
      )

      #expect(secureEnclave.retrieveStringFromKeychain(keyTag: .rwscaAccountID) == nil)
    }

    @Test("propagates network errors")
    func networkFailure() async throws {
      let network = FakeNetworkManager()
      network.error = URLError(.timedOut)
      let sut = makeSUT(networkManager: network)

      await #expect(throws: URLError.self) {
        try await sut.register(
          mdvmToken: "token",
          authChallenge: "challenge",
          privateKey: makeMockPrivateKey()
        )
      }
    }
  }

  // MARK: getRWSCAID

  @Suite("getRWSCAID")
  struct GetRWSCAIDTests {

    @Test("returns stored account ID when present")
    func returnsStoredValue() throws {
      let secureEnclave = FakeSecureEnclaveController()
      _ = secureEnclave.storeStringInKeychain(value: "account-999", keyTag: .rwscaAccountID)
      let sut = makeSUT(secureEnclaveController: secureEnclave)

      #expect(try sut.getRWSCAID() == "account-999")
    }

    @Test("returns nil when no account ID is stored")
    func returnsNilWhenMissing() throws {
      let sut = makeSUT(secureEnclaveController: FakeSecureEnclaveController())

      #expect(try sut.getRWSCAID() == nil)
    }

    @Test("returns nil after a failed registration attempt")
    func returnsNilAfterFailedRegistration() async throws {
      let network = FakeNetworkManager()
      network.error = URLError(.timedOut)
      let secureEnclave = FakeSecureEnclaveController()
      let sut = makeSUT(networkManager: network, secureEnclaveController: secureEnclave)

      try? await sut.register(
        mdvmToken: "token",
        authChallenge: "challenge",
        privateKey: makeMockPrivateKey()
      )

      #expect(try sut.getRWSCAID() == nil)
    }

    @Test("returns account ID after successful registration")
    func returnsIDAfterSuccessfulRegistration() async throws {
      let network = FakeNetworkManager()
      network.mockResponse = NetworkResponse(data: try makeValidRegistrationData(), headers: nil)
      let secureEnclave = FakeSecureEnclaveController()
      let sut = makeSUT(networkManager: network, secureEnclaveController: secureEnclave)

      try await sut.register(
        mdvmToken: "token",
        authChallenge: "challenge",
        privateKey: makeMockPrivateKey()
      )

      #expect(try sut.getRWSCAID() == "account-123")
    }

    @Test("throws decryption error when the stored account ID is unreadable")
    func throwsWhenUnreadable() {
      let secureEnclave = FakeSecureEnclaveController()
      _ = secureEnclave.storeStringInKeychain(value: "account-999", keyTag: .rwscaAccountID)
      secureEnclave.decryptionError = SecureEnclaveControllerError.encryptedValueAuthenticationFailed
      let sut = makeSUT(secureEnclaveController: secureEnclave)

      #expect(throws: SecureEnclaveControllerError.encryptedValueAuthenticationFailed) {
        _ = try sut.getRWSCAID()
      }
    }
  }

  @Suite("initializePinAndStartPinSession")
  struct InitializePinAndStartPinSession {

    private func makePinEncryptionKey(from privateKey: SecKey = makeMockPrivateKey()) throws -> ECPublicKey {
      try ECPublicKey(publicKey: SecKeyCopyPublicKey(privateKey)!, additionalParameters: ["kid": "1"])
    }

    private func makeECKey() -> SecKey {
      let attributes: [String: Any] = [
        kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
        kSecAttrKeySizeInBits as String: 256
      ]
      return SecKeyCreateRandomKey(attributes as CFDictionary, nil)!
    }

    // MARK: - Success

    @Test("returns the PIN session token decrypted with the key sent in the body")
    func success_returnsDecryptedToken() async throws {
      let network = PinSessionNetworkManager()
      let sut = makeSUT(networkManager: network)

      let response = try await sut.initializePinAndStartPinSession(
        mdvmToken: "mock-mdvm-token",
        challenge: "mock-challenge",
        rwscaID: "mock-rwsca-id",
        pinPrivateKey: makeECKey(),
        mdvmPrivateKey: makeECKey(),
        pinEncryptionKey: makePinEncryptionKey()
      )

      #expect(response.rwscaPinSessionToken == network.token)
    }

    @Test("throws decodingFailed when the PIN session token is not encrypted")
    func plainToken_throwsDecodingFailed() async throws {
      let network = PinSessionNetworkManager()
      network.encryptsToken = false
      let sut = makeSUT(networkManager: network)

      await #expect(throws: RWSCARepositoryError.decodingFailed) {
        try await sut.initializePinAndStartPinSession(
          mdvmToken: "token",
          challenge: "challenge",
          rwscaID: "id",
          pinPrivateKey: makeECKey(),
          mdvmPrivateKey: makeECKey(),
          pinEncryptionKey: makePinEncryptionKey()
        )
      }
    }

    @Test("throws decodingFailed when the JWE type is wrong")
    func wrongJWEType_throwsDecodingFailed() async throws {
      let network = PinSessionNetworkManager()
      network.jweType = RWSCAConstants.JWEType.pinSignature
      let sut = makeSUT(networkManager: network)

      await #expect(throws: RWSCARepositoryError.decodingFailed) {
        try await sut.initializePinAndStartPinSession(
          mdvmToken: "token",
          challenge: "challenge",
          rwscaID: "id",
          pinPrivateKey: makeECKey(),
          mdvmPrivateKey: makeECKey(),
          pinEncryptionKey: makePinEncryptionKey()
        )
      }
    }

    @Test("encrypts the PIN public key to the PIN encryption key")
    func success_encryptsPinPublicKey() async throws {
      let spy = PinSessionNetworkManager()
      let sut = makeSUT(networkManager: spy)
      let pinPrivateKey = makeECKey()
      let recipientPrivateKey = makeECKey()

      _ = try await sut.initializePinAndStartPinSession(
        mdvmToken: "token",
        challenge: "challenge",
        rwscaID: "id",
        pinPrivateKey: pinPrivateKey,
        mdvmPrivateKey: makeECKey(),
        pinEncryptionKey: makePinEncryptionKey(from: recipientPrivateKey)
      )

      let capturedPayload = try JSONDecoder().decode(
        RWSCAInitializePinAndStartPinSessionPayload.self,
        from: spy.capturedBody!
      )
      let jwe = try JWE(compactSerialization: capturedPayload.wiRwscaPinPubk)
      let decrypter = try #require(Decrypter(
        keyManagementAlgorithm: .ECDH_ES,
        contentEncryptionAlgorithm: .A256GCM,
        decryptionKey: try ECPrivateKey(privateKey: recipientPrivateKey)
      ))
      let pinPublicKey = SecKeyCopyExternalRepresentation(SecKeyCopyPublicKey(pinPrivateKey)!, nil)! as Data
      #expect(jwe.header.typ == RWSCAConstants.JWEType.pinPublicKey)
      #expect(jwe.header.kid == "1")
      #expect(try jwe.decrypt(using: decrypter).data() == P256.Signing.PublicKey(x963Representation: pinPublicKey).derRepresentation)
    }

    @Test("sends both rwsca-auth-sig and rwsca-pin-sig in Signature header")
    func success_sendsBothSignatures() async throws {
      let spy = PinSessionNetworkManager()
      let signingService = makeSigningServiceMock(
        multiSignatureHeaders: [
          MDVMConstants.Header.signature: "rwsca-auth-sig=:mock-auth-signature:,rwsca-pin-sig=:mock-pin-signature:"
        ]
      )
      let sut = makeSUT(networkManager: spy, httpSignatureService: signingService)


      _ = try await sut.initializePinAndStartPinSession(
        mdvmToken: "token",
        challenge: "challenge",
        rwscaID: "rwsca-id",
        pinPrivateKey: makeECKey(),
        mdvmPrivateKey: makeECKey(),
        pinEncryptionKey: makePinEncryptionKey()
      )

      let signatureHeader = spy.capturedHeaders[MDVMConstants.Header.signature] ?? ""
      #expect(signatureHeader.contains(RWSCAConstants.Signature.nameAuthSig))
      #expect(signatureHeader.contains(RWSCAConstants.Signature.namePinSig))
    }

    @Test("sends Content-Digest header")
    func success_sendsContentDigest() async throws {
      let spy = PinSessionNetworkManager()
      let signingService = makeSigningServiceMock(
        multiSignatureHeaders: [
          MDVMConstants.Header.contentDigest: "sha-256=:mock-digest:"
        ]
      )
      let sut = makeSUT(networkManager: spy, httpSignatureService: signingService)

      _ = try await sut.initializePinAndStartPinSession(
        mdvmToken: "token",
        challenge: "challenge",
        rwscaID: "rwsca-id",
        pinPrivateKey: makeECKey(),
        mdvmPrivateKey: makeECKey(),
        pinEncryptionKey: makePinEncryptionKey()
      )

      #expect(spy.capturedHeaders[MDVMConstants.Header.contentDigest] != nil)
    }

    // MARK: - Failures

    @Test("throws signingFailed when signature service throws")
    func signingFails_throwsSigningFailed() async throws {
      let signingService = makeSigningServiceMock()
      stub(signingService) { stub in
        when(
          stub.makeSignatureHeaders(context: any(), signatures: signatures(count: 2))
        ).thenThrow(HTTPMessageSigningError.signingFailed)
      }
      let sut = makeSUT(httpSignatureService: signingService)

      await #expect(throws: RWSCARepositoryError.signingFailed) {
        try await sut.initializePinAndStartPinSession(
          mdvmToken: "token",
          challenge: "challenge",
          rwscaID: "id",
          pinPrivateKey: makeECKey(),
          mdvmPrivateKey: makeECKey(),
          pinEncryptionKey: makePinEncryptionKey()
        )
      }
    }

    @Test("maps missing signed header errors from signature service")
    func missingSignedHeader_throwsRepositoryError() async throws {
      let signingService = makeSigningServiceMock()
      stub(signingService) { stub in
        when(
          stub.makeSignatureHeaders(context: any(), signatures: signatures(count: 2))
        ).thenThrow(HTTPMessageSigningError.missingSignedHeader("content-digest"))
      }
      let sut = makeSUT(httpSignatureService: signingService)

      await #expect(throws: RWSCARepositoryError.missingSignedHeader("content-digest")) {
        try await sut.initializePinAndStartPinSession(
          mdvmToken: "token",
          challenge: "challenge",
          rwscaID: "id",
          pinPrivateKey: makeECKey(),
          mdvmPrivateKey: makeECKey(),
          pinEncryptionKey: makePinEncryptionKey()
        )
      }
    }

    @Test("throws invalidResponse when network returns nil data")
    func nilData_throwsInvalidResponse() async throws {
      let network = FakeNetworkManager()
      network.mockResponse = NetworkResponse(data: nil, headers: nil)
      let sut = makeSUT(networkManager: network)

      await #expect(throws: RWSCARepositoryError.invalidResponse) {
        try await sut.initializePinAndStartPinSession(
          mdvmToken: "token",
          challenge: "challenge",
          rwscaID: "id",
          pinPrivateKey: makeECKey(),
          mdvmPrivateKey: makeECKey(),
          pinEncryptionKey: makePinEncryptionKey()
        )
      }
    }

    @Test("throws serverError when API returns error payload")
    func serverError_throwsServerError() async throws {
      let network = FakeNetworkManager()
      network.mockResponse = NetworkResponse(data: try JSONEncoder().encode(
        MDVMErrorResponse(code: "MALFORMED_PIN_PUB_KEY", description: "Bad key", traceID: "trace-1")
      ), headers: nil)
      let sut = makeSUT(networkManager: network)

      await #expect(throws: RWSCARepositoryError.serverError(
        code: "MALFORMED_PIN_PUB_KEY",
        description: "Bad key",
        traceID: "trace-1"
      )) {
        try await sut.initializePinAndStartPinSession(
          mdvmToken: "token",
          challenge: "challenge",
          rwscaID: "id",
          pinPrivateKey: makeECKey(),
          mdvmPrivateKey: makeECKey(),
          pinEncryptionKey: makePinEncryptionKey()
        )
      }
    }

    @Test("throws a PIN verification error with the remaining tries when the PIN is wrong")
    func wrongPin_throwsPinVerificationErrorWithTryCounter() async throws {
      let network = FakeNetworkManager()
      let body = #"{"code":"PIN_VERIFICATION_FAILED","description":"wrong PIN","trace_id":"trace-1","try_counter":1}"#
      network.mockResponse = NetworkResponse(data: Data(body.utf8), headers: nil)
      let sut = makeSUT(networkManager: network)

      await #expect(throws: RWSCAPinVerificationError(
        backendError: .serverError(code: "PIN_VERIFICATION_FAILED", description: "wrong PIN", traceID: "trace-1"),
        tryCounter: 1
      )) {
        try await sut.initializePinAndStartPinSession(
          mdvmToken: "token",
          challenge: "challenge",
          rwscaID: "id",
          pinPrivateKey: makeECKey(),
          mdvmPrivateKey: makeECKey(),
          pinEncryptionKey: makePinEncryptionKey()
        )
      }
    }

    @Test("throws decodingFailed when response is malformed JSON")
    func malformedResponse_throwsDecodingFailed() async throws {
      let network = FakeNetworkManager()
      network.mockResponse = NetworkResponse(data: "not-json".data(using: .utf8), headers: nil)
      let sut = makeSUT(networkManager: network)

      await #expect(throws: RWSCARepositoryError.decodingFailed) {
        try await sut.initializePinAndStartPinSession(
          mdvmToken: "token",
          challenge: "challenge",
          rwscaID: "id",
          pinPrivateKey: makeECKey(),
          mdvmPrivateKey: makeECKey(),
          pinEncryptionKey: makePinEncryptionKey()
        )
      }
    }

    @Test("propagates network errors")
    func networkFailure_propagates() async throws {
      let network = FakeNetworkManager()
      network.error = URLError(.timedOut)
      let sut = makeSUT(networkManager: network)

      await #expect(throws: URLError.self) {
        try await sut.initializePinAndStartPinSession(
          mdvmToken: "token",
          challenge: "challenge",
          rwscaID: "id",
          pinPrivateKey: makeECKey(),
          mdvmPrivateKey: makeECKey(),
          pinEncryptionKey: makePinEncryptionKey()
        )
      }
    }

  }

  @Suite("startPinSession")
  struct StartPinSession {

    private func startPinSession(
      network: PinSessionNetworkManager,
      httpSignatureService: HTTPSignatureService = makeSigningServiceMock()
    ) async throws -> RWSCAPinSessionResponse {
      let sut = RWSCARepositoryImpl(
        networkManager: network,
        httpSignatureService: httpSignatureService,
        secureEnclaveController: FakeSecureEnclaveController(),
        responseSignatureVerifier: SpyResponseSignatureVerifier()
      )
      return try await sut.startPinSession(
        mdvmToken: "token",
        challenge: "challenge",
        privateKey: makeMockPrivateKey(),
        pinPrivateKey: makeMockPrivateKey(),
        rwscaID: "rwsca-id",
        pinEncryptionKey: try makeTestPinEncryptionKey()
      )
    }

    @Test("returns the PIN session token decrypted with the key sent in the body")
    func success_returnsDecryptedToken() async throws {
      let network = PinSessionNetworkManager()

      let response = try await startPinSession(network: network)

      #expect(response.rwscaPinSessionToken == network.token)
    }

    @Test("covers the JSON body with content-digest in both signatures")
    func success_signsBody() async throws {
      let network = PinSessionNetworkManager()

      _ = try await startPinSession(network: network, httpSignatureService: HTTPSignatureServiceImpl())

      let body = try #require(network.capturedBody)
      let payload = try JSONDecoder().decode(RWSCAStartPinSessionPayload.self, from: body)
      let signatureInput = try #require(network.capturedHeaders[RWSCAConstants.Header.signatureInput])
      #expect(Data(base64Encoded: payload.wiRwscaEncPubk) != nil)
      #expect(network.capturedHeaders[RWSCAConstants.Header.contentDigest] == HTTPSignatureServiceImpl().createContentDigest(for: body))
      #expect(network.capturedHeaders[RWSCAConstants.Header.contentType] == RWSCAConstants.Header.ContentType.json)
      #expect(signatureInput.components(separatedBy: "\"content-digest\"").count == 3)
    }

    @Test("throws decodingFailed when the PIN session token is not encrypted")
    func plainToken_throwsDecodingFailed() async throws {
      let network = PinSessionNetworkManager()
      network.encryptsToken = false

      await #expect(throws: RWSCARepositoryError.decodingFailed) {
        _ = try await startPinSession(network: network)
      }
    }

    @Test("throws decodingFailed when the JWE type is wrong")
    func wrongJWEType_throwsDecodingFailed() async throws {
      let network = PinSessionNetworkManager()
      network.jweType = RWSCAConstants.JWEType.pinSignature

      await #expect(throws: RWSCARepositoryError.decodingFailed) {
        _ = try await startPinSession(network: network)
      }
    }
  }

  @Suite("createKeys")
  struct CreateKeysTests {

    private func makePayload() -> RWSCACreateKeysPayload {
      RWSCACreateKeysPayload(numberOfKeys: 2, ppCNonce: "issuer-nonce")
    }

    @Test("returns RWSCACreateKeysResponse on success")
    func success_returnsResponse() async throws {
      let network = FakeNetworkManager()
      network.mockResponse = NetworkResponse(data: try makeValidCreateKeysData(), headers: nil)
      let sut = makeSUT(networkManager: network)

      let response = try await sut.createKeys(
        mdvmToken: "mdvm-token",
        challenge: "challenge",
        rwscaID: "rwsca-id",
        mdvmPrivateKey: makeMockPrivateKey(),
        payload: makePayload()
      )

      #expect(response.rwscaWIKeys.count == 1)
      #expect(response.rwscaWIKeys.first?.rwscaWIWrappedPrvk == "wrapped-prvk-1")
      #expect(response.rwscaWTE == "mock-wte")
    }

    @Test("encodes payload as request body")
    func success_encodesPayloadAsBody() async throws {
      class SpyNetworkManager: FakeNetworkManager {
        var capturedBody: Data?
        override func execute<R: NetworkRequest>(
          with request: R,
          parameters: [NetworkParameter]?
        ) async throws -> NetworkResponse {
          capturedBody = (request as? RWSCACreateKeysRequest)?.body
          return try await super.execute(with: request, parameters: parameters)
        }
      }

      let spy = SpyNetworkManager()
      spy.mockResponse = NetworkResponse(data: try makeValidCreateKeysData(), headers: nil)
      let payload = makePayload()
      let sut = makeSUT(networkManager: spy)

      _ = try await sut.createKeys(
        mdvmToken: "mdvm-token",
        challenge: "challenge",
        rwscaID: "rwsca-id",
        mdvmPrivateKey: makeMockPrivateKey(),
        payload: payload
      )

      let capturedPayload = try JSONDecoder().decode(RWSCACreateKeysPayload.self, from: spy.capturedBody!)
      #expect(capturedPayload == payload)
    }

    @Test("sends signed headers with content digest")
    func success_sendsSignedHeaders() async throws {
      class SpyNetworkManager: FakeNetworkManager {
        var capturedHeaders: [String: String] = [:]
        override func execute<R: NetworkRequest>(
          with request: R,
          parameters: [NetworkParameter]?
        ) async throws -> NetworkResponse {
          capturedHeaders = (request as? RWSCACreateKeysRequest)?.additionalHeaders ?? [:]
          return try await super.execute(with: request, parameters: parameters)
        }
      }

      let spy = SpyNetworkManager()
      spy.mockResponse = NetworkResponse(data: try makeValidCreateKeysData(), headers: nil)
      let signingService = makeSigningServiceMock(
        signatureHeaders: [
          MDVMConstants.Header.contentDigest: "sha-256=:mock-digest:",
          MDVMConstants.Header.signatureInput: "rwsca-auth-sig=mock-signature-input",
          MDVMConstants.Header.signature: "rwsca-auth-sig=:mock-signature:"
        ]
      )
      let sut = makeSUT(networkManager: spy, httpSignatureService: signingService)

      _ = try await sut.createKeys(
        mdvmToken: "mdvm-token",
        challenge: "challenge",
        rwscaID: "rwsca-id",
        mdvmPrivateKey: makeMockPrivateKey(),
        payload: makePayload()
      )

      #expect(spy.capturedHeaders[MDVMConstants.Header.contentDigest] != nil)
      #expect(spy.capturedHeaders[MDVMConstants.Header.signatureInput]?.contains(RWSCAConstants.Signature.nameAuthSig) == true)
      #expect(spy.capturedHeaders[MDVMConstants.Header.signature]?.contains(RWSCAConstants.Signature.nameAuthSig) == true)
    }

    @Test("maps signature service errors")
    func signingFails_throwsSigningFailed() async throws {
      let signingService = makeSigningServiceMock()
      stub(signingService) { stub in
        when(
          stub.makeSignatureHeaders(context: any(), signatures: signatures(count: 1))
        ).thenThrow(HTTPMessageSigningError.signingFailed)
      }
      let sut = makeSUT(httpSignatureService: signingService)

      await #expect(throws: RWSCARepositoryError.signingFailed) {
        try await sut.createKeys(
          mdvmToken: "mdvm-token",
          challenge: "challenge",
          rwscaID: "rwsca-id",
          mdvmPrivateKey: makeMockPrivateKey(),
          payload: makePayload()
        )
      }
    }

    @Test("throws invalidResponse when network returns nil data")
    func nilData_throwsInvalidResponse() async throws {
      let network = FakeNetworkManager()
      network.mockResponse = NetworkResponse(data: nil, headers: nil)
      let sut = makeSUT(networkManager: network)

      await #expect(throws: RWSCARepositoryError.invalidResponse) {
        try await sut.createKeys(
          mdvmToken: "mdvm-token",
          challenge: "challenge",
          rwscaID: "rwsca-id",
          mdvmPrivateKey: makeMockPrivateKey(),
          payload: makePayload()
        )
      }
    }

    @Test("throws serverError when API returns error payload")
    func serverError_throwsServerError() async throws {
      let network = FakeNetworkManager()
      network.mockResponse = NetworkResponse(data: try makeServerErrorData(
        code: "CREATE_FAIL",
        description: "Create denied",
        traceID: "trace-create"
      ), headers: nil)
      let sut = makeSUT(networkManager: network)

      await #expect(throws: RWSCARepositoryError.serverError(
        code: "CREATE_FAIL",
        description: "Create denied",
        traceID: "trace-create"
      )) {
        try await sut.createKeys(
          mdvmToken: "mdvm-token",
          challenge: "challenge",
          rwscaID: "rwsca-id",
          mdvmPrivateKey: makeMockPrivateKey(),
          payload: makePayload()
        )
      }
    }

    @Test("propagates network errors")
    func networkFailure_propagates() async throws {
      let network = FakeNetworkManager()
      network.error = URLError(.timedOut)
      let sut = makeSUT(networkManager: network)

      await #expect(throws: URLError.self) {
        try await sut.createKeys(
          mdvmToken: "mdvm-token",
          challenge: "challenge",
          rwscaID: "rwsca-id",
          mdvmPrivateKey: makeMockPrivateKey(),
          payload: makePayload()
        )
      }
    }
  }

  @Suite("signData")
  struct SignDataTests {

    private func makePayload() -> RWSCASignDataPayload {
      RWSCASignDataPayload(
        rwscaWIWrappedPrvk: "wrapped-prvk",
        wiKeyBindingDataHash: "binding-hash"
      )
    }

    private func signData(
      network: SignDataNetworkManager,
      httpSignatureService: HTTPSignatureService = makeSigningServiceMock()
    ) async throws -> RWSCASignDataResponse {
      let sut = RWSCARepositoryImpl(
        networkManager: network,
        httpSignatureService: httpSignatureService,
        secureEnclaveController: FakeSecureEnclaveController(),
        responseSignatureVerifier: SpyResponseSignatureVerifier()
      )
      return try await sut.signData(
        mdvmToken: "mdvm-token",
        challenge: "challenge",
        rwscaID: "rwsca-id",
        pinSessionToken: "pin-session-token",
        mdvmPrivateKey: makeMockPrivateKey(),
        payload: makePayload()
      )
    }

    @Test("returns RWSCASignDataResponse on success")
    func success_returnsResponse() async throws {
      let network = SignDataNetworkManager()
      network.mockResponse = NetworkResponse(data: try makeValidSignDataData(), headers: nil)

      let response = try await signData(network: network)

      #expect(response.rwscdKeyBindingSignature == "MEYCIQDmock-signature")
    }

    @Test("sends the PIN session token in the body, encrypted to the metadata key")
    func success_encryptsPinSessionTokenIntoBody() async throws {
      let network = SignDataNetworkManager()
      network.mockResponse = NetworkResponse(data: try makeValidSignDataData(), headers: nil)

      _ = try await signData(network: network)

      let payload = try JSONDecoder().decode(RWSCASignDataPayload.self, from: try #require(network.capturedBody))
      let jwe = try JWE(compactSerialization: try #require(payload.rwscaPinSessionToken))
      let decrypter = try #require(Decrypter(
        keyManagementAlgorithm: .ECDH_ES,
        contentEncryptionAlgorithm: .A256GCM,
        decryptionKey: try ECPrivateKey(privateKey: network.encryptionPrivateKey)
      ))
      #expect(payload.rwscaWIWrappedPrvk == "wrapped-prvk")
      #expect(payload.wiKeyBindingDataHash == "binding-hash")
      #expect(jwe.header.typ == RWSCAConstants.JWEType.pinSessionTokenRequest)
      #expect(jwe.header.kid == "1")
      #expect(String(data: try jwe.decrypt(using: decrypter).data(), encoding: .utf8) == "pin-session-token")
    }

    @Test("does not send or sign the PIN session token header")
    func success_doesNotSendPinSessionTokenHeader() async throws {
      let network = SignDataNetworkManager()
      network.mockResponse = NetworkResponse(data: try makeValidSignDataData(), headers: nil)

      _ = try await signData(network: network, httpSignatureService: HTTPSignatureServiceImpl())

      let signatureInput = try #require(network.capturedHeaders[RWSCAConstants.Header.signatureInput])
      #expect(network.capturedHeaders.keys.contains { $0.lowercased() == "rwsca-pin-session-token" } == false)
      #expect(signatureInput.contains("rwsca-pin-session-token") == false)
      #expect(signatureInput.contains("\"content-digest\""))
    }

    @Test("drops the cached encryption key on UNKNOWN_ENCRYPTION_KID")
    func unknownEncryptionKid_refetchesKey() async throws {
      let network = SignDataNetworkManager()
      network.mockResponse = NetworkResponse(
        data: try makeServerErrorData(code: RWSCAServerErrorCode.unknownEncryptionKid),
        headers: nil
      )
      let sut = makeSUT(networkManager: network)

      for _ in 0..<2 {
        _ = try? await sut.signData(
          mdvmToken: "mdvm-token",
          challenge: "challenge",
          rwscaID: "rwsca-id",
          pinSessionToken: "pin-session-token",
          mdvmPrivateKey: makeMockPrivateKey(),
          payload: makePayload()
        )
      }

      #expect(network.metadataRequestCount == 2)
    }

    @Test("maps missing signed header errors")
    func missingSignedHeader_throwsRepositoryError() async throws {
      let signingService = makeSigningServiceMock()
      stub(signingService) { stub in
        when(
          stub.makeSignatureHeaders(context: any(), signatures: signatures(count: 1))
        ).thenThrow(HTTPMessageSigningError.missingSignedHeader("content-digest"))
      }

      await #expect(throws: RWSCARepositoryError.missingSignedHeader("content-digest")) {
        _ = try await signData(network: SignDataNetworkManager(), httpSignatureService: signingService)
      }
    }

    @Test("throws decodingFailed when response is malformed JSON")
    func malformedResponse_throwsDecodingFailed() async throws {
      let network = SignDataNetworkManager()
      network.mockResponse = NetworkResponse(data: "not-json".data(using: .utf8), headers: nil)

      await #expect(throws: RWSCARepositoryError.decodingFailed) {
        _ = try await signData(network: network)
      }
    }

    @Test("throws invalidResponse when network returns nil data")
    func nilData_throwsInvalidResponse() async throws {
      let network = SignDataNetworkManager()
      network.mockResponse = NetworkResponse(data: nil, headers: nil)

      await #expect(throws: RWSCARepositoryError.invalidResponse) {
        _ = try await signData(network: network)
      }
    }

    @Test("throws serverError when API returns error payload")
    func serverError_throwsServerError() async throws {
      let network = SignDataNetworkManager()
      network.mockResponse = NetworkResponse(data: try makeServerErrorData(
        code: "SIGN_FAIL",
        description: "Sign denied",
        traceID: "trace-sign"
      ), headers: nil)

      await #expect(throws: RWSCARepositoryError.serverError(
        code: "SIGN_FAIL",
        description: "Sign denied",
        traceID: "trace-sign"
      )) {
        _ = try await signData(network: network)
      }
    }

    @Test("propagates network errors")
    func networkFailure_propagates() async throws {
      let network = SignDataNetworkManager()
      network.error = URLError(.timedOut)

      await #expect(throws: URLError.self) {
        _ = try await signData(network: network)
      }
    }
  }

  @Suite("deleteAccount")
  struct DeleteAccountTests {

    @Test("succeeds on 204 no-content response and clears local RWSCA state")
    func success_clearsStoredState() async throws {
      let network = FakeNetworkManager()
      network.mockResponse = NetworkResponse(data: nil, headers: nil)
      let secureEnclave = FakeSecureEnclaveController()
      _ = secureEnclave.storeStringInKeychain(value: "account-123", keyTag: .rwscaAccountID)
      let sut = makeSUT(networkManager: network, secureEnclaveController: secureEnclave)

      try await sut.deleteAccount(
        mdvmToken: "mdvm-token",
        challenge: "challenge",
        rwscaID: "account-123",
        mdvmPrivateKey: makeMockPrivateKey()
      )

      #expect(try sut.getRWSCAID() == nil)
    }

    @Test("sends delete signature headers")
    func success_sendsDeleteSignatureHeaders() async throws {
      class SpyNetworkManager: FakeNetworkManager {
        var capturedHeaders: [String: String] = [:]
        override func execute<R: NetworkRequest>(
          with request: R,
          parameters: [NetworkParameter]?
        ) async throws -> NetworkResponse {
          capturedHeaders = (request as? RWSCADeleteAccountRequest)?.additionalHeaders ?? [:]
          return try await super.execute(with: request, parameters: parameters)
        }
      }

      let spy = SpyNetworkManager()
      spy.mockResponse = NetworkResponse(data: nil, headers: nil)
      let signingService = makeSigningServiceMock(
        signatureHeaders: [
          MDVMConstants.Header.signatureInput: "rwsca-auth-sig=mock-signature-input",
          MDVMConstants.Header.signature: "rwsca-auth-sig=:mock-signature:"
        ]
      )
      let sut = makeSUT(networkManager: spy, httpSignatureService: signingService)

      try await sut.deleteAccount(
        mdvmToken: "mdvm-token",
        challenge: "challenge",
        rwscaID: "account-123",
        mdvmPrivateKey: makeMockPrivateKey()
      )

      #expect(spy.capturedHeaders[MDVMConstants.Header.signature]?.contains(RWSCAConstants.Signature.nameAuthSig) == true)
      #expect(spy.capturedHeaders[MDVMConstants.Header.signatureInput] != nil)
    }

    @Test("throws serverError when API returns an error payload")
    func serverError_throwsServerError() async throws {
      let network = FakeNetworkManager()
      network.mockResponse = NetworkResponse(data: try makeServerErrorData(
        code: "DELETE_FAIL",
        description: "Delete denied",
        traceID: "trace-delete"
      ), headers: nil)
      let secureEnclave = FakeSecureEnclaveController()
      _ = secureEnclave.storeStringInKeychain(value: "account-123", keyTag: .rwscaAccountID)
      let sut = makeSUT(networkManager: network, secureEnclaveController: secureEnclave)

      await #expect(throws: RWSCARepositoryError.serverError(
        code: "DELETE_FAIL",
        description: "Delete denied",
        traceID: "trace-delete"
      )) {
        try await sut.deleteAccount(
          mdvmToken: "mdvm-token",
          challenge: "challenge",
          rwscaID: "account-123",
          mdvmPrivateKey: makeMockPrivateKey()
        )
      }

      #expect(try sut.getRWSCAID() == "account-123")
    }

    @Test("throws signingFailed when signature service throws")
    func signingFailure_throwsSigningFailed() async throws {
      let signingService = makeSigningServiceMock()
      stub(signingService) { stub in
        when(
          stub.makeSignatureHeaders(context: any(), signatures: signatures(count: 1))
        ).thenThrow(HTTPMessageSigningError.signingFailed)
      }
      let sut = makeSUT(httpSignatureService: signingService)

      await #expect(throws: RWSCARepositoryError.signingFailed) {
        try await sut.deleteAccount(
          mdvmToken: "mdvm-token",
          challenge: "challenge",
          rwscaID: "account-123",
          mdvmPrivateKey: makeMockPrivateKey()
        )
      }
    }

    @Test("propagates network errors")
    func networkFailure_propagates() async throws {
      let network = FakeNetworkManager()
      network.error = URLError(.timedOut)
      let sut = makeSUT(networkManager: network)

      await #expect(throws: URLError.self) {
        try await sut.deleteAccount(
          mdvmToken: "mdvm-token",
          challenge: "challenge",
          rwscaID: "account-123",
          mdvmPrivateKey: makeMockPrivateKey()
        )
      }
    }
  }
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
    stringStorage[keyTag] = value
    return true
  }

  func retrieveStringFromKeychain(keyTag: SecureEnclaveKeys) -> String? {
    stringStorage[keyTag]
  }

  // The fake does not actually encrypt; it shares the same backing store as the plain variants.
  func storeEncryptedString(value: String, keyTag: SecureEnclaveKeys) throws {
    storeEncryptedCallCount += 1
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
    PublicKeyInfo(x963: SecKeyCopyExternalRepresentation(SecKeyCopyPublicKey(privateKey)!, nil)! as Data, derBase64: "")
  }
}

@Suite("RWSCARepositoryImpl response signatures")
struct RWSCARepositoryResponseSignatureTests {

  private let metadata = Data(#"{"rwsca_wi_enc_pubk":{"kty":"EC","crv":"P-256","x":"qQNMuzMT08YiDVgoayr6glNk_uaIQ2DAJli7ybBOJJA","y":"kehDTJKvD16PZ4QRE7Te-Ecm99y8plrLaINnqabvjj8","kid":"1"}}"#.utf8)

  @Test("verifies the metadata response without a challenge")
  func metadata_isVerified() async throws {
    let network = FakeNetworkManager()
    network.mockResponse = NetworkResponse(data: metadata, headers: nil)
    let verifier = SpyResponseSignatureVerifier()
    let sut = makeSUT(networkManager: network, responseSignatureVerifier: verifier)

    _ = try await sut.fetchPinEncryptionKey()

    #expect(verifier.calls == [
      .init(label: "rwsca-resp-sig", method: "GET", path: "/v2/rwsca/wiMetaData", authChallenge: nil)
    ])
  }

  @Test("does not cache the key when the metadata signature is invalid")
  func metadata_invalidSignature_isNotCached() async throws {
    let network = FakeNetworkManager()
    network.mockResponse = NetworkResponse(data: metadata, headers: nil)
    let verifier = SpyResponseSignatureVerifier()
    verifier.error = RWSCARepositoryError.invalidResponseSignature
    let sut = makeSUT(networkManager: network, responseSignatureVerifier: verifier)

    await #expect(throws: RWSCARepositoryError.invalidResponseSignature) {
      _ = try await sut.fetchPinEncryptionKey()
    }
    verifier.error = nil
    _ = try await sut.fetchPinEncryptionKey()

    #expect(verifier.calls.count == 2)
  }

  @Test("verifies the initializePinAndStartPinSession response with the request challenge")
  func initializePinAndStartPinSession_isVerified() async throws {
    let verifier = SpyResponseSignatureVerifier()
    let sut = makeSUT(networkManager: PinSessionNetworkManager(), responseSignatureVerifier: verifier)

    _ = try await sut.initializePinAndStartPinSession(
      mdvmToken: "token",
      challenge: "challenge-1",
      rwscaID: "id",
      pinPrivateKey: makeMockPrivateKey(),
      mdvmPrivateKey: makeMockPrivateKey(),
      pinEncryptionKey: try makeTestPinEncryptionKey()
    )

    #expect(verifier.calls == [
      .init(
        label: "rwsca-resp-sig",
        method: "POST",
        path: "/v2/rwsca/initializePinAndStartPinSession",
        authChallenge: "challenge-1"
      )
    ])
  }

  @Test("verifies the startPinSession response with the request challenge")
  func startPinSession_isVerified() async throws {
    let verifier = SpyResponseSignatureVerifier()
    let sut = makeSUT(networkManager: PinSessionNetworkManager(), responseSignatureVerifier: verifier)

    _ = try await sut.startPinSession(
      mdvmToken: "token",
      challenge: "challenge-1",
      privateKey: makeMockPrivateKey(),
      pinPrivateKey: makeMockPrivateKey(),
      rwscaID: "id",
      pinEncryptionKey: try makeTestPinEncryptionKey()
    )

    #expect(verifier.calls == [
      .init(label: "rwsca-resp-sig", method: "POST", path: "/v2/rwsca/startPinSession", authChallenge: "challenge-1")
    ])
  }

  @Test("throws invalidResponseSignature instead of using an unsigned session start response")
  func startPinSession_invalidSignature_throws() async throws {
    let verifier = SpyResponseSignatureVerifier()
    verifier.error = RWSCARepositoryError.invalidResponseSignature
    let sut = makeSUT(networkManager: PinSessionNetworkManager(), responseSignatureVerifier: verifier)

    await #expect(throws: RWSCARepositoryError.invalidResponseSignature) {
      _ = try await sut.startPinSession(
        mdvmToken: "token",
        challenge: "challenge-1",
        privateKey: makeMockPrivateKey(),
        pinPrivateKey: makeMockPrivateKey(),
        rwscaID: "id",
        pinEncryptionKey: try makeTestPinEncryptionKey()
      )
    }
  }
}
