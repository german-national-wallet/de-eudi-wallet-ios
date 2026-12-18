//
//  WalletRevocationInteractor.swift
//  logic-core
//

import Foundation
import UIKit
import logic_api
import logic_business

public protocol WalletRevocationInteractor: Sendable {
  var isWalletRevoked: Bool { get }

  var isRevocationRecheckPending: Bool { get }

  func confirmRevocation() async
  /// Re-asks the MDVM once for a pending recheck, without the propagation retry of `confirmRevocation()`.
  func runPendingRecheck() async
  func resetAfterRevocation()
}

public extension WalletRevocationInteractor {

  func confirmingRevocation<T>(
    whenFailingWith revokedCode: String,
    _ operation: () async throws -> T
  ) async throws -> T {
    do {
      return try await operation()
    } catch let error as BackendError where error.errorCode == revokedCode && !isWalletRevoked {
      await confirmRevocation()
      throw error
    }
  }
}

public final class WalletRevocationInteractorImpl: WalletRevocationInteractor {

  private static let propagationRetryDelay: TimeInterval = 3

  private let renewalService: MDVMTokenRenewalService
  private let store: WalletRevocationStore
  private let prefsController: PrefsController
  private let logger: Logging?
  private let isProtectedDataAvailable: @Sendable () async -> Bool
  private let confirmationQueue = SerialTaskQueue()

  public init(
    renewalService: MDVMTokenRenewalService,
    store: WalletRevocationStore,
    prefsController: PrefsController,
    logger: Logging?,
    isProtectedDataAvailable: @escaping @Sendable () async -> Bool = {
      await MainActor.run { UIApplication.shared.isProtectedDataAvailable }
    }
  ) {
    self.renewalService = renewalService
    self.store = store
    self.prefsController = prefsController
    self.logger = logger
    self.isProtectedDataAvailable = isProtectedDataAvailable
  }

  public var isWalletRevoked: Bool {
    store.isWalletRevoked
  }

  public var isRevocationRecheckPending: Bool {
    store.isRecheckPending
  }

  public func confirmRevocation() async {
    await confirmationQueue.run { [self] in
      await confirm()
    }
  }

  /// The propagation retry is only needed right after the push: by the time of a recheck the revocation has reached the MDVM.
  public func runPendingRecheck() async {
    await confirmationQueue.run { [self] in
      guard !isWalletRevoked, store.isRecheckPending else { return }
      await attemptConfirmation(isRetryAllowed: false)
    }
  }

  private func confirm() async {
    guard !isWalletRevoked else {
      store.markRevoked()
      return
    }
    store.setRecheckPending()
    await attemptConfirmation(isRetryAllowed: true)
  }

  private func attemptConfirmation(isRetryAllowed: Bool) async {
    do {
      try await renewalService.renewMDVMTokenIgnoringFreshness()

      guard isRetryAllowed else {
        logger?.d("[Revocation] renewal still succeeds, wallet is not revoked")
        store.clearRecheckPending()
        return
      }
      logger?.d("[Revocation] renewal succeeded, retrying once for propagation")
      try? await Task.sleep(nanoseconds: UInt64(Self.propagationRetryDelay * 1_000_000_000))
      await attemptConfirmation(isRetryAllowed: false)
    } catch let error as BackendError where error.errorCode == MDVMServerErrorCode.revoked {
      store.markRevoked()
      store.clearRecheckPending()
    } catch let error as BackendError where error.errorCode == MDVMServerErrorCode.accountNotFound {
      logger?.d("[Revocation] MDVM account not found, dropping the pending recheck")
      store.clearRecheckPending()
    } catch BackendError.notRegistered {
      guard await isProtectedDataAvailable() else {
        logger?.d("[Revocation] registration unreadable while the device is locked, keeping the pending recheck")
        return
      }
      logger?.d("[Revocation] no MDVM registration, dropping the pending recheck")
      store.clearRecheckPending()
    } catch {
      logger?.e("[Revocation] could not confirm revocation, leaving the wallet unlocked: \(error.logDescriptor)")
    }
  }

  public func resetAfterRevocation() {
    prefsController.remove(forKey: .biometryEnabled)
    prefsController.remove(forKey: .hasSeenRevocationCode)
    store.clearRevoked()
    store.clearRecheckPending()
    logger?.d("[Revocation] local state reset, the wallet can be set up again")
  }

}

private actor SerialTaskQueue {
  private var tail: Task<Void, Never>?

  func run(_ work: @escaping @Sendable () async -> Void) async {
    let previous = tail
    let task = Task {
      await previous?.value
      await work()
    }
    tail = task
    await task.value
  }
}
