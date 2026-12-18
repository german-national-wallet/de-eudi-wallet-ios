//
//  RWSCARepository.swift
//  logic-api
//

import Foundation
import Security
import CryptoKit
import JOSESwift
import logic_business

/// Endpoint documentation for each method: see `wiki/backend-api.md`.
public protocol RWSCARepository {
  func fetchChallenge() async throws -> String

  func fetchPinEncryptionKey() async throws -> ECPublicKey

  func register(mdvmToken: String, authChallenge: String, privateKey: SecKey) async throws

  func getRWSCAID() throws -> String?

  func startPinSession(mdvmToken: String, challenge: String, privateKey: SecKey, pinPrivateKey: SecKey, rwscaID: String, pinEncryptionKey: ECPublicKey) async throws -> RWSCAPinSessionResponse

  func initializePinAndStartPinSession(mdvmToken: String, challenge: String, rwscaID: String, pinPrivateKey: SecKey, mdvmPrivateKey: SecKey, pinEncryptionKey: ECPublicKey) async throws -> RWSCAPinSessionResponse

  func createKeys(mdvmToken: String, challenge: String, rwscaID: String, mdvmPrivateKey: SecKey, payload: RWSCACreateKeysPayload) async throws -> RWSCACreateKeysResponse

  func signData(mdvmToken: String, challenge: String, rwscaID: String, pinSessionToken: String, mdvmPrivateKey: SecKey, payload: RWSCASignDataPayload) async throws -> RWSCASignDataResponse

  func deleteAccount(mdvmToken: String, challenge: String, rwscaID: String, mdvmPrivateKey: SecKey) async throws
}

public final class RWSCARepositoryImpl: RWSCARepository {

  private let networkManager: NetworkManager
  private let httpSignatureService: HTTPSignatureService
  private let secureEnclaveController: SecureEnclaveController
  private let responseSignatureVerifier: HTTPResponseSignatureVerifier
  private let logger: Logging?
  private let lock = NSLock()
  /// Caching the rwsca public key for pin public key encryption during app run to only fetch it once
  private var cachedPinEncryptionKey: ECPublicKey?

  init(
    networkManager: NetworkManager,
    httpSignatureService: HTTPSignatureService,
    secureEnclaveController: SecureEnclaveController,
    responseSignatureVerifier: HTTPResponseSignatureVerifier,
    logger: Logging? = nil
  ) {
    self.networkManager = networkManager
    self.httpSignatureService = httpSignatureService
    self.secureEnclaveController = secureEnclaveController
    self.responseSignatureVerifier = responseSignatureVerifier
    self.logger = logger
  }

  public func fetchChallenge() async throws -> String {
    let result = try await networkManager.execute(with: RWSCAChallengeRequest(), parameters: nil)
    return try (decodeResponse(from: result.data) as RWSCAChallengeResponse).rwscaAuthChallenge
  }

  public func fetchPinEncryptionKey() async throws -> ECPublicKey {
    if let key = lock.withLock({ cachedPinEncryptionKey }) { return key }
    let result = try await networkManager.execute(with: RWSCAWiMetaDataRequest(), parameters: nil)
    try verifyResponseSignature(
      of: result,
      method: NetworkMethod.GET.rawValue,
      path: RWSCAConstants.Path.wiMetaData,
      authChallenge: nil
    )
    let key = try (decodeResponse(from: result.data) as RWSCAWiMetaDataResponse).rwscaWiEncPubk
    lock.withLock { cachedPinEncryptionKey = key }
    return key
  }

  public func register(mdvmToken: String, authChallenge: String, privateKey: SecKey) async throws {
    let headers = try makeSignatureHeaders(
      context: HTTPMessageSigningContext(
        method: RWSCAConstants.Header.Method.post,
        path: RWSCAConstants.Path.register,
        headers: [
          RWSCAConstants.Header.authChallenge: authChallenge,
          RWSCAConstants.Header.mdvmToken: mdvmToken
        ],
        contentTypeHeader: nil
      ),
      signatures: [
        HTTPMessageSignature(
          name: RWSCAConstants.Signature.nameAuthSig,
          keyID: RWSCAConstants.Signature.keyID,
          algorithm: RWSCAConstants.Signature.algorithm,
          fields: RWSCAConstants.Signature.registerFields,
          privateKey: privateKey
        )
      ]
    )

    let result = try await networkManager.execute(
      with: RWSCARegisterRequest(additionalHeaders: headers),
      parameters: nil
    )

    let response: RWSCARegistrationResponse = try decodeResponse(from: result.data)
    try secureEnclaveController.storeEncryptedString(
      value: response.rwscaAccountID,
      keyTag: .rwscaAccountID
    )
  }

  public func startPinSession(mdvmToken: String, challenge: String, privateKey: SecKey, pinPrivateKey: SecKey, rwscaID: String, pinEncryptionKey: ECPublicKey) async throws -> RWSCAPinSessionResponse {
    let decrypter = EphemeralJWEDecrypter()
    let body = try JSONEncoder().encode(RWSCAStartPinSessionPayload(wiRwscaEncPubk: decrypter.publicKeyDERBase64))
    let contentDigest = httpSignatureService.createContentDigest(for: body)
    let headers = try makeSignatureHeaders(
      context: HTTPMessageSigningContext(
        method: RWSCAConstants.Header.Method.post,
        path: RWSCAConstants.Path.startPinSession,
        headers: [
          RWSCAConstants.Header.authChallenge: challenge,
          RWSCAConstants.Header.mdvmToken: mdvmToken,
          RWSCAConstants.Header.rwscaAccountId: rwscaID,
          RWSCAConstants.Header.contentDigest: contentDigest
        ],
        contentTypeHeader: HTTPHeader(
          name: RWSCAConstants.Header.contentType,
          value: RWSCAConstants.Header.ContentType.json
        )
      ),
      signatures: [
        HTTPMessageSignature(
          name: RWSCAConstants.Signature.nameAuthSig,
          keyID: RWSCAConstants.Signature.keyID,
          algorithm: RWSCAConstants.Signature.algorithm,
          fields: RWSCAConstants.Signature.startPinSessionFields,
          privateKey: privateKey
        ),
        HTTPMessageSignature(
          name: RWSCAConstants.Signature.namePinSig,
          keyID: RWSCAConstants.Signature.keyIDPin,
          algorithm: RWSCAConstants.Signature.algorithm,
          fields: RWSCAConstants.Signature.startPinSessionFields,
          privateKey: pinPrivateKey,
          encryptSignature: { try Data(self.encrypt($0, type: RWSCAConstants.JWEType.pinSignature, with: pinEncryptionKey).utf8) }
        )
      ]
    )

    let result = try await networkManager.execute(
      with: RWSCAPinSessionRequest(
        body: body,
        additionalHeaders: headers,
        path: RWSCAConstants.Path.startPinSession
      ),
      parameters: nil
    )
    try verifyResponseSignature(of: result, path: RWSCAConstants.Path.startPinSession, authChallenge: challenge)

    let response: RWSCAPinSessionResponse = try decodeResponse(from: result.data)
    return try decryptPinSessionToken(in: response, with: decrypter)
  }

  public func initializePinAndStartPinSession(mdvmToken: String, challenge: String, rwscaID: String, pinPrivateKey: SecKey, mdvmPrivateKey: SecKey, pinEncryptionKey: ECPublicKey) async throws -> RWSCAPinSessionResponse {
    let pinPublicKey = try secureEnclaveController.getPublicKeyInfo(from: pinPrivateKey)
    let decrypter = EphemeralJWEDecrypter()
    let payload = RWSCAInitializePinAndStartPinSessionPayload(
      wiRwscaPinPubk: try encrypt(
        P256.Signing.PublicKey(x963Representation: pinPublicKey.x963).derRepresentation,
        type: RWSCAConstants.JWEType.pinPublicKey,
        with: pinEncryptionKey
      ),
      wiRwscaEncPubk: decrypter.publicKeyDERBase64
    )
    let body = try JSONEncoder().encode(payload)
    let contentDigest = httpSignatureService.createContentDigest(for: body)
    let headers = try makeSignatureHeaders(
      context: HTTPMessageSigningContext(
        method: RWSCAConstants.Header.Method.post,
        path: RWSCAConstants.Path.initializePinAndStartPinSession,
        headers: [
          RWSCAConstants.Header.authChallenge: challenge,
          RWSCAConstants.Header.mdvmToken: mdvmToken,
          RWSCAConstants.Header.rwscaAccountId: rwscaID,
          RWSCAConstants.Header.contentDigest: contentDigest
        ],
        contentTypeHeader: HTTPHeader(
          name: RWSCAConstants.Header.contentType,
          value: RWSCAConstants.Header.ContentType.json
        )
      ),
      signatures: [
        HTTPMessageSignature(
          name: RWSCAConstants.Signature.nameAuthSig,
          keyID: RWSCAConstants.Signature.keyID,
          algorithm: RWSCAConstants.Signature.algorithm,
          fields: RWSCAConstants.Signature.initializePinAndStartPinSessionFields,
          privateKey: mdvmPrivateKey
        ),
        HTTPMessageSignature(
          name: RWSCAConstants.Signature.namePinSig,
          keyID: RWSCAConstants.Signature.keyIDPin,
          algorithm: RWSCAConstants.Signature.algorithm,
          fields: RWSCAConstants.Signature.initializePinAndStartPinSessionFields,
          privateKey: pinPrivateKey,
          encryptSignature: { try Data(self.encrypt($0, type: RWSCAConstants.JWEType.pinSignature, with: pinEncryptionKey).utf8) }
        )
      ]
    )

    let result = try await networkManager.execute(
      with: RWSCAPinSessionRequest(
        body: body,
        additionalHeaders: headers,
        path: RWSCAConstants.Path.initializePinAndStartPinSession
      ),
      parameters: nil
    )
    try verifyResponseSignature(of: result, path: RWSCAConstants.Path.initializePinAndStartPinSession, authChallenge: challenge)

    let response: RWSCAPinSessionResponse = try decodeResponse(from: result.data)
    return try decryptPinSessionToken(in: response, with: decrypter)
  }

  public func createKeys(
    mdvmToken: String,
    challenge: String,
    rwscaID: String,
    mdvmPrivateKey: SecKey,
    payload: RWSCACreateKeysPayload
  ) async throws -> RWSCACreateKeysResponse {
    let body = try JSONEncoder().encode(payload)
    let contentDigest = httpSignatureService.createContentDigest(for: body)
    // createKeys uses only the MDVM possession-factor key for HTTP message signing.
    let headers = try makeSignatureHeaders(
      context: HTTPMessageSigningContext(
        method: RWSCAConstants.Header.Method.post,
        path: RWSCAConstants.Path.createKeys,
        headers: [
          RWSCAConstants.Header.authChallenge: challenge,
          RWSCAConstants.Header.mdvmToken: mdvmToken,
          RWSCAConstants.Header.rwscaAccountId: rwscaID,
          RWSCAConstants.Header.contentDigest: contentDigest
        ],
        contentTypeHeader: HTTPHeader(
          name: RWSCAConstants.Header.contentType,
          value: RWSCAConstants.Header.ContentType.json
        )
      ),
      signatures: [
        HTTPMessageSignature(
          name: RWSCAConstants.Signature.nameAuthSig,
          keyID: RWSCAConstants.Signature.keyID,
          algorithm: RWSCAConstants.Signature.algorithm,
          fields: RWSCAConstants.Signature.createKeysFields,
          // This private key is the MDVM-attested possession factor used for HTTP message signing.
          privateKey: mdvmPrivateKey
        )
      ]
    )

    let result = try await networkManager.execute(
      with: RWSCACreateKeysRequest(body: body, additionalHeaders: headers),
      parameters: nil
    )

    let response: RWSCACreateKeysResponse = try decodeResponse(from: result.data)
    return response
  }

  public func signData(
    mdvmToken: String,
    challenge: String,
    rwscaID: String,
    pinSessionToken: String,
    mdvmPrivateKey: SecKey,
    payload: RWSCASignDataPayload
  ) async throws -> RWSCASignDataResponse {
    let encryptedPinSessionToken = try encrypt(
      Data(pinSessionToken.utf8),
      type: RWSCAConstants.JWEType.pinSessionTokenRequest,
      with: try await fetchPinEncryptionKey()
    )
    let body = try JSONEncoder().encode(RWSCASignDataPayload(
      rwscaWIWrappedPrvk: payload.rwscaWIWrappedPrvk,
      wiKeyBindingDataHash: payload.wiKeyBindingDataHash,
      rwscaPinSessionToken: encryptedPinSessionToken
    ))
    let contentDigest = httpSignatureService.createContentDigest(for: body)
    // signData combines the MDVM possession-factor signature with the short-lived PIN session token.
    let headers = try makeSignatureHeaders(
      context: HTTPMessageSigningContext(
        method: RWSCAConstants.Header.Method.post,
        path: RWSCAConstants.Path.signData,
        headers: [
          RWSCAConstants.Header.authChallenge: challenge,
          RWSCAConstants.Header.mdvmToken: mdvmToken,
          RWSCAConstants.Header.rwscaAccountId: rwscaID,
          RWSCAConstants.Header.contentDigest: contentDigest
        ],
        contentTypeHeader: HTTPHeader(
          name: RWSCAConstants.Header.contentType,
          value: RWSCAConstants.Header.ContentType.json
        )
      ),
      signatures: [
        HTTPMessageSignature(
          name: RWSCAConstants.Signature.nameAuthSig,
          keyID: RWSCAConstants.Signature.keyID,
          algorithm: RWSCAConstants.Signature.algorithm,
          fields: RWSCAConstants.Signature.signDataFields,
          // This private key is the MDVM-attested possession factor used for HTTP message signing.
          privateKey: mdvmPrivateKey
        )
      ]
    )

    let result = try await networkManager.execute(
      with: RWSCASignDataRequest(body: body, additionalHeaders: headers),
      parameters: nil
    )

    let response: RWSCASignDataResponse = try decodeResponse(from: result.data)
    return response
  }

  public func deleteAccount(
    mdvmToken: String,
    challenge: String,
    rwscaID: String,
    mdvmPrivateKey: SecKey
  ) async throws {
    let headers = try makeSignatureHeaders(
      context: HTTPMessageSigningContext(
        method: RWSCAConstants.Header.Method.delete,
        path: RWSCAConstants.Path.deleteAccount,
        headers: [
          RWSCAConstants.Header.authChallenge: challenge,
          RWSCAConstants.Header.mdvmToken: mdvmToken,
          RWSCAConstants.Header.rwscaAccountId: rwscaID
        ],
        contentTypeHeader: nil
      ),
      signatures: [
        HTTPMessageSignature(
          name: RWSCAConstants.Signature.nameAuthSig,
          keyID: RWSCAConstants.Signature.keyID,
          algorithm: RWSCAConstants.Signature.algorithm,
          fields: RWSCAConstants.Signature.deleteAccountFields,
          privateKey: mdvmPrivateKey
        )
      ]
    )

    let result = try await networkManager.execute(
      with: RWSCADeleteAccountRequest(additionalHeaders: headers),
      parameters: nil
    )

    try validateDeleteAccountResponse(result.data)
    secureEnclaveController.deleteKeychainItem(keyTag: .rwscaAccountID)
  }

  public func getRWSCAID() throws -> String? {
    guard let rwscaAccountID = try secureEnclaveController.retrieveDecryptedString(keyTag: .rwscaAccountID),
          !rwscaAccountID.isEmpty else {
      return nil
    }
    return rwscaAccountID
  }

  private func decodeResponse<T: Decodable>(from data: Data?) throws -> T {
    guard let data else {
      throw RWSCARepositoryError.invalidResponse
    }

    if let errorResponse = try? JSONDecoder().decode(MDVMErrorResponse.self, from: data) {
      if [
        RWSCAServerErrorCode.signatureVerificationFailure,
        RWSCAServerErrorCode.malformedPinPubKey,
        RWSCAServerErrorCode.unknownEncryptionKid
      ].contains(errorResponse.code) {
        lock.withLock { cachedPinEncryptionKey = nil }
      }
      logger?.e("RWSCA serverError code=\(errorResponse.code) traceID=\(errorResponse.traceID ?? "")")
      let serverError = RWSCARepositoryError.serverError(
        code: errorResponse.code,
        description: errorResponse.description,
        traceID: errorResponse.traceID ?? ""
      )
      if errorResponse.code == RWSCAServerErrorCode.pinVerificationFailed {
        throw RWSCAPinVerificationError(backendError: serverError, tryCounter: errorResponse.tryCounter)
      }
      throw serverError
    }

    do {
      return try JSONDecoder().decode(T.self, from: data)
    } catch {
      throw RWSCARepositoryError.decodingFailed
    }
  }

  private func decryptPinSessionToken(
    in response: RWSCAPinSessionResponse,
    with decrypter: EphemeralJWEDecrypter
  ) throws -> RWSCAPinSessionResponse {
    do {
      return RWSCAPinSessionResponse(
        rwscaPinSessionToken: try decrypter.decrypt(
          response.rwscaPinSessionToken,
          type: RWSCAConstants.JWEType.pinSessionTokenResponse
        )
      )
    } catch {
      logger?.e("RWSCA PIN session token decryption failed")
      throw error
    }
  }

  private func verifyResponseSignature(
    of response: NetworkResponse,
    method: String = RWSCAConstants.Header.Method.post,
    path: String,
    authChallenge: String?
  ) throws {
    try responseSignatureVerifier.verify(
      response,
      label: RWSCAConstants.Signature.nameResponseSig,
      method: method,
      path: "/\(path)",
      authChallenge: authChallenge
    )
  }

  private func encrypt(_ data: Data, type: String, with key: ECPublicKey) throws -> String {
    var header = JWEHeader(keyManagementAlgorithm: .ECDH_ES, contentEncryptionAlgorithm: .A256GCM)
    header.typ = type
    header.kid = key["kid"]
    guard let encrypter = Encrypter(keyManagementAlgorithm: .ECDH_ES, contentEncryptionAlgorithm: .A256GCM, encryptionKey: key),
          let jwe = try? JWE(header: header, payload: Payload(data), encrypter: encrypter) else {
      throw RWSCARepositoryError.signingFailed
    }
    return jwe.compactSerializedString
  }

  private func makeSignatureHeaders(
    context: HTTPMessageSigningContext,
    signatures: [HTTPMessageSignature]
  ) throws -> [String: String] {
    do {
      return try httpSignatureService.makeSignatureHeaders(
        context: context,
        signatures: signatures
      )
    } catch let error as HTTPMessageSigningError {
      switch error {
      case .missingSignatures:
        throw RWSCARepositoryError.signingFailed
      case .missingSignedHeader(let field):
        throw RWSCARepositoryError.missingSignedHeader(field)
      case .signingFailed:
        throw RWSCARepositoryError.signingFailed
      }
    }
  }

  private func validateDeleteAccountResponse(_ data: Data?) throws {
    guard let data, !data.isEmpty else {
      return
    }

    if let errorResponse = try? JSONDecoder().decode(MDVMErrorResponse.self, from: data) {
      logger?.e("RWSCA serverError code=\(errorResponse.code) traceID=\(errorResponse.traceID ?? "")")
      throw RWSCARepositoryError.serverError(
        code: errorResponse.code,
        description: errorResponse.description,
        traceID: errorResponse.traceID ?? ""
      )
    }

    throw RWSCARepositoryError.decodingFailed
  }
}
