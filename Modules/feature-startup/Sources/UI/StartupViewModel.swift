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
import Foundation
import logic_ui
import feature_common
import logic_business
import logic_api
import logic_core
import logic_resources
import feature_issuance
import wallet_backend
import push_notification_service
import logic_analytics

@Copyable
struct StartupState: ViewState {
  let splashDuration: TimeInterval
  let isAnimating: Bool
  let setupError: Error?
}

final class StartupViewModel<Router: RouterHost>: ViewModel<Router, StartupState> {

  private let interactor: StartupInteractor
  private let walletRegistrationInteractor: WalletRegistrationInteractor
  private let pnsAccountInteractor: PNSAccountInteractor
  private let walletRevocationInteractor: WalletRevocationInteractor
  private let deepLinkController: DeepLinkController
  private let connectivityMonitor: NetworkConnectivityMonitor
  private let logger: Logging?
  private let analyticsController: AnalyticsController

  @Published var isErrorPopupVisible = false
  @Published var noInternetDialog = NoInternetDialogState()
  var errorPopupViewModel = ConfirmationPopupViewModel()

  init(
    router: Router,
    interactor: StartupInteractor,
    walletRegistrationInteractor: WalletRegistrationInteractor,
    pnsAccountInteractor: PNSAccountInteractor,
    walletRevocationInteractor: WalletRevocationInteractor,
    deepLinkController: DeepLinkController,
    connectivityMonitor: NetworkConnectivityMonitor,
    logger: Logging?,
    analyticsController: AnalyticsController,
    splashDuration: TimeInterval = 1.5
  ) {
    self.interactor = interactor
    self.walletRegistrationInteractor = walletRegistrationInteractor
    self.pnsAccountInteractor = pnsAccountInteractor
    self.walletRevocationInteractor = walletRevocationInteractor
    self.deepLinkController = deepLinkController
    self.connectivityMonitor = connectivityMonitor
    self.logger = logger
    self.analyticsController = analyticsController
    CustomFonts().loadFonts()

    super.init(
      router: router,
      initialState: .init(
        splashDuration: splashDuration,
        isAnimating: false,
        setupError: nil
      )
    )
  }

  func startAnimatingSplash() {
    setState { $0.copy(isAnimating: true) }
  }

  func initialize() async -> AppRoute {
    await interactor.initializeAppFlow(with: viewState.splashDuration)
  }

  func registerWallet() async {
    defer { setState { $0.copy(isAnimating: false) } }
    guard !walletRevocationInteractor.isWalletRevoked else {
      logger?.d("wallet is revoked, skipping registration")
      return
    }
    let route = await initialize()
    await registerWalletInstance(continueRoute: route)
  }

  private func registerWalletInstance(continueRoute route: AppRoute) async {
    defer { setState { $0.copy(isAnimating: false) } }
    do {
      _ = try await walletRegistrationInteractor.registerWalletInstance()

      /// Runs on both the wallet activation and every subsequent start-up, since this is the same
      /// code path. Detached and non-throwing on purpose: the PNS account is opt-in and
      /// best-effort, so it must never delay the start-up navigation or surface an error to the user.
      Task { [pnsAccountInteractor] in
        await pnsAccountInteractor.syncAccountIfNeeded()
      }

      let destination = onboardingDestination(continueRoute: route)

      if await !deepLinkController.isDeeplinkFlowActive() {
        router.push(with: destination)
      } else if router.isScreenForeground(with: .featureStartupModule(.startup)),
                deepLinkController.getPendingDeepLinkAction() == nil {
        await deepLinkController.setDeeplinkFlowFlag(false)
        router.push(with: destination)
      }

    } catch where connectivityMonitor.isNoInternet(error) && !walletRevocationInteractor.isWalletRevoked {
      logger?.e("wallet registration failed: no internet")
      noInternetDialog.present(
        retry: { [weak self] in
          Task { await self?.registerWalletInstance(continueRoute: route) }
        },
        cancel: { [weak self] in
          self?.isErrorPopupVisible = true
          self?.configureErrorPopupViewModel(error: .unknown)
        }
      )
    } catch let error where TransportFailure.find(in: error) != nil {
      guard let failure = TransportFailure.find(in: error) else { return }
      logger?.e("wallet registration failed: \(failure)")
      guard !walletRevocationInteractor.isWalletRevoked else {
        return
      }
      isErrorPopupVisible = true
      configureErrorPopupViewModel(transportFailure: failure, continueRoute: route)
    } catch let error as MDVMError {
      logger?.e("wallet registration failed (MDVM) code=\(error.errorCode) traceID=\(error.traceId)")
      guard !walletRevocationInteractor.isWalletRevoked, !error.isBlocking else {
        return
      }
      isErrorPopupVisible = true
      configureErrorPopupViewModel(mdvmError: error)
    } catch let error as BackendError {
      logger?.e("wallet registration failed: \(error) code=\(error.errorCode) traceId=\(error.traceId) detail=\(error.serverDescription)")
      guard !walletRevocationInteractor.isWalletRevoked else {
        return
      }
      isErrorPopupVisible = true
      configureErrorPopupViewModel(error: error)
    } catch {
      logger?.e("wallet registration failed: \(error.localizedDescription)")
      isErrorPopupVisible = true
      configureErrorPopupViewModel(error: .unknown)
    }
  }

  func onboardingDestination(continueRoute: AppRoute) -> AppRoute {
    let successRoute = successDestination(continueRoute: continueRoute)
    let revocationRoute = revocationDestination(continueRoute: successRoute)
    let pushRoute = pushDestination(continueRoute: revocationRoute)
    let policyRoute = policyDestination(continueRoute: pushRoute)
    let platformAuthRoute = platformAuthDestination(continueRoute: policyRoute)
    let destination = introDestination(continueRoute: platformAuthRoute)
    guard destination.info.key != successRoute.info.key else {
      return continueRoute
    }
    return destination
  }

  private var isAppSetupInProgress: Bool {
    !interactor.hasSeenAppIntro() || interactor.isAppSetupPending()
  }

  private func introDestination(continueRoute: AppRoute) -> AppRoute {
    guard !interactor.hasSeenAppIntro() else {
      return continueRoute
    }
    return .featureStartupModule(
      .appIntro(config: AppIntroUiConfig(continueRoute: continueRoute))
    )
  }

  private func platformAuthDestination(continueRoute: AppRoute) -> AppRoute {
    guard isAppSetupInProgress, !interactor.hasSeenPlatformAuthIntro() else {
      return continueRoute
    }
    return .featureStartupModule(
      .platformAuthenticationOnboarding(
        config: PlatformAuthOnboardingUiConfig(continueRoute: continueRoute)
      )
    )
  }

  private func policyDestination(continueRoute: AppRoute) -> AppRoute {
    guard isAppSetupInProgress, !interactor.hasAcceptedPrivacyPolicy() else {
      return continueRoute
    }
    return .featureStartupModule(
      .privacyPolicyOnboarding(
        config: PrivacyPolicyOnboardingUiConfig(continueRoute: continueRoute)
      )
    )
  }

  private func pushDestination(continueRoute: AppRoute) -> AppRoute {
    guard isAppSetupInProgress, !interactor.hasSeenPushIntro() else {
      return continueRoute
    }
    return .featureStartupModule(
      .pushNotificationOnboarding(
        config: PushNotificationOnboardingUiConfig(continueRoute: continueRoute)
      )
    )
  }

  private func successDestination(continueRoute: AppRoute) -> AppRoute {
    .featureStartupModule(
      .setupSuccess(config: SetupSuccessUiConfig(continueRoute: continueRoute))
    )
  }

  private func revocationDestination(continueRoute: AppRoute) -> AppRoute {
    guard !interactor.hasSeenRevocationCode(),
          let revocationCode = try? interactor.storedRevocationCode() else {
      return continueRoute
    }

    let saveKeyRoute: AppRoute = .featureStartupModule(
      .revocationSaveKey(
        config: WalletRevocationSaveKeyUiConfig(
          revocationCode: revocationCode,
          continueRoute: continueRoute
        )
      )
    )

    return .featureStartupModule(
      .revocationOnboarding(config: WalletRevocationUiConfig(continueRoute: saveKeyRoute))
    )
  }

  func configureErrorPopupViewModel(error: BackendError) {
    errorPopupViewModel.configure(
      backendError: error,
      onLogConsent: analyticsController.sendRecentLogs(traceID:)
    ) {
      self.isErrorPopupVisible = false
      self.closeButtonTapped()
    }
  }

  func configureErrorPopupViewModel(mdvmError: MDVMError) {
    errorPopupViewModel.configure(
      mdvmError: mdvmError,
      onLogConsent: analyticsController.sendRecentLogs(traceID:)
    ) { [weak self] in
      self?.isErrorPopupVisible = false
      self?.closeButtonTapped()
    }
  }

  func configureErrorPopupViewModel(transportFailure: TransportFailure, continueRoute route: AppRoute) {
    errorPopupViewModel.configure(
      transportFailure: transportFailure,
      retry: { [weak self] in
        self?.isErrorPopupVisible = false
        Task { await self?.registerWalletInstance(continueRoute: route) }
      },
      dismiss: { [weak self] in
        self?.isErrorPopupVisible = false
        self?.closeButtonTapped()
      },
      retryAfterCountdown: true
    )
  }
}
