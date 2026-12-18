//
//  WPBRepository.swift
//  wallet-backend
//

import Foundation
import Security
import logic_api
import logic_business

public protocol WPBRepository {
  func fetchChallenge() async throws -> String
  func getStoredWIID() throws -> String?
  func storeWIID(_ wiid: String) throws
  func deleteWIID()
  func storeRevocationCode(_ revocationCode: String) throws
  func deleteRevocationCode()
  func register(
    mdvmToken: String,
    authChallenge: String
  ) async throws -> WPBRegisterResponse
  func issueAttestation(
    mdvmToken: String,
    authChallenge: String,
    wbWIID: String,
    wiaPrivateKey: SecKey
  ) async throws -> WPBAttestationResponse
  func deleteAccount(
    mdvmToken: String,
    authChallenge: String,
    wbWIID: String
  ) async throws
}

public final class WPBRepositoryImpl: WPBRepository {

  private let networkManager: NetworkManager
  private let httpSignatureService: HTTPSignatureService
  private let secureEnclaveController: SecureEnclaveController
  private let responseSignatureVerifier: HTTPResponseSignatureVerifier
  private let logger: Logging?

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
    let result = try await networkManager.execute(with: WPBChallengeRequest(), parameters: nil)
    let response: WPBChallengeResponse = try decodeResponse(from: result.data)
    return response.wbAuthChallenge
  }

  public func getStoredWIID() throws -> String? {
    guard let wiid = try secureEnclaveController.retrieveDecryptedString(keyTag: .wbWIID), !wiid.isEmpty else {
      return nil
    }
    return wiid
  }

  public func storeWIID(_ wiid: String) throws {
    try secureEnclaveController.storeEncryptedString(value: wiid, keyTag: .wbWIID)
  }

  public func deleteWIID() {
    secureEnclaveController.deleteKeychainItem(keyTag: .wbWIID)
  }

  public func storeRevocationCode(_ revocationCode: String) throws {
    try secureEnclaveController.storeEncryptedString(value: revocationCode, keyTag: .wpbWiRevocationCode)
  }

  public func deleteRevocationCode() {
    secureEnclaveController.deleteKeychainItem(keyTag: .wpbWiRevocationCode)
  }

  public func register(
    mdvmToken: String,
    authChallenge: String
  ) async throws -> WPBRegisterResponse {
    let mdvmPrivateKey = try secureEnclaveController.getOrCreatePrivateKey(with: .wiMdvmAuthPrivateKey)
    let decrypter = EphemeralJWEDecrypter()
    let body = try JSONEncoder().encode(WPBRegisterPayload(wiWPBEncPublicKey: decrypter.publicKeyDERBase64))
    let contentDigest = httpSignatureService.createContentDigest(for: body)
    let headers = try makeSignatureHeaders(
      context: HTTPMessageSigningContext(
        method: WPBConstants.Header.Method.post,
        path: WPBConstants.Path.register,
        headers: [
          WPBConstants.Header.authChallenge: authChallenge,
          WPBConstants.Header.mdvmToken: mdvmToken,
          WPBConstants.Header.contentDigest: contentDigest
        ],
        contentTypeHeader: HTTPHeader(
          name: WPBConstants.Header.contentType,
          value: WPBConstants.Header.ContentType.json
        )
      ),
      signatures: [
        HTTPMessageSignature(
          name: WPBConstants.Signature.nameAuthSig,
          keyID: WPBConstants.Signature.keyID,
          algorithm: WPBConstants.Signature.algorithm,
          fields: WPBConstants.Signature.registerFields,
          privateKey: mdvmPrivateKey,
        )
      ]
    )

    let result = try await networkManager.execute(
      with: WPBRegisterRequest(body: body, additionalHeaders: headers),
      parameters: nil
    )
    try verifyResponseSignature(of: result, path: WPBConstants.Path.register, authChallenge: authChallenge)
    let response: WPBRegisterResponse = try decodeResponse(from: result.data)
    do {
      return WPBRegisterResponse(
        wbWIID: response.wbWIID,
        wpbWiRevocationCode: try decrypter.decrypt(response.wpbWiRevocationCode, type: WPBConstants.JWEType.revocationCode)
      )
    } catch {
      logger?.e("WPB revocation code decryption failed")
      throw error
    }
  }

  public func issueAttestation(
    mdvmToken: String,
    authChallenge: String,
    wbWIID: String,
    wiaPrivateKey: SecKey
  ) async throws -> WPBAttestationResponse {
    let mdvmPrivateKey = try secureEnclaveController.getOrCreatePrivateKey(with: .wiMdvmAuthPrivateKey)
    let wiaPublicKey = try secureEnclaveController.getPublicKeyInfo(from: wiaPrivateKey).derBase64
    let payload = WPBAttestationPayload(wiWIAPublicKey: wiaPublicKey)
    let body = try JSONEncoder().encode(payload)
    let contentDigest = httpSignatureService.createContentDigest(for: body)
    let headers = try makeSignatureHeaders(
      context: HTTPMessageSigningContext(
        method: WPBConstants.Header.Method.post,
        path: WPBConstants.Path.attestation,
        headers: [
          WPBConstants.Header.wbWIID: wbWIID,
          WPBConstants.Header.authChallenge: authChallenge,
          WPBConstants.Header.mdvmToken: mdvmToken,
          WPBConstants.Header.contentDigest: contentDigest
        ],
        contentTypeHeader: HTTPHeader(
          name: WPBConstants.Header.contentType,
          value: WPBConstants.Header.ContentType.json
        )
      ),
      signatures: [
        HTTPMessageSignature(
          name: WPBConstants.Signature.nameAuthSig,
          keyID: WPBConstants.Signature.keyID,
          algorithm: WPBConstants.Signature.algorithm,
          fields: WPBConstants.Signature.attestationFields,
          privateKey: mdvmPrivateKey,
        ),
        HTTPMessageSignature(
          name: WPBConstants.Signature.nameWIASig,
          keyID: WPBConstants.Signature.keyIDWIA,
          algorithm: WPBConstants.Signature.algorithm,
          fields: WPBConstants.Signature.attestationFields,
          privateKey: wiaPrivateKey,
        )
      ]
    )

    let result = try await networkManager.execute(
      with: WPBAttestationRequest(body: body, additionalHeaders: headers),
      parameters: nil
    )
    // Not signed by the backend: the WIA in the body is already a signed JWT.
    return try decodeResponse(from: result.data)
  }

  public func deleteAccount(
    mdvmToken: String,
    authChallenge: String,
    wbWIID: String
  ) async throws {
    let mdvmPrivateKey = try secureEnclaveController.getOrCreatePrivateKey(with: .wiMdvmAuthPrivateKey)
    let headers = try makeSignatureHeaders(
      context: HTTPMessageSigningContext(
        method: WPBConstants.Header.Method.delete,
        path: WPBConstants.Path.deleteAccount,
        headers: [
          WPBConstants.Header.wbWIID: wbWIID,
          WPBConstants.Header.authChallenge: authChallenge,
          WPBConstants.Header.mdvmToken: mdvmToken
        ],
        contentTypeHeader: nil
      ),
      signatures: [
        HTTPMessageSignature(
          name: WPBConstants.Signature.nameAuthSig,
          keyID: WPBConstants.Signature.keyID,
          algorithm: WPBConstants.Signature.algorithm,
          fields: WPBConstants.Signature.deleteAccountFields,
          privateKey: mdvmPrivateKey,
        )
      ]
    )

    let result = try await networkManager.execute(
      with: WPBDeleteAccountRequest(additionalHeaders: headers),
      parameters: nil
    )
    try validateEmptyResponse(result.data)
  }

  private func verifyResponseSignature(of response: NetworkResponse, path: String, authChallenge: String) throws {
    try responseSignatureVerifier.verify(
      response,
      label: WPBConstants.Signature.nameResponseSig,
      method: WPBConstants.Header.Method.post,
      path: "/\(path)",
      authChallenge: authChallenge
    )
  }

  private func decodeResponse<T: Decodable>(from data: Data?) throws -> T {
    guard let data else {
      throw WPBRepositoryError.invalidResponse
    }

    if let errorResponse = try? JSONDecoder().decode(WPBErrorResponse.self, from: data) {
      logger?.e("WPB serverError code=\(errorResponse.code) traceID=\(errorResponse.traceID ?? "")")
      throw WPBRepositoryError.serverError(
        code: errorResponse.code,
        description: errorResponse.description ?? "",
        traceID: errorResponse.traceID ?? ""
      )
    }

    do {
      return try JSONDecoder().decode(T.self, from: data)
    } catch {
      throw WPBRepositoryError.decodingFailed
    }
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
        throw WPBRepositoryError.signingFailed
      case .missingSignedHeader(let field):
        throw WPBRepositoryError.missingSignedHeader(field)
      case .signingFailed:
        throw WPBRepositoryError.signingFailed
      }
    }
  }

  private func validateEmptyResponse(_ data: Data?) throws {
    guard let data, !data.isEmpty else {
      return
    }

    if let errorResponse = try? JSONDecoder().decode(WPBErrorResponse.self, from: data) {
      logger?.e("WPB serverError code=\(errorResponse.code) traceID=\(errorResponse.traceID ?? "")")
      throw WPBRepositoryError.serverError(
        code: errorResponse.code,
        description: errorResponse.description ?? "",
        traceID: errorResponse.traceID ?? ""
      )
    }

    throw WPBRepositoryError.decodingFailed
  }
}
