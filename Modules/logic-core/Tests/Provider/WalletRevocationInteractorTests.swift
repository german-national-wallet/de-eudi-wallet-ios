//
//  WalletRevocationInteractorTests.swift
//  logic-core
//

import Foundation
import Testing

@testable import logic_core
@testable import logic_api
@testable import logic_business

struct WalletRevocationInteractorTests {

  // MARK: - Confirmation

  @Test
  func confirmRevocation_WhenMDVMAnswersRevoked_MarksTheWalletRevoked() async {
    let prefs = FakePrefsController()
    let renewal = FakeRenewalService(
      error: BackendError.serverError(code: MDVMServerErrorCode.revoked, description: "revoked", traceID: "t-1")
    )
    let sut = makeSUT(renewal: renewal, prefs: prefs)

    await sut.confirmRevocation()

    #expect(sut.isWalletRevoked)
    #expect(renewal.callCount == 1)
  }

  @Test
  func confirmRevocation_WhenRenewalFailsWithANetworkError_DoesNotLock() async {
    /// The document is explicit: only the REVOKED answer confirms a revocation, never a transient
    /// failure. Locking here would brick a perfectly valid wallet whenever the network is down.
    let sut = makeSUT(renewal: FakeRenewalService(error: BackendError.unknown))

    await sut.confirmRevocation()

    #expect(sut.isWalletRevoked == false)
  }

  @Test
  func confirmRevocation_WhenRenewalFailsWithAnotherServerError_DoesNotLock() async {
    let sut = makeSUT(
      renewal: FakeRenewalService(
        error: BackendError.serverError(code: "IOS_ATTESTATION_FAILURE", description: "nope", traceID: "t-2")
      )
    )

    await sut.confirmRevocation()

    #expect(sut.isWalletRevoked == false)
  }

  @Test
  func confirmRevocation_WhenThereIsNoRegistration_DoesNotLock() async {
    let sut = makeSUT(renewal: FakeRenewalService(error: BackendError.notRegistered))

    await sut.confirmRevocation()

    #expect(sut.isWalletRevoked == false)
  }

  // MARK: - Propagation race

  @Test
  func confirmRevocation_WhenRenewalKeepsSucceeding_DoesNotLockAndRetriesOnce() async {
    let renewal = FakeRenewalService(error: nil)
    let sut = makeSUT(renewal: renewal)

    await sut.confirmRevocation()

    #expect(sut.isWalletRevoked == false)
    /// A user-initiated revocation may not have reached the MDVM yet, so one retry is expected.
    #expect(renewal.callCount == 2)
  }

  @Test
  func confirmRevocation_WhenRevocationPropagatesOnTheRetry_Locks() async {
    let renewal = FakeRenewalService(
      errorsInOrder: [
        nil,
        BackendError.serverError(code: MDVMServerErrorCode.revoked, description: "revoked", traceID: "t-3")
      ]
    )
    let sut = makeSUT(renewal: renewal)

    await sut.confirmRevocation()

    #expect(sut.isWalletRevoked)
    #expect(renewal.callCount == 2)
  }

  // MARK: - Already revoked

  @Test
  func confirmRevocation_WhenAlreadyRevoked_DoesNotCallTheBackendAgain() async {
    let prefs = FakePrefsController()
    prefs.setValue(true, forKey: .walletRevoked)
    let renewal = FakeRenewalService(error: nil)
    let sut = makeSUT(renewal: renewal, prefs: prefs)

    await sut.confirmRevocation()

    #expect(sut.isWalletRevoked)
    /// Re-announced so the lock is applied even if the app was killed before it could be shown,
    /// but the MDVM must not be contacted again while the wallet is already known to be revoked.
    #expect(renewal.callCount == 0)
  }

  @Test
  func isWalletRevoked_WhenFlagWasPersistedEarlier_SurvivesANewInstance() async {
    let prefs = FakePrefsController()
    let renewal = FakeRenewalService(
      error: BackendError.serverError(code: MDVMServerErrorCode.revoked, description: "revoked", traceID: "t-4")
    )
    await makeSUT(renewal: renewal, prefs: prefs).confirmRevocation()

    /// A fresh interactor over the same storage still reports the wallet as revoked, which is what
    /// keeps the lock in place across relaunches.
    #expect(makeSUT(renewal: FakeRenewalService(error: nil), prefs: prefs).isWalletRevoked)
  }

  // MARK: - Reset

  @Test
  func resetAfterRevocation_ClearsTheLockSoTheWalletCanBeSetUpAgain() async {
    let prefs = FakePrefsController()
    let renewal = FakeRenewalService(
      error: BackendError.serverError(code: MDVMServerErrorCode.revoked, description: "revoked", traceID: "t-5")
    )
    let sut = makeSUT(renewal: renewal, prefs: prefs)
    await sut.confirmRevocation()
    #expect(sut.isWalletRevoked)

    sut.resetAfterRevocation()

    #expect(sut.isWalletRevoked == false)
    /// A fresh instance over the same storage must agree, otherwise the lock would come back on the
    /// next launch and the user could never get out of it.
    #expect(makeSUT(renewal: FakeRenewalService(error: nil), prefs: prefs).isWalletRevoked == false)
  }

  @Test
  func resetAfterRevocation_ClearsTheLocalTracesAFreshInstallWouldNotHave() async {
    let prefs = FakePrefsController()
    prefs.setValue(true, forKey: .biometryEnabled)
    prefs.setValue(true, forKey: .hasSeenRevocationCode)
    let sut = makeSUT(renewal: FakeRenewalService(error: nil), prefs: prefs)

    sut.resetAfterRevocation()

    #expect(prefs.getBool(forKey: .biometryEnabled) == false)
    /// Re-shown for the new Wallet Instance, which gets its own revocation code.
    #expect(prefs.getBool(forKey: .hasSeenRevocationCode) == false)
  }

  @Test
  func confirmRevocation_AfterAReset_CanLockAgain() async {
    let prefs = FakePrefsController()
    let renewal = FakeRenewalService(
      error: BackendError.serverError(code: MDVMServerErrorCode.revoked, description: "revoked", traceID: "t-6")
    )
    let sut = makeSUT(renewal: renewal, prefs: prefs)
    await sut.confirmRevocation()
    sut.resetAfterRevocation()

    /// The reset must not make the app immune to a later revocation of the new Wallet Instance.
    await sut.confirmRevocation()

    #expect(sut.isWalletRevoked)
  }

  // MARK: - Recheck flag

  @Test
  func confirmRevocation_SetsTheRecheckFlagBeforeContactingTheMDVM() async {
    let prefs = FakePrefsController()
    let probe = FlagProbe()
    let renewal = FakeRenewalService(error: nil)
    /// Capture the flag at the moment the renewal starts: it must already be persisted so a renewal
    /// the OS kills midway still blocks at the next start-up.
    renewal.onRenew = { probe.value = prefs.getBool(forKey: .walletRevocationRecheckPending) }
    let sut = makeSUT(renewal: renewal, prefs: prefs)

    await sut.confirmRevocation()

    #expect(probe.value)
  }

  @Test
  func confirmRevocation_WhenRenewalConclusivelySucceeds_ClearsTheRecheckFlag() async {
    let prefs = FakePrefsController()
    let sut = makeSUT(renewal: FakeRenewalService(error: nil), prefs: prefs)

    await sut.confirmRevocation()

    #expect(sut.isWalletRevoked == false)
    #expect(prefs.getBool(forKey: .walletRevocationRecheckPending) == false)
    #expect(sut.isRevocationRecheckPending == false)
  }

  @Test
  func confirmRevocation_WhenRevocationPropagatesOnTheRetry_ClearsTheRecheckFlag() async {
    let prefs = FakePrefsController()
    let renewal = FakeRenewalService(
      errorsInOrder: [
        nil,
        BackendError.serverError(code: MDVMServerErrorCode.revoked, description: "revoked", traceID: "t-rf1")
      ]
    )
    let sut = makeSUT(renewal: renewal, prefs: prefs)

    await sut.confirmRevocation()

    #expect(sut.isWalletRevoked)
    #expect(prefs.getBool(forKey: .walletRevocationRecheckPending) == false)
  }

  @Test
  func confirmRevocation_WhenMDVMAnswersRevoked_PersistsRevokedAndClearsTheRecheckFlag() async {
    let prefs = FakePrefsController()
    let renewal = FakeRenewalService(
      error: BackendError.serverError(code: MDVMServerErrorCode.revoked, description: "revoked", traceID: "t-rf2")
    )
    let sut = makeSUT(renewal: renewal, prefs: prefs)

    await sut.confirmRevocation()

    /// The revocation is persisted, and the recheck is no longer owed: the wallet_revoked block takes over.
    #expect(prefs.getBool(forKey: .walletRevoked))
    #expect(prefs.getBool(forKey: .walletRevocationRecheckPending) == false)
  }

  @Test
  func confirmRevocation_WhenRenewalFailsTransiently_LeavesTheRecheckFlagSet() async {
    let prefs = FakePrefsController()
    let sut = makeSUT(renewal: FakeRenewalService(error: BackendError.unknown), prefs: prefs)

    await sut.confirmRevocation()

    #expect(sut.isWalletRevoked == false)
    /// Inconclusive: the flag must survive so the recheck repeats and keeps blocking at the next start-up.
    #expect(prefs.getBool(forKey: .walletRevocationRecheckPending))
    #expect(sut.isRevocationRecheckPending)
  }

  @Test
  func confirmRevocation_WhenThereIsNoRegistration_ClearsTheRecheckFlag() async {
    let prefs = FakePrefsController()
    let sut = makeSUT(renewal: FakeRenewalService(error: BackendError.notRegistered), prefs: prefs)

    await sut.confirmRevocation()

    /// No registration, no activated wallet instance: there is nothing to recheck, so the block must not persist.
    #expect(sut.isWalletRevoked == false)
    #expect(prefs.getBool(forKey: .walletRevocationRecheckPending) == false)
  }

  @Test
  func confirmRevocation_WhenRegistrationIsUnreadableWhileLocked_KeepsTheRecheckFlag() async {
    let prefs = FakePrefsController()
    let sut = makeSUT(
      renewal: FakeRenewalService(error: BackendError.notRegistered),
      prefs: prefs,
      isDeviceUnlocked: false
    )

    await sut.confirmRevocation()

    /// A push handled while the device is locked cannot read the keychain: that says nothing about revocation.
    #expect(sut.isWalletRevoked == false)
    #expect(prefs.getBool(forKey: .walletRevocationRecheckPending))
  }

  @Test
  func runPendingRecheck_WhenRegistrationIsUnreadableWhileLocked_KeepsTheRecheckFlag() async {
    let prefs = FakePrefsController()
    prefs.setValue(true, forKey: .walletRevocationRecheckPending)
    let sut = makeSUT(
      renewal: FakeRenewalService(error: BackendError.notRegistered),
      prefs: prefs,
      isDeviceUnlocked: false
    )

    await sut.runPendingRecheck()

    #expect(sut.isRevocationRecheckPending)
  }

  @Test
  func runPendingRecheck_WhenThereIsNoRegistrationOnAnUnlockedDevice_ClearsTheRecheckFlag() async {
    let prefs = FakePrefsController()
    prefs.setValue(true, forKey: .walletRevocationRecheckPending)
    let sut = makeSUT(renewal: FakeRenewalService(error: BackendError.notRegistered), prefs: prefs)

    await sut.runPendingRecheck()

    #expect(sut.isRevocationRecheckPending == false)
  }

  @Test
  func confirmRevocation_WhenMDVMAccountIsNotFound_ClearsTheRecheckFlagWithoutLocking() async {
    let prefs = FakePrefsController()
    let renewal = FakeRenewalService(
      error: BackendError.serverError(code: MDVMServerErrorCode.accountNotFound, description: "not found", traceID: "t-nf1")
    )
    let sut = makeSUT(renewal: renewal, prefs: prefs)

    await sut.confirmRevocation()

    /// Retrying can never change this answer: keeping the flag would block every launch until a reinstall.
    #expect(sut.isWalletRevoked == false)
    #expect(prefs.getBool(forKey: .walletRevocationRecheckPending) == false)
    #expect(renewal.callCount == 1)
  }

  @Test
  func runPendingRecheck_WhenMDVMAccountIsNotFound_ClearsTheRecheckFlag() async {
    let prefs = FakePrefsController()
    prefs.setValue(true, forKey: .walletRevocationRecheckPending)
    let renewal = FakeRenewalService(
      error: BackendError.serverError(code: MDVMServerErrorCode.accountNotFound, description: "not found", traceID: "t-nf2")
    )
    let sut = makeSUT(renewal: renewal, prefs: prefs)

    await sut.runPendingRecheck()

    #expect(sut.isWalletRevoked == false)
    #expect(sut.isRevocationRecheckPending == false)
  }

  @Test
  func confirmRevocation_WhenCalledConcurrently_RunsOneConfirmationAtATime() async {
    let renewal = FakeRenewalService(error: BackendError.unknown)
    renewal.suspension = 50_000_000
    let sut = makeSUT(renewal: renewal)

    async let push: Void = sut.confirmRevocation()
    async let recheck: Void = sut.confirmRevocation()
    _ = await (push, recheck)

    /// Both callers ran their own confirmation, but never two renewals at once.
    #expect(renewal.callCount == 2)
    #expect(renewal.maxConcurrentRenewals == 1)
  }

  @Test
  func resetAfterRevocation_ClearsTheRecheckFlag() async {
    let prefs = FakePrefsController()
    prefs.setValue(true, forKey: .walletRevocationRecheckPending)
    let sut = makeSUT(renewal: FakeRenewalService(error: nil), prefs: prefs)

    sut.resetAfterRevocation()

    #expect(prefs.getBool(forKey: .walletRevocationRecheckPending) == false)
  }

  // MARK: - Pending recheck

  @Test
  func runPendingRecheck_WhenRenewalSucceeds_ChecksOnceAndClearsTheRecheckFlag() async {
    let prefs = FakePrefsController()
    prefs.setValue(true, forKey: .walletRevocationRecheckPending)
    let renewal = FakeRenewalService(error: nil)
    let sut = makeSUT(renewal: renewal, prefs: prefs)

    await sut.runPendingRecheck()

    /// No propagation retry: the user waits on "Try again", and the revocation reached the MDVM long ago.
    #expect(renewal.callCount == 1)
    #expect(sut.isRevocationRecheckPending == false)
    #expect(sut.isWalletRevoked == false)
  }

  @Test
  func runPendingRecheck_WhenMDVMAnswersRevoked_PersistsRevokedAndClearsTheRecheckFlag() async {
    let prefs = FakePrefsController()
    prefs.setValue(true, forKey: .walletRevocationRecheckPending)
    let renewal = FakeRenewalService(
      error: BackendError.serverError(code: MDVMServerErrorCode.revoked, description: "revoked", traceID: "t-rc1")
    )
    let sut = makeSUT(renewal: renewal, prefs: prefs)

    await sut.runPendingRecheck()

    #expect(prefs.getBool(forKey: .walletRevoked))
    #expect(prefs.getBool(forKey: .walletRevocationRecheckPending) == false)
  }

  @Test
  func runPendingRecheck_WhenRenewalFailsTransiently_LeavesTheRecheckFlagSet() async {
    let prefs = FakePrefsController()
    prefs.setValue(true, forKey: .walletRevocationRecheckPending)
    let sut = makeSUT(renewal: FakeRenewalService(error: BackendError.unknown), prefs: prefs)

    await sut.runPendingRecheck()

    #expect(sut.isWalletRevoked == false)
    #expect(sut.isRevocationRecheckPending)
  }

  @Test
  func runPendingRecheck_WhenNoRecheckIsPending_DoesNotContactTheMDVM() async {
    let renewal = FakeRenewalService(error: nil)
    let sut = makeSUT(renewal: renewal)

    await sut.runPendingRecheck()

    #expect(renewal.callCount == 0)
  }

  @Test
  func runPendingRecheck_WhenAlreadyRevoked_DoesNotContactTheMDVM() async {
    let prefs = FakePrefsController()
    prefs.setValue(true, forKey: .walletRevoked)
    prefs.setValue(true, forKey: .walletRevocationRecheckPending)
    let renewal = FakeRenewalService(error: nil)
    let sut = makeSUT(renewal: renewal, prefs: prefs)

    await sut.runPendingRecheck()

    #expect(renewal.callCount == 0)
  }

  @Test
  func runPendingRecheck_WhileAConfirmationRuns_WaitsForIt() async {
    let renewal = FakeRenewalService(error: BackendError.unknown)
    renewal.suspension = 50_000_000
    let prefs = FakePrefsController()
    prefs.setValue(true, forKey: .walletRevocationRecheckPending)
    let sut = makeSUT(renewal: renewal, prefs: prefs)

    async let push: Void = sut.confirmRevocation()
    async let recheck: Void = sut.runPendingRecheck()
    _ = await (push, recheck)

    /// Both renew whichever starts first (the transient failure keeps the flag set), but never at the same time.
    #expect(renewal.callCount == 2)
    #expect(renewal.maxConcurrentRenewals == 1)
  }

  // MARK: - Helpers

  private func makeSUT(
    renewal: FakeRenewalService,
    prefs: FakePrefsController = FakePrefsController(),
    isDeviceUnlocked: Bool = true
  ) -> WalletRevocationInteractorImpl {
    WalletRevocationInteractorImpl(
      renewalService: renewal,
      store: WalletRevocationStoreImpl(prefsController: prefs, logger: nil),
      prefsController: prefs,
      logger: nil,
      isProtectedDataAvailable: { isDeviceUnlocked }
    )
  }
}

/// Observes a boolean captured from inside a renewal call, without capturing a mutable local.
private final class FlagProbe: @unchecked Sendable {
  var value = false
}

private final class FakeRenewalService: MDVMTokenRenewalService, @unchecked Sendable {
  private let lock = NSLock()
  private var errorsInOrder: [Error?]
  private var inFlight = 0
  private(set) var callCount = 0
  private(set) var maxConcurrentRenewals = 0
  /// Runs at the start of each renewal, before it succeeds or throws (to inspect persisted state).
  var onRenew: (@Sendable () -> Void)?
  /// Nanoseconds each renewal stays in flight, so overlapping calls would be observable.
  var suspension: UInt64 = 0

  init(error: Error?) {
    self.errorsInOrder = [error]
  }

  init(errorsInOrder: [Error?]) {
    self.errorsInOrder = errorsInOrder
  }

  func renewMDVMTokenIgnoringFreshness() async throws {
    onRenew?()
    let error = lock.withLock {
      inFlight += 1
      maxConcurrentRenewals = max(maxConcurrentRenewals, inFlight)
      let error = callCount < errorsInOrder.count ? errorsInOrder[callCount] : errorsInOrder.last ?? nil
      callCount += 1
      return error
    }
    if suspension > 0 {
      try? await Task.sleep(nanoseconds: suspension)
    }
    lock.withLock { inFlight -= 1 }
    if let error {
      throw error
    }
  }
}

private final class FakePrefsController: PrefsController, @unchecked Sendable {
  private var storage: [String: Any] = [:]

  func setValue(_ value: Any?, forKey key: Prefs.Key) { storage[key.rawValue] = value }
  func getString(forKey key: Prefs.Key) -> String? { storage[key.rawValue] as? String }
  func getOptionalString(forKey key: Prefs.Key) -> String { getString(forKey: key) ?? "" }
  func getBool(forKey key: Prefs.Key) -> Bool { storage[key.rawValue] as? Bool ?? false }
  func getFloat(forKey key: Prefs.Key) -> Float { storage[key.rawValue] as? Float ?? 0 }
  func getInt(forKey key: Prefs.Key) -> Int { storage[key.rawValue] as? Int ?? 0 }
  func remove(forKey key: Prefs.Key) { storage.removeValue(forKey: key.rawValue) }
  func getValue(forKey key: Prefs.Key) -> Any? { storage[key.rawValue] }
  func getUserLocale() -> String { "en_GB" }
  func fetchAndDeleteValue(forKey key: Prefs.Key) -> Any? {
    let value = storage[key.rawValue]
    remove(forKey: key)
    return value
  }
  func saveObject<T: Encodable>(_ object: T, forKey key: Prefs.Key) {
    storage[key.rawValue] = try? JSONEncoder().encode(object)
  }
  func getObject<T: Decodable>(forKey key: Prefs.Key, as type: T.Type) -> T? {
    guard let data = storage[key.rawValue] as? Data else { return nil }
    return try? JSONDecoder().decode(T.self, from: data)
  }
}
