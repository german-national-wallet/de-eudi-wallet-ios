//
//  MDVMInteractor.swift
//  logic-core
//

import Foundation
import CryptoKit
import UIKit
import logic_api
import logic_rasp
import logic_business

public protocol MDVMInteractor {
  /// Ensures a valid MDVM token exists by registering, reusing, or renewing as needed.
  func ensureFreshMDVMToken() async throws -> MDVMStoredRegistration?
}

public final class MDVMInteractorImpl: MDVMInteractor {

  /// The stored token is renewed once it is 2.5 minutes close to expiring
  private static let tokenRenewalBufferMinutes = 2.5

  private var isSkipIntegrityChecksEnabled: Bool {
#if targetEnvironment(simulator)
    // Enabling skipIntegrityChecks only on `dev` on simulators
    configLogic.appBuildVariant == .DEV
#else
    false
#endif
  }

  private let mdvmRepository: MDVMRepository
  private let raspManager: RASPManager
  private let platformAttestationInteractor: PlatformAttestationInteractor
  private let secureEnclaveController: SecureEnclaveController
  private let configLogic: ConfigLogic
  private let walletRevocationStore: WalletRevocationStore
  private let logger: Logging?

  public init(
    mdvmRepository: MDVMRepository,
    raspManager: RASPManager,
    platformAttestationInteractor: PlatformAttestationInteractor,
    secureEnclaveController: SecureEnclaveController,
    configLogic: ConfigLogic,
    walletRevocationStore: WalletRevocationStore,
    logger: Logging?
  ) {
    self.mdvmRepository = mdvmRepository
    self.raspManager = raspManager
    self.platformAttestationInteractor = platformAttestationInteractor
    self.secureEnclaveController = secureEnclaveController
    self.configLogic = configLogic
    self.walletRevocationStore = walletRevocationStore
    self.logger = logger
  }

  public func ensureFreshMDVMToken() async throws -> MDVMStoredRegistration? {
    if let storedRegistration = try mdvmRepository.getStoredRegistration() {
      guard shouldRenewToken(storedRegistration) else {
        return storedRegistration
      }
      try await handleBlockingErrors { try await renew(using: storedRegistration) }
    } else {
      // Register responses aren't signed, so their ACCOUNT_REVOKED must not lock the wallet.
      try await handleBlockingErrors(isRevokedTrusted: false) { try await register() }
    }
    return try mdvmRepository.getStoredRegistration()
  }

  private func register() async throws {
    secureEnclaveController.deleteKeychainItem(keyTag: .mdvmAppAttestKeyID)
    _ = secureEnclaveController.deletePrivateKey(with: .wiMdvmAuthPrivateKey)
    let mdvmPrivateKey = try secureEnclaveController.getOrCreatePrivateKey(with: .wiMdvmAuthPrivateKey)
    let challengePayload = createChallengePayload()
    let mdvmChallenge = try await mdvmRepository.fetchChallenge(payload: challengePayload)
    let publicKey = try secureEnclaveController.getPublicKeyInfo(from: mdvmPrivateKey)

    let attestationInput = createInput(
      challenge: mdvmChallenge,
      publicKeyX963: publicKey.x963
    )

    var platformAttestation = ""
    var platformAssertion = ""

    if !isSkipIntegrityChecksEnabled {
      platformAttestation = try await platformAttestationInteractor.fetchAttestation(for: attestationInput)
      platformAssertion = try await platformAttestationInteractor.fetchAssertion(for: attestationInput)
    }

    let rasp = createRASPFields(keyID: challengePayload.wiRASPSymkKid, challenge: mdvmChallenge)

    let payload = MDVMRegistrationPayload(
      wiDeviceClass: getDeviceClass(),
      wiMDVMAuthPubk: publicKey.derBase64,
      papDeviceCheckAttestation: platformAttestation,
      papDeviceCheckAssertion: platformAssertion,
      wiRASPSymkKid: rasp?.keyID,
      wiRASPResponse: rasp?.response
    )

    try await mdvmRepository.register(
      payload: payload,
      challenge: mdvmChallenge,
      skipIntegrityChecks: isSkipIntegrityChecksEnabled,
      privateKey: mdvmPrivateKey
    )
  }

  private func renew(using storedRegistration: MDVMStoredRegistration) async throws {
    let mdvmPrivateKey = try secureEnclaveController.getOrCreatePrivateKey(with: .wiMdvmAuthPrivateKey)
    let challengePayload = createChallengePayload()
    let mdvmChallenge = try await mdvmRepository.fetchChallenge(payload: challengePayload)
    let publicKey = try secureEnclaveController.getPublicKeyInfo(from: mdvmPrivateKey)

    let attestationInput = createInput(
      challenge: mdvmChallenge,
      publicKeyX963: publicKey.x963
    )

    var platformAssertion = ""

    if !isSkipIntegrityChecksEnabled {
      platformAssertion = try await platformAttestationInteractor.fetchAssertion(for: attestationInput)
    }

    let rasp = createRASPFields(keyID: challengePayload.wiRASPSymkKid, challenge: mdvmChallenge)
    let payload = MDVMRenewalPayload(
      wiDeviceClass: getDeviceClass(),
      papDeviceCheckAssertion: platformAssertion,
      wiRASPSymkKid: rasp?.keyID,
      wiRASPResponse: rasp?.response
    )

    try await mdvmRepository.renew(
      payload: payload,
      mdvmWIID: storedRegistration.mdvmWIID,
      challenge: mdvmChallenge,
      skipIntegrityChecks: isSkipIntegrityChecksEnabled,
      privateKey: mdvmPrivateKey
    )
  }

  private func createChallengePayload() -> MDVMChallengePayload {
    MDVMChallengePayload(wiRASPSymkKid: configLogic.raspKeyID)
  }

  private func handleBlockingErrors(
    isRevokedTrusted: Bool = true,
    _ operation: () async throws -> Void
  ) async throws {
    do {
      try await operation()
    } catch let error as BackendError where error.errorCode == MDVMServerErrorCode.revoked && isRevokedTrusted {
      // NOTE: ACCOUNT_REVOKED stay plain `BackendError`, to dedicated flow match on them.
      walletRevocationStore.markRevoked()
      throw error
    } catch let error as BackendError where error.errorCode == MDVMServerErrorCode.accountNotFound {
      // NOTE: ACCOUNT_NOT_FOUND stay plain `BackendError`, to dedicated flow match on them.
      throw error
    } catch let error as BackendError where !error.errorCode.isEmpty {
      let mdvmError = MDVMError(backendError: error)
      switch mdvmError.kind {
      case .deviceBlocked:
        await MainActor.run { AppState.shared.deviceBlockedError = mdvmError }
      case .updateRequired:
        await MainActor.run { AppState.shared.updateRequiredError = mdvmError }
      case .server:
        break
      }
      throw mdvmError
    }
  }

  private func shouldRenewToken(_ storedRegistration: MDVMStoredRegistration) -> Bool {
    guard let expirationDate = storedRegistration.expirationDate else {
      return true
    }

    let bufferSeconds = TimeInterval(Self.tokenRenewalBufferMinutes * 60)
    return expirationDate.timeIntervalSinceNow <= bufferSeconds
  }

  private func createInput(challenge: MDVMChallenge, publicKeyX963: Data) -> Data {
    let challengeHash = SHA256.hash(data: Data(challenge.mdvmAuthChallenge.utf8))
    let encodedChallengeHash = Data(challengeHash).base64EncodedString().toBase64URL()
    let encodedPublicKey = publicKeyX963.base64EncodedString().toBase64URL()
    let clientDataJSON =
      "{\"purpose\":\"ios app-attest: secure enclave protected key\"," +
      "\"publicKey\":\"\(encodedPublicKey)\"," +
      "\"challenge\":\"\(encodedChallengeHash)\"}"
    return Data(clientDataJSON.utf8)
  }

  private func createRASPFields(keyID: String?, challenge: MDVMChallenge) -> (keyID: String?, response: String)? {
    guard let keyID, let raspChallenge = challenge.mdvmRaspChallenge else {
      return (keyID, "")
    }

    guard let response = raspManager.challenge(raspChallenge), response != raspChallenge else {
      logger?.d("MDVM RASP response unavailable, request is sent without RASP fields")
      return (keyID, "")
    }
    return (keyID, response)
  }

  private func getDeviceClass() -> MDVMDeviceClass {
    MDVMDeviceClass(
      systemVersion: UIDevice.current.systemVersion,
      model: UIDevice.current.model,
      hardwareModel: hardwareModelIdentifier(),
      osVersion: ProcessInfo.processInfo.operatingSystemVersionString,
      appVersion: configLogic.appVersion,
      appBuild: configLogic.appBuild
    )
  }

  private func hardwareModelIdentifier() -> String {
    var systemInfo = utsname()
    uname(&systemInfo)
    let hardwareModel = withUnsafePointer(to: &systemInfo.machine) { pointer in
      pointer.withMemoryRebound(to: CChar.self, capacity: MemoryLayout.size(ofValue: pointer.pointee)) { cString in
        String(cString: cString)
      }
    }
    return hardwareModel
  }
}

extension MDVMInteractorImpl: MDVMTokenRenewalService {

  public func renewMDVMTokenIgnoringFreshness() async throws {
    guard let storedRegistration = try mdvmRepository.getStoredRegistration() else {
      throw MDVMRepositoryError.notRegistered
    }
    try await handleBlockingErrors { try await renew(using: storedRegistration) }
  }
}
