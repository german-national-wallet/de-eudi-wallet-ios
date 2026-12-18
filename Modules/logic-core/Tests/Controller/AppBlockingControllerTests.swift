//
//  AppBlockingControllerTests.swift
//  logic-core
//
//  Created by Tamas Dancsi on 18.05.26.
//

import Foundation
import Testing

@testable import logic_api
@testable import logic_business
@testable import logic_core
@testable import logic_feature_flags

extension SharedAppStateTests {
struct AppBlockingControllerTests {

  @Test
  func blockingState_WhenCurrentVersionIsBelowMinimum_BlocksApp() async {
    let sut = makeSUT(appVersion: "1.0.0", minimumAppVersion: "1.0.1")

    let state = await sut.blockingState(for: [.minimumAppVersion])

    #expect(state == .minimumAppVersion)
  }

  @Test
  func blockingState_WhenCurrentVersionEqualsMinimum_AllowsApp() async {
    let sut = makeSUT(appVersion: "1.0.0", minimumAppVersion: "1.0.0")

    let state = await sut.blockingState(for: [.minimumAppVersion])

    #expect(state == nil)
  }

  @Test
  func blockingState_WhenCurrentVersionIsAboveMinimum_AllowsApp() async {
    let sut = makeSUT(appVersion: "1.0.1", minimumAppVersion: "1.0.0")

    let state = await sut.blockingState(for: [.minimumAppVersion])

    #expect(state == nil)
  }

  @Test
  func blockingState_WhenMinimumVersionIsInvalid_AllowsApp() async {
    let sut = makeSUT(appVersion: "1.0.0", minimumAppVersion: "latest")

    let state = await sut.blockingState(for: [.minimumAppVersion])

    #expect(state == nil)
  }

  @Test
  func blockingState_WhenMinimumVersionRuleIsNotRequested_AllowsApp() async {
    let sut = makeSUT(appVersion: "1.0.0", minimumAppVersion: "9.0.0")

    let state = await sut.blockingState(for: [])

    #expect(state == nil)
  }

  @Test
  func blockingState_WhenUITesting_IgnoresPlatformAuthentication() async {
    let sut = makeSUT(isUITesting: true)

    let state = await sut.blockingState(for: [.platformAuthentication])

    #expect(state == nil)
  }

  @Test
  func blockingState_WhenRevocationRecheckIsPending_BlocksWithRecheck() async {
    let prefs = AppBlockingPrefsControllerFake()
    prefs.setValue(true, forKey: .walletRevocationRecheckPending)
    let sut = makeSUT(prefsController: prefs)

    let state = await sut.blockingState(for: [.walletRevoked, .walletRevocationRecheck])

    #expect(state == .walletRevocationRecheck)
  }

  @Test
  func blockingState_WhenRevokedAndRecheckPending_PrefersRevoked() async {
    let prefs = AppBlockingPrefsControllerFake()
    prefs.setValue(true, forKey: .walletRevoked)
    prefs.setValue(true, forKey: .walletRevocationRecheckPending)
    let sut = makeSUT(prefsController: prefs)

    let revoked = await sut.blockingState(for: [.walletRevoked, .walletRevocationRecheck])
    let recheckOnly = await sut.blockingState(for: [.walletRevocationRecheck])

    #expect(revoked == .walletRevoked)
    /// A revoked wallet never shows the recheck block, even when only the recheck rule is evaluated.
    #expect(recheckOnly == nil)
  }

  @Test
  func blockingState_WhenAppIsOutdatedAndRecheckPending_PrefersMinimumAppVersion() async {
    let prefs = AppBlockingPrefsControllerFake()
    prefs.setValue(true, forKey: .walletRevocationRecheckPending)
    let sut = makeSUT(appVersion: "1.0.0", minimumAppVersion: "1.0.1", prefsController: prefs)

    let state = await sut.blockingState(for: [.walletRevocationRecheck, .minimumAppVersion])

    /// The recheck comes last in the start-up order: the MDVM rejects outdated apps, so it could never conclude.
    #expect(state == .minimumAppVersion)
  }

  @Test
  func refreshFeatureFlagsIfNeeded_AsksRepositoryToRefresh() async {
    let repository = AppBlockingFeatureFlagRepositorySpy()
    let sut = makeSUT(featureFlagRepository: repository)

    await sut.refreshFeatureFlagsIfNeeded()

    #expect(repository.refreshCallCount == 1)
  }

  @Test
  func blockingState_WhenDeviceIsBlocked_OutranksMinimumAppVersion() async {
    let blocked = MDVMError(backendError: .serverError(
      code: MDVMServerErrorCode.invalidBootloaderState,
      description: "",
      traceID: "trace-id"
    ))
    let sut = makeSUT(appVersion: "1.0.0", minimumAppVersion: "2.0.0")
    await MainActor.run { AppState.shared.deviceBlockedError = blocked }
    defer { AppState.shared.deviceBlockedError = nil }

    let state = await sut.blockingState(for: [.deviceBlocked, .minimumAppVersion])

    #expect(state == .deviceBlocked(.invalidBootloaderState, blocked))
  }

  private func makeSUT(
    appVersion: String = "1.0.0",
    minimumAppVersion: String = "0.0.0",
    featureFlagRepository: AppBlockingFeatureFlagRepositorySpy? = nil,
    prefsController: PrefsController = PrefsControllerImpl(),
    isUITesting: Bool = false
  ) -> AppBlockingControllerImpl {
    let repository = featureFlagRepository ?? AppBlockingFeatureFlagRepositorySpy()
    repository.minimumAppVersion = minimumAppVersion
    return AppBlockingControllerImpl(
      configLogic: AppBlockingConfigLogicStub(appVersion: appVersion),
      featureFlagRepository: repository,
      prefsController: prefsController,
      isUITesting: isUITesting
    )
  }
}
}

/// In-memory prefs, so the revocation flags never leak into the shared UserDefaults between tests.
private final class AppBlockingPrefsControllerFake: PrefsController, @unchecked Sendable {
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

private final class AppBlockingConfigLogicStub: ConfigLogic, @unchecked Sendable {

  let appVersion: String

  init(appVersion: String) {
    self.appVersion = appVersion
  }

  var appBuild: String { "" }

  var walletHostUrl: String { "" }
  var appBuildType: AppBuildType { .DEBUG }
  var appBuildVariant: AppBuildVariant { .DEV }
  var changelogUrl: URL? { nil }
  var vciIssuerName: String? { nil }
  var vciIssuerURL: String? { nil }
  var walletOTLPURL: String { "" }
  var pidMsoMdocConfigId: String { "pid-mso-mdoc_4" }
  var pidSdJwtConfigId: String { "pid-sd-jwt_4" }
  var keyChainConfig: KeyChainConfig {
    KeyChainConfig(documentStorageServiceName: "")
  }
  var raspKeyID: String? { nil }
}

private final class AppBlockingFeatureFlagRepositorySpy: FeatureFlagRepository, @unchecked Sendable {

  var minimumAppVersion = "0.0.0"
  private(set) var refreshCallCount = 0

  func getFlagValue<T>(_ flag: FeatureFlag<T>) async -> T {
    if flag.key == FeatureFlag<String>.minimumAppVersion.key,
       let value = minimumAppVersion as? T {
      return value
    }
    return flag.defaultValue
  }

  func refreshFlagsIfNeeded() async {
    refreshCallCount += 1
  }
}
