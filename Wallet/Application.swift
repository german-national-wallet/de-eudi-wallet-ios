/*
 * Copyright (c) 2023 European Commission
 *
 * Licensed under the EUPL, Version 1.2 or - as soon they will be approved by the European
 * Commission - subsequent versions of the EUPL (the "Licence"); You may not use this work
 * except in compliance with the Licence.
 *
 * You may obtain a copy of the Licence at:
 * https://joinup.ec.europa.eu/software/page/eupl
 *
 * Unless required by applicable law or agreed to in writing, software distributed under
 * the Licence is distributed on an "AS IS" basis, WITHOUT WARRANTIES OR CONDITIONS OF
 * ANY KIND, either express or implied. See the Licence for the specific language
 * governing permissions and limitations under the Licence.
 */
import SwiftUI
import PartialSheet
import logic_assembly
import feature_common
import logic_business

@main
struct Application: App {

  @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
  @Environment(\.scenePhase) var scenePhase

  @State var blurType: BlurType = .none
  @State var toolbarConfig: UIConfig.ToolBar = .init(Theme.shared.color.surface)
  @State private var blockingScreen: AppBlockingState?
  @State private var isRunningRevocationRecheck = false
  @StateObject private var appErrorPopupViewModel = ConfirmationPopupViewModel()

  private let routerHost: RouterHost
  private let appBlockingController: AppBlockingController
  private let deepLinkController: DeepLinkController
  private let walletKitController: WalletKitController
  private let keyChainController: KeyChainController
  private let debugConfigController: DebugConfigController
  private let walletRevocationInteractor: WalletRevocationInteractor
  private let prefsController: PrefsController

  init() {
    DIGraph.assembleDependenciesGraph()
   
    self.routerHost = DIGraph.resolver.force(RouterHost.self)
    self.appBlockingController = DIGraph.resolver.force(AppBlockingController.self)
    self.deepLinkController = DIGraph.resolver.force(DeepLinkController.self)
    self.walletKitController = DIGraph.resolver.force(WalletKitController.self)
    self.keyChainController = DIGraph.resolver.force(KeyChainController.self)
    self.debugConfigController = DIGraph.resolver.force(DebugConfigController.self)
    self.walletRevocationInteractor = DIGraph.resolver.force(WalletRevocationInteractor.self)
    self.prefsController = DIGraph.resolver.force(PrefsController.self)
    
    self.toolbarConfig = routerHost.getToolbarConfig()

#if DEBUG
    if CommandLine.arguments.contains("--ui-testing") {
      // Start a UI-test run from a clean wallet: wipe all stored documents and the
      if CommandLine.arguments.contains("--reset-wallet") {
        keyChainController.clearAllKeychainItems()
        // Also reset the "revocation onboarding seen" flag so a reset wallet
        // re-shows the revocation screens, giving UI tests a deterministic state.
        DIGraph.resolver.force(PrefsController.self).remove(forKey: .hasSeenRevocationCode)
        DIGraph.resolver.force(PrefsController.self).remove(forKey: .hasSeenAppIntro)
        DIGraph.resolver.force(PrefsController.self).remove(forKey: .hasSeenPlatformAuthIntro)
        DIGraph.resolver.force(PrefsController.self).remove(forKey: .hasAcceptedPrivacyPolicy)
        DIGraph.resolver.force(PrefsController.self).remove(forKey: .hasSeenPushIntro)
        DIGraph.resolver.force(PrefsController.self).remove(forKey: .isAppSetupPending)
      }

      UIView.setAnimationsEnabled(false)
      UIApplication.shared
        .connectedScenes
        .filter { $0.activationState == .foregroundActive }
        .compactMap { $0 as? UIWindowScene }
        .first?
        .windows
        .first { $0.isKeyWindow }?.layer
        .speed = 100
    }
#endif
  }

  var body: some Scene {
    WindowGroup {
      ZStack {
        Rectangle()
          .fill(toolbarConfig.backgroundColor)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .edgesIgnoringSafeArea(.all)
          .animation(
            .easeIn(duration: UINavigationController.hideShowBarDuration),
            value: toolbarConfig.backgroundColor
          )

        routerHost.composeApplication()
          .ignoresSafeArea()
          .attachPartialSheetToRoot()

        if blurType != .none {
          BlurView(style: .regular)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .ignoresSafeArea(.all)
        }
        if let blockingScreen {
          renderBlockingView(for: blockingScreen)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.white)
        }
        if appErrorPopupViewModel.isVisible {
          ConfirmationPopupView(viewModel: appErrorPopupViewModel)
        }
      }
      .preferredColorScheme(.light)
      .onOpenURL { url in
          if let deepLink = deepLinkController.hasDeepLink(url: url) {
            Task {
              deepLinkController.handleDeepLinkAction(
                routerHost: routerHost,
                deepLinkExecutable: deepLink,
                remoteSessionCoordinator: deepLink.requiresCoordinator
                ? await walletKitController.startSameDevicePresentation(deepLink: deepLink.link)
                : nil
              )
            }
          }
      }
      .task {
        await startAppBlockingStateChecks()
      }
      .onChange(of: scenePhase) { phase in
        switch phase {
        case .background:
          self.blurType = .background
        case .inactive:
          self.blurType = .inactive
        case .active:
          Task {
            await evaluateBlockingStates()
            await triggerRevocationRecheckIfNeeded()
            refreshFeatureFlagsInBackground()
          }
        default: break
        }
      }
      .onReceive(NotificationCenter.default.publisher(for: .shouldChangeBackgroundColor), perform: { _ in
        self.toolbarConfig = routerHost.getToolbarConfig()
      })
      .onReceive(NotificationCenter.default.publisher(for: .showAppSecurityError), perform: { _ in
        appErrorPopupViewModel.configureDefaultError { }
      })
      .onReceive(NotificationCenter.default.publisher(for: .walletRevocationConfirmed), perform: { _ in
        Task {
          await evaluateBlockingStates(for: [.walletRevoked])
        }
      })
      .onReceive(AppState.shared.$deviceBlockedError.compactMap { $0 }, perform: { _ in
        Task {
          await evaluateBlockingStates(for: [.deviceBlocked])
        }
      })
      .onReceive(AppState.shared.$updateRequiredError.compactMap { $0 }, perform: { _ in
        Task {
          await evaluateBlockingStates(for: [.updateRequired])
        }
      })
    }
  }
 
  private func deleteAllData() async {
    await walletKitController.clearAllDocuments()
    keyChainController.clear()
    keyChainController.clearKeyChainBiometry()
    keyChainController.clearAllKeychainItems()
    await deepLinkController.clearFirstRunFlag()
    prefsController.remove(forKey: .walletRevocationRecheckPending)
    debugConfigController.clearAll()
  }

  @MainActor
  private func startAppBlockingStateChecks() async {
    await evaluateBlockingStates(for: [.walletRevoked, .walletRevocationRecheck, .minimumAppVersion])
    await triggerRevocationRecheckIfNeeded()
    refreshFeatureFlagsInBackground()
  }

  /// Flags are only fetched when the cached payload is stale, so this is a "no-op" on most launches and resumes, but can help if a user doesn't kill the app every day
  private func refreshFeatureFlagsInBackground() {
    Task {
      await appBlockingController.refreshFeatureFlagsIfNeeded()
      await evaluateBlockingStates(for: [.minimumAppVersion])
    }
  }

  @MainActor
  private func evaluateBlockingStates(
    for checkedRules: Set<AppBlockingRule> = [
      .deviceBlocked,
      .walletRevoked,
      .platformAuthentication,
      .updateRequired,
      .minimumAppVersion,
      .walletRevocationRecheck
    ]
  ) async {
    let previousBlockingScreen = blockingScreen
    // Important: non-fixable device block is terminal for this app session, no later evaluation may replace or clear it
    if case .deviceBlocked = previousBlockingScreen {
      return
    }
    let blockingState = await appBlockingController.blockingState(for: checkedRules)
    // check for reentrancy
    if case .deviceBlocked = blockingScreen { return }
    guard let blockingState else {
      handleNoBlockingState(previousBlockingScreen: previousBlockingScreen, checkedRules: checkedRules)
      return
    }

    switch blockingState {
    case .deviceBlocked:
      showDeviceBlockedScreen(blockingState)
    case .walletRevoked:
      showWalletRevokedBlockingScreen(
        shouldDeleteData: previousBlockingScreen != .walletRevoked
      )
    case .walletRevocationRecheck:
      showWalletRevocationRecheckBlockingScreen()
    case .platformAuthentication:
      showPlatformAuthenticationBlockingScreen(
        shouldDeleteData: previousBlockingScreen != .platformAuthentication
      )
    case .updateRequired, .minimumAppVersion:
      showUpdateBlockingScreen(blockingState, previousBlockingScreen: previousBlockingScreen)
    }
  }

  private func showDeviceBlockedScreen(_ state: AppBlockingState) {
    blurType = .background
    blockingScreen = state
    // The block is not persisted: wipe the wallet and route to the start screen behind the blocking screen,
    // so a relaunch begins a clean onboarding instead of a half-deleted wallet
    Task {
      await deleteAllData()
      await deepLinkController.setDeeplinkFlowFlag(false)
      await MainActor.run {
        routerHost.resetNavigation(to: .featureStartupModule(.startup))
      }
    }
  }

  private func showWalletRevokedBlockingScreen(shouldDeleteData: Bool) {
    blurType = .background
    blockingScreen = .walletRevoked
    if shouldDeleteData {
      Task {
        await deleteAllData()
      }
    }
  }

  /// The recheck block deletes no data: it only gates the app until the MDVM gives a conclusive answer.
  private func showWalletRevocationRecheckBlockingScreen() {
    blurType = .background
    blockingScreen = .walletRevocationRecheck
  }

  @MainActor
  private func triggerRevocationRecheckIfNeeded() async {
    /// Only recheck once every earlier start-up check passed: behind another block the renewal cannot conclude.
    let isBehindAnotherBlock = blockingScreen != nil && blockingScreen != .walletRevocationRecheck
    guard
      !walletRevocationInteractor.isWalletRevoked,
      walletRevocationInteractor.isRevocationRecheckPending,
      !isBehindAnotherBlock,
      !isRunningRevocationRecheck
    else {
      return
    }
    isRunningRevocationRecheck = true
    await walletRevocationInteractor.runPendingRecheck()
    isRunningRevocationRecheck = false
    await evaluateBlockingStates()
  }

  private func showPlatformAuthenticationBlockingScreen(shouldDeleteData: Bool) {
    blurType = .background
    blockingScreen = .platformAuthentication
    if shouldDeleteData {
      Task {
        await deleteAllData()
      }
    }
  }

  private func showUpdateBlockingScreen(_ state: AppBlockingState, previousBlockingScreen: AppBlockingState?) {
    if previousBlockingScreen == .platformAuthentication {
      restoreAppFlowAfterPlatformAuthenticationBlockingScreen()
    }
    blurType = .background
    blockingScreen = state
  }

  private func acknowledgeRevocationAndResetWallet() {
    Task {
      await deleteAllData()
      walletRevocationInteractor.resetAfterRevocation()
      await deepLinkController.setDeeplinkFlowFlag(false)
      await MainActor.run {
        clearBlockingScreen()
        routerHost.resetNavigation(to: .featureStartupModule(.startup))
      }
    }
  }

  private func restoreAppFlowAfterPlatformAuthenticationBlockingScreen() {
    Task {
      await deleteAllData()
      await deepLinkController.setDeeplinkFlowFlag(false)
      await MainActor.run {
        routerHost.resetNavigation(to: .featureStartupModule(.startup))
      }
    }
  }

  private func handleNoBlockingState(previousBlockingScreen: AppBlockingState?, checkedRules: Set<AppBlockingRule>) {
    if previousBlockingScreen == .walletRevoked {
      if checkedRules.contains(.walletRevoked) {
        clearBlockingScreen()
      }
      return
    }
    if previousBlockingScreen == .walletRevocationRecheck && checkedRules.contains(.walletRevocationRecheck) {
      clearBlockingScreen()
      return
    }
    if previousBlockingScreen == .platformAuthentication && checkedRules.contains(.platformAuthentication) {
      restoreAppFlowAfterPlatformAuthenticationBlockingScreen()
      clearBlockingScreen()
      return
    }

    if previousBlockingScreen == .minimumAppVersion && checkedRules.contains(.minimumAppVersion) {
      clearBlockingScreen()
      return
    }

    if checkedRules.contains(.platformAuthentication) {
      clearBlockingScreen()
    }
  }

  private func clearBlockingScreen() {
    blurType = .none
    blockingScreen = nil
  }

  @ViewBuilder
  private func renderBlockingView(for blockingScreen: AppBlockingState) -> some View {
    switch blockingScreen {
    case .deviceBlocked(let reason, let error):
      deviceBlockedView(for: reason, error: error)
    case .walletRevoked:
      AppBlockingView(
        title: LocalizableStringKey.appOnboardingAccountRevokedTitle.toString,
        description: LocalizableStringKey.appOnboardingWalletRevokedParagraph.toString,
        buttonTitle: LocalizableStringKey.appOnboardingWalletRevokedPrimButton.toString,
        accessibilityIdPrefix: "walletRevokedError",
        action: acknowledgeRevocationAndResetWallet
      )
    case .walletRevocationRecheck:
      RevocationRecheckBlockingView(
        title: LocalizableStringKey.appOnboardingRevocationCheckTitle.toString,
        description: LocalizableStringKey.appOnboardingRevocationCheckParagraph.toString,
        buttonTitle: LocalizableStringKey.appOnboardingRevocationCheckPrimButton.toString,
        isLoading: isRunningRevocationRecheck,
        action: { Task { await triggerRevocationRecheckIfNeeded() } }
      )
    case .platformAuthentication:
      PlatformAuthenticationBlockingView(action: openSettings)
    case .updateRequired(let reason, let error):
      updateRequiredView(for: reason, error: error)
    case .minimumAppVersion:
      AppBlockingView(
        title: LocalizableStringKey.appOnboardingOutdatedAppVersionTitle.toString,
        description: LocalizableStringKey.appOnboardingOutdatedAppVersionParagraph.toString,
        buttonTitle: LocalizableStringKey.appOnboardingOutdatedAppVersionPrimButton.toString,
        buttonTrailingIcon: Theme.shared.image.externalLink,
        illustration: Theme.shared.image.outdatedAppVersionInfo,
        accessibilityIdPrefix: "appUpdateRequired",
        action: openAppUpdate
      )
    }
  }

  private func updateRequiredView(for reason: MDVMError.UpdateRequiredReason, error: MDVMError) -> some View {
    let content = updateRequiredContent(for: reason)
    let isAppUpdate = reason == .outdatedAppVersion
    return AppBlockingView(
      title: content.title.toString,
      description: content.paragraph.toString,
      buttonTitle: content.button.toString,
      buttonTrailingIcon: Theme.shared.image.externalLink,
      illustration: isAppUpdate
        ? Theme.shared.image.outdatedAppVersionInfo
        : Theme.shared.image.deviceVulnerableFixableInfo,
      errorCode: error.errorCode,
      traceId: error.traceId,
      accessibilityIdPrefix: isAppUpdate ? "appUpdateRequired" : "osUpdateRequired",
      action: isAppUpdate ? openAppUpdate : openSettings
    )
  }

  private func updateRequiredContent(for reason: MDVMError.UpdateRequiredReason) -> UpdateRequiredContent {
    switch reason {
    case .outdatedAppVersion:
      return .init(
        title: .appOnboardingOutdatedAppVersionTitle,
        paragraph: .appOnboardingOutdatedAppVersionParagraph,
        button: .appOnboardingOutdatedAppVersionPrimButton
      )
    case .outdatedOSVersion:
      return .init(
        title: .appOnboardingOutdatedOsVersionTitle,
        paragraph: .appOnboardingOutdatedOsVersionParagraph,
        button: .appOnboardingOutdatedOsVersionPrimButton
      )
    case .outdatedPatchLevel:
      return .init(
        title: .appOnboardingOutdatedPatchLevelTitle,
        paragraph: .appOnboardingOutdatedPatchLevelParagraph,
        button: .appOnboardingOutdatedPatchLevelPrimButton
      )
    case .deviceVulnerableFixable:
      return .init(
        title: .appOnboardingDeviceVulnerableFixableTitle,
        paragraph: .appOnboardingDeviceVulnerableFixableParagraph,
        button: .appOnboardingDeviceVulnerableFixablePrimButton
      )
    }
  }

  private func deviceBlockedView(for reason: MDVMError.DeviceBlockedReason, error: MDVMError) -> some View {
    let content = deviceBlockedContent(for: reason)
    return AppBlockingView(
      title: content.title.toString,
      description: content.paragraph.toString,
      buttonTitle: LocalizableStringKey.globalInfoButton.toString,
      buttonTrailingIcon: Theme.shared.image.externalLink,
      actionStyle: .secondary,
      errorCode: error.errorCode,
      traceId: error.traceId,
      accessibilityIdPrefix: "deviceBlocked",
      action: openDeviceBlockedInfo
    )
  }

  private func deviceBlockedContent(for reason: MDVMError.DeviceBlockedReason) -> DeviceBlockedContent {
    switch reason {
    case .deviceVulnerableUnfixable:
      return .init(
        title: .appOnboardingDeviceVulnerableUnfixableTitle,
        paragraph: .appOnboardingDeviceVulnerableUnfixableParagraph
      )
    case .invalidBootloaderState:
      return .init(
        title: .appOnboardingInvalidBootloaderStateTitle,
        paragraph: .appOnboardingInvalidBootloaderStateParagraph
      )
    case .securityViolation:
      return .init(
        title: .appOnboardingSecurityViolationTitle,
        paragraph: .appOnboardingSecurityViolationParagraph
      )
    }
  }

  private func openDeviceBlockedInfo() {
    guard let url = AppEnvironment.faqTroubleshootingLink else {
      return
    }
    UIApplication.shared.open(url)
  }

  private func openAppUpdate() {
    guard let url = appBlockingController.appUpdateURL else {
      return
    }
    UIApplication.shared.open(url)
  }

  /// Opens the Settings app root (non-public `App-Prefs:` scheme); falls back to the app's own settings page.
  private func openSettings() {
    guard let settingsURL = URL(string: Constants.appPreferences) else {
      return UIApplication.shared.openAppSettings()
    }
    UIApplication.shared.open(settingsURL, options: [:]) {
      if !$0 {
        UIApplication.shared.openAppSettings()
      }
    }
  }
}

extension Application {
  enum BlurType {
    case inactive
    case background
    case none
  }
}

extension Notification.Name {
  static let showAppSecurityError = Notification.Name("showAppSecurityError")
}

private struct UpdateRequiredContent {
  let title: LocalizableStringKey
  let paragraph: LocalizableStringKey
  let button: LocalizableStringKey
}

private struct DeviceBlockedContent {
  let title: LocalizableStringKey
  let paragraph: LocalizableStringKey
}
