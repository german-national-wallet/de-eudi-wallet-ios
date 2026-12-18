//
//  WPBInteractorTests.swift
//  wallet-backend
//

import Foundation
import Security
import Testing

@testable import wallet_backend
@testable import logic_api
@testable import logic_business
@testable import logic_core
@testable import logic_test

struct WPBInteractorTests {

  private let wiaPrivateKey = makePrivateKey()

  // MARK: - walletInstanceID

  @Test
  func walletInstanceID_WhenRepositoryHasValue_ReturnsIt() throws {
    let repository = MockWPBRepository()
    stub(repository) { when($0.getStoredWIID()).thenReturn("stored-wi-id") }

    #expect(try makeSUT(repository: repository).walletInstanceID() == "stored-wi-id")
  }

  @Test
  func walletInstanceID_WhenRepositoryReturnsNil_ReturnsNil() throws {
    let repository = MockWPBRepository()
    stub(repository) { when($0.getStoredWIID()).thenReturn(nil) }

    #expect(try makeSUT(repository: repository).walletInstanceID() == nil)
  }

  @Test
  func walletInstanceID_WhenRepositoryThrows_PropagatesDecryptionError() {
    let repository = MockWPBRepository()
    stub(repository) {
      when($0.getStoredWIID()).thenThrow(SecureEnclaveControllerError.encryptedValueAuthenticationFailed)
    }

    #expect(throws: SecureEnclaveControllerError.encryptedValueAuthenticationFailed) {
      _ = try makeSUT(repository: repository).walletInstanceID()
    }
  }

  @Test
  func register_WhenStoredWIIDIsUnreadable_ThrowsWithoutEnrollingAgain() async {
    let repository = MockWPBRepository()
    stub(repository) {
      when($0.getStoredWIID()).thenThrow(SecureEnclaveControllerError.encryptedValueAuthenticationFailed)
    }
    let sut = makeSUT(repository: repository)

    await #expect(throws: SecureEnclaveControllerError.encryptedValueAuthenticationFailed) {
      _ = try await sut.register(
        mdvmStoredRegistration: MDVMStoredRegistration(mdvmWIID: "mdvm-id", mdvmToken: "mdvm-token")
      )
    }

    // An unreadable WIID must never be treated as "no account": that would open a second WPB account.
    verify(repository, never()).fetchChallenge()
    verify(repository, never()).register(mdvmToken: any(), authChallenge: any())
    verify(repository, never()).storeWIID(any())
    verify(repository, never()).storeRevocationCode(any())
  }

  @Test
  func issueAttestation_WhenStoredWIIDIsUnreadable_ThrowsDecryptionErrorNotNotRegistered() async {
    let repository = MockWPBRepository()
    let mdvmInteractor = FakeMDVMInteractor(token: MDVMStoredRegistration(mdvmWIID: "mdvm-id", mdvmToken: "mdvm-token"))
    stub(repository) {
      when($0.getStoredWIID()).thenThrow(SecureEnclaveControllerError.encryptedValueAuthenticationFailed)
    }
    let sut = makeSUT(repository: repository, mdvmInteractor: mdvmInteractor)

    await #expect(throws: SecureEnclaveControllerError.encryptedValueAuthenticationFailed) {
      _ = try await sut.issueAttestation(wiaPrivateKey: wiaPrivateKey)
    }
    verify(repository, never()).fetchChallenge()
  }

  // MARK: - register

  @Test
  func register_WhenNoWIIDStored_FetchesChallengeRegistersAndStoresWIID() async throws {
    let repository = MockWPBRepository()
    let sut = makeSUT(repository: repository)

    stub(repository) { mock in
      when(mock.getStoredWIID()).thenReturn(nil)
      when(mock.fetchChallenge()).thenReturn("challenge-value")
      when(mock.register(
        mdvmToken: equal(to: "mdvm-token"),
        authChallenge: equal(to: "challenge-value")
      )).thenReturn(WPBRegisterResponse(wbWIID: "new-wi-id", wpbWiRevocationCode: ""))
      when(mock.storeWIID(equal(to: "new-wi-id"))).thenDoNothing()
      when(mock.storeRevocationCode(any())).thenDoNothing()
    }

    let result = try await sut.register(
      mdvmStoredRegistration: MDVMStoredRegistration(mdvmWIID: "mdvm-id", mdvmToken: "mdvm-token")
    )

    #expect(result == "new-wi-id")
    verify(repository).storeWIID(equal(to: "new-wi-id"))
    verify(repository).storeRevocationCode(any())
  }

  @Test
  func register_WhenWIIDAlreadyStored_ReturnsEarlyWithoutCallingNetwork() async throws {
    let repository = MockWPBRepository()
    stub(repository) { when($0.getStoredWIID()).thenReturn("existing-wi-id") }
    let sut = makeSUT(repository: repository)

    let result = try await sut.register(
      mdvmStoredRegistration: MDVMStoredRegistration(mdvmWIID: "mdvm-id", mdvmToken: "mdvm-token")
    )

    #expect(result == "existing-wi-id")
    verify(repository, never()).fetchChallenge()
    verify(repository, never()).register(mdvmToken: any(), authChallenge: any())
  }

  // MARK: - issueAttestation

  @Test
  func issueAttestation_WhenAllDependenciesReady_ReturnsToken() async throws {
    let repository = MockWPBRepository()
    let mdvmInteractor = FakeMDVMInteractor(token: MDVMStoredRegistration(mdvmWIID: "mdvm-id", mdvmToken: "mdvm-token"))
    let sut = makeSUT(repository: repository, mdvmInteractor: mdvmInteractor)

    stub(repository) { mock in
      when(mock.getStoredWIID()).thenReturn("wi-id-123")
      when(mock.fetchChallenge()).thenReturn("challenge-value")
      when(mock.issueAttestation(
        mdvmToken: equal(to: "mdvm-token"),
        authChallenge: equal(to: "challenge-value"),
        wbWIID: equal(to: "wi-id-123"),
        wiaPrivateKey: any()
      )).thenReturn(WPBAttestationResponse(wbWIA: "attestation-token"))
    }

    let result = try await sut.issueAttestation(wiaPrivateKey: wiaPrivateKey)

    #expect(result == "attestation-token")
  }

  @Test
  func issueAttestation_WhenMDVMRegistrationMissing_ThrowsNotRegistered() async {
    let sut = makeSUT(mdvmInteractor: FakeMDVMInteractor())

    await #expect(throws: WPBRepositoryError.notRegistered) {
      _ = try await sut.issueAttestation(wiaPrivateKey: wiaPrivateKey)
    }
  }

  @Test
  func issueAttestation_WhenWIIDMissing_ThrowsNotRegistered() async {
    let repository = MockWPBRepository()
    let mdvmInteractor = FakeMDVMInteractor(token: MDVMStoredRegistration(mdvmWIID: "mdvm-id", mdvmToken: "mdvm-token"))
    stub(repository) { when($0.getStoredWIID()).thenReturn(nil) }
    let sut = makeSUT(repository: repository, mdvmInteractor: mdvmInteractor)

    await #expect(throws: WPBRepositoryError.notRegistered) {
      _ = try await sut.issueAttestation(wiaPrivateKey: wiaPrivateKey)
    }
  }

  @Test
  func issueAttestation_WhenAccountRevoked_ConfirmsRevocationAndRethrows() async {
    let revokedError = WPBRepositoryError.serverError(
      code: WPBServerErrorCode.accountRevoked, description: "", traceID: ""
    )
    let walletRevocationInteractor = WalletRevocationInteractorSpy()
    let sut = makeSUT(
      repository: makeRepository(issueAttestationThrowing: revokedError),
      mdvmInteractor: FakeMDVMInteractor(token: MDVMStoredRegistration(mdvmWIID: "mdvm-id", mdvmToken: "mdvm-token")),
      walletRevocationInteractor: walletRevocationInteractor
    )

    await #expect(throws: revokedError) {
      _ = try await sut.issueAttestation(wiaPrivateKey: wiaPrivateKey)
    }

    #expect(walletRevocationInteractor.confirmRevocationCallCount == 1)
  }

  @Test
  func issueAttestation_WhenOtherServerError_DoesNotConfirmRevocation() async {
    let otherError = WPBRepositoryError.serverError(code: "OTHER", description: "", traceID: "")
    let walletRevocationInteractor = WalletRevocationInteractorSpy()
    let sut = makeSUT(
      repository: makeRepository(issueAttestationThrowing: otherError),
      mdvmInteractor: FakeMDVMInteractor(token: MDVMStoredRegistration(mdvmWIID: "mdvm-id", mdvmToken: "mdvm-token")),
      walletRevocationInteractor: walletRevocationInteractor
    )

    await #expect(throws: otherError) {
      _ = try await sut.issueAttestation(wiaPrivateKey: wiaPrivateKey)
    }

    #expect(walletRevocationInteractor.confirmRevocationCallCount == 0)
  }

  // MARK: - deleteAccount

  @Test
  func deleteAccount_WhenRegisteredAndWIIDStored_CallsRepoAndDeletesWIID() async throws {
    let repository = MockWPBRepository()
    let mdvmInteractor = FakeMDVMInteractor(token: MDVMStoredRegistration(mdvmWIID: "mdvm-id", mdvmToken: "mdvm-token"))
    let sut = makeSUT(repository: repository, mdvmInteractor: mdvmInteractor)

    stub(repository) { mock in
      when(mock.getStoredWIID()).thenReturn("wi-id-123")
      when(mock.fetchChallenge()).thenReturn("challenge-value")
      when(mock.deleteAccount(
        mdvmToken: equal(to: "mdvm-token"),
        authChallenge: equal(to: "challenge-value"),
        wbWIID: equal(to: "wi-id-123")
      )).thenDoNothing()
      when(mock.deleteWIID()).thenDoNothing()
      when(mock.deleteRevocationCode()).thenDoNothing()
    }

    try await sut.deleteAccount()

    verify(repository).deleteWIID()
    verify(repository).deleteRevocationCode()
  }

  @Test
  func deleteAccount_WhenMDVMRegistrationMissing_ThrowsNotRegistered() async {
    let sut = makeSUT(mdvmInteractor: FakeMDVMInteractor())

    await #expect(throws: WPBRepositoryError.notRegistered) {
      try await sut.deleteAccount()
    }
  }
  
  @Test
  func issueAttestation_UsesTokenFromEnsureFreshMDVMToken() async throws {
    let repository = MockWPBRepository()
    let mdvmInteractor = FakeMDVMInteractor(
      token: MDVMStoredRegistration(mdvmWIID: "mdvm-id", mdvmToken: "renewed-token")
    )
    stub(repository) { mock in
      when(mock.getStoredWIID()).thenReturn("wi-id-123")
      when(mock.fetchChallenge()).thenReturn("challenge-value")
      when(mock.issueAttestation(
        mdvmToken: equal(to: "renewed-token"),
        authChallenge: equal(to: "challenge-value"),
        wbWIID: equal(to: "wi-id-123"),
        wiaPrivateKey: any()
      )).thenReturn(WPBAttestationResponse(wbWIA: "attestation-token"))
    }

    let result = try await makeSUT(repository: repository, mdvmInteractor: mdvmInteractor)
      .issueAttestation(wiaPrivateKey: wiaPrivateKey)

    #expect(result == "attestation-token")
    #expect(mdvmInteractor.ensureFreshMDVMTokenCallCount == 1)
  }

  @Test
  func issueAttestation_WhenTokenRenewalThrows_PropagatesErrorWithoutCallingRepository() async {
    let repository = MockWPBRepository()
    let sut = makeSUT(repository: repository, mdvmInteractor: FakeMDVMInteractor(error: StubError()))

    await #expect(throws: StubError()) {
      _ = try await sut.issueAttestation(wiaPrivateKey: wiaPrivateKey)
    }

    verify(repository, never()).fetchChallenge()
    verify(repository, never()).issueAttestation(
      mdvmToken: any(), authChallenge: any(), wbWIID: any(), wiaPrivateKey: any()
    )
  }

  @Test
  func deleteAccount_UsesTokenFromEnsureFreshMDVMToken() async throws {
    let repository = MockWPBRepository()
    let mdvmInteractor = FakeMDVMInteractor(
      token: MDVMStoredRegistration(mdvmWIID: "mdvm-id", mdvmToken: "renewed-token")
    )
    stub(repository) { mock in
      when(mock.getStoredWIID()).thenReturn("wi-id-123")
      when(mock.fetchChallenge()).thenReturn("challenge-value")
      when(mock.deleteAccount(
        mdvmToken: equal(to: "renewed-token"),
        authChallenge: equal(to: "challenge-value"),
        wbWIID: equal(to: "wi-id-123")
      )).thenDoNothing()
      when(mock.deleteWIID()).thenDoNothing()
      when(mock.deleteRevocationCode()).thenDoNothing()
    }

    try await makeSUT(repository: repository, mdvmInteractor: mdvmInteractor).deleteAccount()

    #expect(mdvmInteractor.ensureFreshMDVMTokenCallCount == 1)
    verify(repository).deleteAccount(
      mdvmToken: equal(to: "renewed-token"), authChallenge: any(), wbWIID: any()
    )
  }

  @Test
  func deleteAccount_WhenTokenRenewalThrows_PropagatesErrorAndKeepsLocalData() async {
    let repository = MockWPBRepository()
    let sut = makeSUT(repository: repository, mdvmInteractor: FakeMDVMInteractor(error: StubError()))

    await #expect(throws: StubError()) {
      try await sut.deleteAccount()
    }

    verify(repository, never()).deleteWIID()
    verify(repository, never()).deleteRevocationCode()
  }
  // MARK: - Helpers

  private func makeSUT(
    repository: WPBRepository = MockWPBRepository(),
    mdvmInteractor: MDVMInteractor = FakeMDVMInteractor(),
    walletRevocationInteractor: WalletRevocationInteractor = WalletRevocationInteractorSpy()
  ) -> WPBInteractorImpl {
    WPBInteractorImpl(
      repository: repository,
      mdvmInteractor: mdvmInteractor,
      walletRevocationInteractor: walletRevocationInteractor
    )
  }

  private func makeRepository(issueAttestationThrowing error: Error) -> MockWPBRepository {
    let repository = MockWPBRepository()
    stub(repository) { mock in
      when(mock.getStoredWIID()).thenReturn("wi-id-123")
      when(mock.fetchChallenge()).thenReturn("challenge-value")
      when(mock.issueAttestation(
        mdvmToken: any(), authChallenge: any(), wbWIID: any(), wiaPrivateKey: any()
      )).thenThrow(error)
    }
    return repository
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

private final class FakeMDVMInteractor: MDVMInteractor {
  private let result: Result<MDVMStoredRegistration?, Error>
  private(set) var ensureFreshMDVMTokenCallCount = 0

  init(token: MDVMStoredRegistration? = nil, error: Error? = nil) {
    result = error.map { .failure($0) } ?? .success(token)
  }

  func ensureFreshMDVMToken() async throws -> MDVMStoredRegistration? {
    ensureFreshMDVMTokenCallCount += 1
    return try result.get()
  }
}

private struct StubError: Error, Equatable {}

private final class WalletRevocationInteractorSpy: WalletRevocationInteractor, @unchecked Sendable {
  var isWalletRevoked = false
  var isRevocationRecheckPending = false
  private(set) var confirmRevocationCallCount = 0

  func confirmRevocation() async {
    confirmRevocationCallCount += 1
  }

  func runPendingRecheck() async {}

  func resetAfterRevocation() {}
}
