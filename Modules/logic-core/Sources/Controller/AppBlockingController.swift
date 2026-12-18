//
//  AppBlockingController.swift
//  AppBlockingController
//

import Foundation
import LocalAuthentication
import logic_api
import logic_business
import logic_feature_flags

public protocol AppBlockingController: Sendable {
  var appUpdateURL: URL? { get }

  func blockingState(for rules: Set<AppBlockingRule>) async -> AppBlockingState?
  func refreshFeatureFlagsIfNeeded() async
}

public enum AppBlockingState: Equatable, Sendable {
  case deviceBlocked(MDVMError.DeviceBlockedReason, MDVMError)
  case walletRevoked
  case walletRevocationRecheck
  case platformAuthentication
  case updateRequired(MDVMError.UpdateRequiredReason, MDVMError)
  case minimumAppVersion
}

public enum AppBlockingRule: Hashable, Sendable {
  case deviceBlocked
  case walletRevoked
  case walletRevocationRecheck
  case platformAuthentication
  case updateRequired
  case minimumAppVersion
}

public struct AppBlockingControllerImpl: AppBlockingController {

  private let configLogic: ConfigLogic
  private let featureFlagRepository: FeatureFlagRepository
  private let prefsController: PrefsController
  private let isUITesting: Bool

  public var appUpdateURL: URL? {
    guard
      let value = "APP_UPDATE_URL".optionalValueFromBundle,
      let url = URL(string: value)
    else {
      return nil
    }
    return url
  }

  public init(
    configLogic: ConfigLogic,
    featureFlagRepository: FeatureFlagRepository,
    prefsController: PrefsController,
    isUITesting: Bool = false
  ) {
    self.configLogic = configLogic
    self.featureFlagRepository = featureFlagRepository
    self.prefsController = prefsController
    self.isUITesting = isUITesting
  }

  public func blockingState(for rules: Set<AppBlockingRule>) async -> AppBlockingState? {
    // Important: A non-fixable block takes precedence every other blocking reason
    if rules.contains(.deviceBlocked),
       let error = await MainActor.run(body: { AppState.shared.deviceBlockedError }),
       case .deviceBlocked(let reason) = error.kind {
      return .deviceBlocked(reason, error)
    }
    if rules.contains(.walletRevoked), isWalletRevoked() {
      return .walletRevoked
    }
    if rules.contains(.platformAuthentication), isPlatformAuthenticationNotEnabled() {
      return .platformAuthentication
    }
    if rules.contains(.updateRequired),
       let error = await MainActor.run(body: { AppState.shared.updateRequiredError }),
       case .updateRequired(let reason) = error.kind {
      return .updateRequired(reason, error)
    }
    if rules.contains(.minimumAppVersion), await isMinimumAppVersionBlocked() {
      return .minimumAppVersion
    }
    if rules.contains(.walletRevocationRecheck), !isWalletRevoked(), isRevocationRecheckPending() {
      return .walletRevocationRecheck
    }
    return nil
  }

  public func refreshFeatureFlagsIfNeeded() async {
    await featureFlagRepository.refreshFlagsIfNeeded()
  }

  private func isWalletRevoked() -> Bool {
    prefsController.getBool(forKey: .walletRevoked)
  }

  private func isRevocationRecheckPending() -> Bool {
    prefsController.getBool(forKey: .walletRevocationRecheckPending)
  }

  private func isPlatformAuthenticationNotEnabled() -> Bool {
    if isUITesting { return false }
    let context = LAContext()
    var error: NSError?

    return !context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error)
  }

  private func isMinimumAppVersionBlocked() async -> Bool {
    let minimumAppVersion = await featureFlagRepository.getFlagValue(.minimumAppVersion)
    guard
      let currentVersion = SemanticVersion(configLogic.appVersion),
      let requiredVersion = SemanticVersion(minimumAppVersion)
    else {
      return false
    }
    return currentVersion < requiredVersion
  }
}
