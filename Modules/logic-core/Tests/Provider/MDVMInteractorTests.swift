//
//  MDVMInteractorTests.swift
//  logic-core
//
//  Created by Tamas Dancsi on 18.02.26.
//

import Testing
import Foundation
import Security

@testable import logic_core
@testable import logic_business
@testable import logic_api
@testable import logic_rasp
@testable import logic_test

struct MDVMInteractorTests {

  private var sut: MDVMInteractorImpl!
  private var mdvmPrivateKey: SecKey!

  private let mockMDVMRepository = MockMDVMRepository()
  private let mockRASPManager = MockRASPManager()
  private let mockPlatformAttestationInteractor = MockPlatformAttestationInteractor()
  private let mockSecureEnclaveController = MockSecureEnclaveController()
  private let mockConfigLogic = MockConfigLogic()
  private let mockLogger = MockLogging()
  private let revocationStoreSpy = WalletRevocationStoreSpy()
  private let challenge = MDVMChallenge.fixture()

  init() {
    mdvmPrivateKey = makePrivateKey()
    stub(mockSecureEnclaveController) { mock in
      when(mock.deleteKeychainItem(keyTag: equal(to: .mdvmAppAttestKeyID))).thenDoNothing()
      when(mock.deletePrivateKey(with: equal(to: .wiMdvmAuthPrivateKey))).thenReturn(true)
    }
    stub(mockConfigLogic) { mock in
      when(mock.raspKeyID.get).thenReturn(nil)
      when(mock.appVersion.get).thenReturn("1.0.0")
      when(mock.appBuild.get).thenReturn("1")
    }
    stub(mockLogger) { mock in
      when(mock.d(any(), file: any(), function: any(), line: any())).thenDoNothing()
    }
    sut = MDVMInteractorImpl(
      mdvmRepository: mockMDVMRepository,
      raspManager: mockRASPManager,
      platformAttestationInteractor: mockPlatformAttestationInteractor,
      secureEnclaveController: mockSecureEnclaveController,
      configLogic: mockConfigLogic,
      walletRevocationStore: revocationStoreSpy,
      logger: mockLogger
    )
  }

  @Test
  func ensureFreshMDVMToken_WhenRegistrationMissingInDev_RegistersWithSkipIntegrityChecks() async throws {
    stub(mockConfigLogic) { mock in
      when(mock.appBuildVariant.get).thenReturn(.DEV)
    }
    stub(mockSecureEnclaveController) { mock in
      when(mock.getOrCreatePrivateKey(with: equal(to: .wiMdvmAuthPrivateKey))).thenReturn(mdvmPrivateKey)
      when(mock.getPublicKeyInfo(from: equal(to: mdvmPrivateKey))).thenReturn(
        PublicKeyInfo(x963: Data([0x01, 0x02]), derBase64: "AQI=")
      )
    }
    stub(mockMDVMRepository) { mock in
      when(mock.getStoredRegistration()).thenReturn(nil)
      when(mock.fetchChallenge(payload: any())).thenReturn(challenge)
      when(mock.register(
        payload: any(),
        challenge: equal(to: challenge),
        skipIntegrityChecks: equal(to: true),
        privateKey: any()
      )).thenDoNothing()
    }

    try await sut.ensureFreshMDVMToken()

    verify(mockPlatformAttestationInteractor, never()).fetchAttestation(for: any())
    verify(mockPlatformAttestationInteractor, never()).fetchAssertion(for: any())
    verify(mockSecureEnclaveController).deleteKeychainItem(keyTag: equal(to: .mdvmAppAttestKeyID))
    verify(mockSecureEnclaveController).deletePrivateKey(with: equal(to: .wiMdvmAuthPrivateKey))
    verify(mockMDVMRepository).register(
      payload: any(),
      challenge: equal(to: challenge),
      skipIntegrityChecks: equal(to: true),
      privateKey: any()
    )
  }

  @Test
  func ensureFreshMDVMToken_WhenRegistrationMissingInSandbox_SendsAttestationWithoutSkipIntegrityChecks() async throws {
    stub(mockConfigLogic) { mock in
      when(mock.appBuildVariant.get).thenReturn(.SANDBOX)
    }
    stub(mockSecureEnclaveController) { mock in
      when(mock.getOrCreatePrivateKey(with: equal(to: .wiMdvmAuthPrivateKey))).thenReturn(mdvmPrivateKey)
      when(mock.getPublicKeyInfo(from: equal(to: mdvmPrivateKey))).thenReturn(
        PublicKeyInfo(x963: Data([0x01, 0x02]), derBase64: "AQI=")
      )
    }
    stub(mockPlatformAttestationInteractor) { mock in
      when(mock.fetchAttestation(for: any())).thenReturn("attestation")
      when(mock.fetchAssertion(for: any())).thenReturn("assertion")
    }
    stub(mockMDVMRepository) { mock in
      when(mock.getStoredRegistration()).thenReturn(nil)
      when(mock.fetchChallenge(payload: any())).thenReturn(challenge)
      when(mock.register(
        payload: any(),
        challenge: equal(to: challenge),
        skipIntegrityChecks: equal(to: false),
        privateKey: any()
      )).thenDoNothing()
    }

    try await sut.ensureFreshMDVMToken()

    verify(mockPlatformAttestationInteractor).fetchAttestation(for: any())
    verify(mockPlatformAttestationInteractor).fetchAssertion(for: any())
  }

  @Test
  func ensureFreshMDVMToken_WhenStoredTokenStillFresh_DoesNothing() async throws {
    let validToken = makeJWT(expiration: Date().addingTimeInterval(60 * 60))

    stub(mockMDVMRepository) { mock in
      when(mock.getStoredRegistration()).thenReturn(
        MDVMStoredRegistration(mdvmWIID: "mdvm-id", mdvmToken: validToken)
      )
    }

    try await sut.ensureFreshMDVMToken()

    verify(mockMDVMRepository, never()).fetchChallenge(payload: any())
    verify(mockMDVMRepository, never()).register(payload: any(), challenge: any(), skipIntegrityChecks: any(), privateKey: any())
    verify(mockMDVMRepository, never()).renew(payload: any(), mdvmWIID: anyString(), challenge: any(), skipIntegrityChecks: any(), privateKey: any())
  }

  @Test
  func ensureFreshMDVMToken_WhenStoredTokenIsNearExpiryInSandbox_RenewsWithoutSkipIntegrityChecks() async throws {
    let expiringToken = makeJWT(expiration: Date().addingTimeInterval(60))

    stub(mockConfigLogic) { mock in
      when(mock.appBuildVariant.get).thenReturn(.SANDBOX)
    }
    stub(mockSecureEnclaveController) { mock in
      when(mock.getOrCreatePrivateKey(with: equal(to: .wiMdvmAuthPrivateKey))).thenReturn(mdvmPrivateKey)
      when(mock.getPublicKeyInfo(from: equal(to: mdvmPrivateKey))).thenReturn(
        PublicKeyInfo(x963: Data([0x01, 0x02]), derBase64: "AQI=")
      )
    }
    stub(mockPlatformAttestationInteractor) { mock in
      when(mock.fetchAssertion(for: any())).thenReturn("assertion")
    }
    stub(mockMDVMRepository) { mock in
      when(mock.getStoredRegistration()).thenReturn(
        MDVMStoredRegistration(mdvmWIID: "mdvm-id", mdvmToken: expiringToken)
      )
      when(mock.fetchChallenge(payload: any())).thenReturn(challenge)
      when(mock.renew(
        payload: any(),
        mdvmWIID: equal(to: "mdvm-id"),
        challenge: equal(to: challenge),
        skipIntegrityChecks: equal(to: false),
        privateKey: any()
      )).thenDoNothing()
    }

    try await sut.ensureFreshMDVMToken()

    verify(mockMDVMRepository).renew(
      payload: any(),
      mdvmWIID: equal(to: "mdvm-id"),
      challenge: equal(to: challenge),
      skipIntegrityChecks: equal(to: false),
      privateKey: any()
    )
  }

  @Test
  func ensureFreshMDVMToken_WhenStoredTokenIsNearExpiryInDev_RenewsWithSkipIntegrityChecks() async throws {
    let expiringToken = makeJWT(expiration: Date().addingTimeInterval(60))

    stub(mockConfigLogic) { mock in
      when(mock.appBuildVariant.get).thenReturn(.DEV)
    }
    stub(mockSecureEnclaveController) { mock in
      when(mock.getOrCreatePrivateKey(with: equal(to: .wiMdvmAuthPrivateKey))).thenReturn(mdvmPrivateKey)
      when(mock.getPublicKeyInfo(from: equal(to: mdvmPrivateKey))).thenReturn(
        PublicKeyInfo(x963: Data([0x01, 0x02]), derBase64: "AQI=")
      )
    }
    stub(mockMDVMRepository) { mock in
      when(mock.getStoredRegistration()).thenReturn(
        MDVMStoredRegistration(mdvmWIID: "mdvm-id", mdvmToken: expiringToken)
      )
      when(mock.fetchChallenge(payload: any())).thenReturn(challenge)
      when(mock.renew(
        payload: any(),
        mdvmWIID: equal(to: "mdvm-id"),
        challenge: equal(to: challenge),
        skipIntegrityChecks: equal(to: true),
        privateKey: any()
      )).thenDoNothing()
    }

    try await sut.ensureFreshMDVMToken()

    verify(mockPlatformAttestationInteractor, never()).fetchAssertion(for: any())
    verify(mockMDVMRepository).renew(
      payload: any(),
      mdvmWIID: equal(to: "mdvm-id"),
      challenge: equal(to: challenge),
      skipIntegrityChecks: equal(to: true),
      privateKey: any()
    )
  }

  @Test
  func ensureFreshMDVMToken_WhenRenewalFailsWithIOSAttestationFailure_KeepsMDVMPersistedState() async throws {
    let expiringToken = makeJWT(expiration: Date().addingTimeInterval(60))

    stub(mockConfigLogic) { mock in
      when(mock.appBuildVariant.get).thenReturn(.SANDBOX)
    }
    stub(mockSecureEnclaveController) { mock in
      when(mock.getOrCreatePrivateKey(with: equal(to: .wiMdvmAuthPrivateKey))).thenReturn(mdvmPrivateKey)
      when(mock.getPublicKeyInfo(from: equal(to: mdvmPrivateKey))).thenReturn(
        PublicKeyInfo(x963: Data([0x01, 0x02]), derBase64: "AQI=")
      )
    }
    stub(mockPlatformAttestationInteractor) { mock in
      when(mock.fetchAssertion(for: any())).thenReturn("assertion")
    }
    stub(mockMDVMRepository) { mock in
      when(mock.getStoredRegistration()).thenReturn(
        MDVMStoredRegistration(mdvmWIID: "mdvm-id", mdvmToken: expiringToken)
      )
      when(mock.fetchChallenge(payload: any())).thenReturn(challenge)
      when(mock.renew(
        payload: any(),
        mdvmWIID: equal(to: "mdvm-id"),
        challenge: equal(to: challenge),
        skipIntegrityChecks: equal(to: false),
        privateKey: any()
      )).thenThrow(MDVMRepositoryError.serverError(
        code: "IOS_ATTESTATION_FAILURE",
        description: "The assertion's signature is invalid",
        traceID: "trace-id"
      ))
    }

    await #expect(throws: MDVMRepositoryError.serverError(
      code: "IOS_ATTESTATION_FAILURE",
      description: "The assertion's signature is invalid",
      traceID: "trace-id"
    )) {
      try await sut.ensureFreshMDVMToken()
    }

    // clearMDVMPersistedStateIfNeeded is intentionally a no-op: clearing MDVM state here without
    // also clearing the persistent auth key would strand the device (renew needs the attested key,
    // register is rejected as already-registered), so persisted state is kept and the error surfaces.
    verify(mockSecureEnclaveController, times(0)).deleteKeychainItem(keyTag: equal(to: .mdvmToken))
    verify(mockSecureEnclaveController, times(0)).deleteKeychainItem(keyTag: equal(to: .mdvmWIID))
    verify(mockSecureEnclaveController, times(0)).deleteKeychainItem(keyTag: equal(to: .mdvmAppAttestKeyID))
    verify(mockSecureEnclaveController, times(0)).deletePrivateKey(with: equal(to: .wiMdvmAuthPrivateKey))
    // Only an explicit REVOKED rejection may confirm a revocation, never another server error.
    #expect(revocationStoreSpy.markRevokedCallCount == 0)
  }

  @Test
  func ensureFreshMDVMToken_WhenRenewalIsRejectedAsRevoked_ConfirmsTheRevocation() async throws {
    // The path users who declined push notifications rely on: the regular renewal must confirm the
    // revocation too, otherwise only opted-in devices would ever self-lock.
    let expiringToken = makeJWT(expiration: Date().addingTimeInterval(60))

    stub(mockConfigLogic) { mock in
      when(mock.appBuildVariant.get).thenReturn(.SANDBOX)
    }
    stub(mockSecureEnclaveController) { mock in
      when(mock.getOrCreatePrivateKey(with: equal(to: .wiMdvmAuthPrivateKey))).thenReturn(mdvmPrivateKey)
      when(mock.getPublicKeyInfo(from: equal(to: mdvmPrivateKey))).thenReturn(
        PublicKeyInfo(x963: Data([0x01, 0x02]), derBase64: "AQI=")
      )
    }
    stub(mockPlatformAttestationInteractor) { mock in
      when(mock.fetchAssertion(for: any())).thenReturn("assertion")
    }
    stub(mockMDVMRepository) { mock in
      when(mock.getStoredRegistration()).thenReturn(
        MDVMStoredRegistration(mdvmWIID: "mdvm-id", mdvmToken: expiringToken)
      )
      when(mock.fetchChallenge(payload: any())).thenReturn(challenge)
      when(mock.renew(
        payload: any(),
        mdvmWIID: equal(to: "mdvm-id"),
        challenge: equal(to: challenge),
        skipIntegrityChecks: equal(to: false),
        privateKey: any()
      )).thenThrow(MDVMRepositoryError.serverError(
        code: MDVMServerErrorCode.revoked,
        description: "wallet instance is revoked",
        traceID: "trace-id"
      ))
    }

    // The error still surfaces to the caller; the self-lock is applied separately via the store.
    await #expect(throws: MDVMRepositoryError.serverError(
      code: MDVMServerErrorCode.revoked,
      description: "wallet instance is revoked",
      traceID: "trace-id"
    )) {
      try await sut.ensureFreshMDVMToken()
    }

    #expect(revocationStoreSpy.markRevokedCallCount == 1)
    #expect(revocationStoreSpy.isWalletRevoked)
  }

  @Test
  func ensureFreshMDVMToken_WhenTokenExpiresJustOutsideRenewalBuffer_DoesNotRenew() async throws {
    let tokenWithElevenMinutesLeft = makeJWT(expiration: Date().addingTimeInterval(11 * 60))

    stub(mockMDVMRepository) { mock in
      when(mock.getStoredRegistration()).thenReturn(
        MDVMStoredRegistration(mdvmWIID: "mdvm-id", mdvmToken: tokenWithElevenMinutesLeft)
      )
    }

    try await sut.ensureFreshMDVMToken()

    verify(mockMDVMRepository, never()).renew(payload: any(), mdvmWIID: anyString(), challenge: any(), skipIntegrityChecks: any(), privateKey: any())
  }

  @Test
  func ensureFreshMDVMToken_WhenStoredRegistrationIsUnreadable_PropagatesWithoutRegistering() async {
    stub(mockMDVMRepository) { mock in
      when(mock.getStoredRegistration()).thenThrow(SecureEnclaveControllerError.encryptedValueAuthenticationFailed)
    }

    await #expect(throws: SecureEnclaveControllerError.encryptedValueAuthenticationFailed) {
      try await sut.ensureFreshMDVMToken()
    }

    // A corrupt token must not be mistaken for "not registered": no silent re-registration.
    verify(mockMDVMRepository, never()).fetchChallenge(payload: any())
    verify(mockMDVMRepository, never()).register(payload: any(), challenge: any(), skipIntegrityChecks: any(), privateKey: any())
    verify(mockMDVMRepository, never()).renew(payload: any(), mdvmWIID: anyString(), challenge: any(), skipIntegrityChecks: any(), privateKey: any())
  }

  @Test
  func ensureFreshMDVMToken_WhenRASPResponseIsAvailable_SendsRASPFieldsInRegistration() async throws {
    stubRegistrationInDev(returning: .fixture(mdvmRaspChallenge: "rasp-challenge"))
    stubRASP(keyID: "rasp-kid", response: "rasp-response")

    try await sut.ensureFreshMDVMToken()

    verify(mockRASPManager).challenge(equal(to: "rasp-challenge"))
    let payload = try capturedRegistrationPayload()
    #expect(payload.wiRASPSymkKid == "rasp-kid")
    #expect(payload.wiRASPResponse == "rasp-response")
  }

  @Test
  func ensureFreshMDVMToken_WhenChallengeHasNoRASPChallenge_DoesNotCallRASPManager() async throws {
    stubRegistrationInDev(returning: challenge)
    // A key is present, so only the missing RASP challenge can stop the call
    stubRASP(keyID: "rasp-kid", response: "rasp-response")

    try await sut.ensureFreshMDVMToken()

    verify(mockRASPManager, never()).challenge(any())
    #expect(try capturedRegistrationPayload().wiRASPSymkKid == nil)
  }

  @Test
  func ensureFreshMDVMToken_WhenKeyIDIsSet_RequestsChallengeWithKeyID() async throws {
    stubRegistrationInDev(returning: .fixture())
    stubRASP(keyID: "rasp-kid")

    try await sut.ensureFreshMDVMToken()

    verify(mockMDVMRepository).fetchChallenge(payload: equal(to: MDVMChallengePayload(wiRASPSymkKid: "rasp-kid")))
  }

  @Test
  func ensureFreshMDVMToken_WhenKeyIDIsMissing_SkipsRASPEvenWithRASPChallenge() async throws {
    stubRegistrationInDev(returning: .fixture(mdvmRaspChallenge: "rasp-challenge"))

    try await sut.ensureFreshMDVMToken()

    verify(mockMDVMRepository).fetchChallenge(payload: equal(to: MDVMChallengePayload(wiRASPSymkKid: nil)))
    verify(mockRASPManager, never()).challenge(any())
    let payload = try capturedRegistrationPayload()
    #expect(payload.wiRASPSymkKid == nil)
    #expect(payload.wiRASPResponse == nil)
  }

  // nil: the SDK call failed; the challenge itself: an unshielded build echoes it back
  @Test(arguments: [nil, "rasp-challenge"] as [String?])
  func ensureFreshMDVMToken_WhenRASPResponseIsUnusable_SendsNoRASPFields(response: String?) async throws {
    stubRegistrationInDev(returning: .fixture(mdvmRaspChallenge: "rasp-challenge"))
    stubRASP(keyID: "rasp-kid", response: response)

    try await sut.ensureFreshMDVMToken()

    let payload = try capturedRegistrationPayload()
    #expect(payload.wiRASPSymkKid == nil)
    #expect(payload.wiRASPResponse == nil)
    verify(mockLogger).d(any(), file: any(), function: any(), line: any())
  }

  @Test
  func ensureFreshMDVMToken_WhenRenewingWithRASPResponse_SendsRASPFieldsInRenewal() async throws {
    stubRenewalInDev(returning: .fixture(mdvmRaspChallenge: "rasp-challenge"))
    stubRASP(keyID: "rasp-kid", response: "rasp-response")

    try await sut.ensureFreshMDVMToken()

    let captor = ArgumentCaptor<MDVMRenewalPayload>()
    verify(mockMDVMRepository).renew(
      payload: captor.capture(),
      mdvmWIID: equal(to: "mdvm-id"),
      challenge: any(),
      skipIntegrityChecks: any(),
      privateKey: any()
    )
    let payload = try #require(captor.value)
    #expect(payload.wiRASPSymkKid == "rasp-kid")
    #expect(payload.wiRASPResponse == "rasp-response")
  }

  @Test
  func ensureFreshMDVMToken_WhenRegistering_SendsAppVersionAndBuild() async throws {
    stubRegistrationInDev(returning: challenge)

    try await sut.ensureFreshMDVMToken()

    let deviceClass = try capturedRegistrationPayload().wiDeviceClass
    #expect(deviceClass.appVersion == "1.0.0")
    #expect(deviceClass.appBuild == "1")
  }

  // MARK: - Helpers

  private func stubRASP(keyID: String?, response: String? = nil) {
    stub(mockConfigLogic) { mock in
      when(mock.raspKeyID.get).thenReturn(keyID)
    }
    stub(mockRASPManager) { mock in
      when(mock.challenge(any())).thenReturn(response)
    }
  }

  private func stubRenewalInDev(returning challenge: MDVMChallenge) {
    stub(mockConfigLogic) { mock in
      when(mock.appBuildVariant.get).thenReturn(.DEV)
    }
    stub(mockSecureEnclaveController) { mock in
      when(mock.getOrCreatePrivateKey(with: equal(to: .wiMdvmAuthPrivateKey))).thenReturn(mdvmPrivateKey)
      when(mock.getPublicKeyInfo(from: equal(to: mdvmPrivateKey))).thenReturn(
        PublicKeyInfo(x963: Data([0x01, 0x02]), derBase64: "AQI=")
      )
    }
    stub(mockMDVMRepository) { mock in
      when(mock.getStoredRegistration()).thenReturn(
        MDVMStoredRegistration(mdvmWIID: "mdvm-id", mdvmToken: makeJWT(expiration: Date().addingTimeInterval(60)))
      )
      when(mock.fetchChallenge(payload: any())).thenReturn(challenge)
      when(mock.renew(
        payload: any(),
        mdvmWIID: any(),
        challenge: any(),
        skipIntegrityChecks: any(),
        privateKey: any()
      )).thenDoNothing()
    }
  }

  private func capturedRegistrationPayload() throws -> MDVMRegistrationPayload {
    let captor = ArgumentCaptor<MDVMRegistrationPayload>()
    verify(mockMDVMRepository).register(
      payload: captor.capture(),
      challenge: any(),
      skipIntegrityChecks: any(),
      privateKey: any()
    )
    return try #require(captor.value)
  }

  private func stubRegistrationInDev(returning challenge: MDVMChallenge) {
    stub(mockConfigLogic) { mock in
      when(mock.appBuildVariant.get).thenReturn(.DEV)
    }
    stub(mockSecureEnclaveController) { mock in
      when(mock.getOrCreatePrivateKey(with: equal(to: .wiMdvmAuthPrivateKey))).thenReturn(mdvmPrivateKey)
      when(mock.getPublicKeyInfo(from: equal(to: mdvmPrivateKey))).thenReturn(
        PublicKeyInfo(x963: Data([0x01, 0x02]), derBase64: "AQI=")
      )
    }
    stub(mockMDVMRepository) { mock in
      when(mock.getStoredRegistration()).thenReturn(nil)
      when(mock.fetchChallenge(payload: any())).thenReturn(challenge)
      when(mock.register(payload: any(), challenge: any(), skipIntegrityChecks: any(), privateKey: any()))
        .thenDoNothing()
    }
  }

  private func makePrivateKey() -> SecKey {
    let attributes: [String: Any] = [
      kSecAttrKeyType as String: kSecAttrKeyTypeEC,
      kSecAttrKeySizeInBits as String: 256
    ]
    var error: Unmanaged<CFError>?
    guard let key = SecKeyCreateRandomKey(attributes as CFDictionary, &error) else {
      fatalError("Failed to create fake key: \(String(describing: error))")
    }
    return key
  }

  private func makeJWT(expiration: Date) -> String {
    let headerData = try? JSONSerialization.data(withJSONObject: ["alg": "HS256", "typ": "JWT"])
    let payloadData = try? JSONSerialization.data(withJSONObject: ["exp": Int(expiration.timeIntervalSince1970)])
    let header = (headerData ?? Data()).base64EncodedString().toBase64URL()
    let payload = (payloadData ?? Data()).base64EncodedString().toBase64URL()
    return "\(header).\(payload).signature"
  }
}

private final class WalletRevocationStoreSpy: WalletRevocationStore, @unchecked Sendable {
  private(set) var markRevokedCallCount = 0
  var isWalletRevoked = false

  func markRevoked() {
    markRevokedCallCount += 1
    isWalletRevoked = true
  }

  func clearRevoked() {
    isWalletRevoked = false
  }
}

private extension MDVMChallenge {
  static func fixture(
    mdvmAuthChallenge: String = "challenge-value",
    mdvmRaspChallenge: String? = nil
  ) -> MDVMChallenge {
    MDVMChallenge(mdvmAuthChallenge: mdvmAuthChallenge, mdvmRaspChallenge: mdvmRaspChallenge)
  }
}
