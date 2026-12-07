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
import Combine
import UIKit
import logic_ui
import logic_business
import logic_core
import logic_api
import logic_analytics
import logic_authentication
import feature_common
import feature_issuance

@Copyable
struct DashboardState<Router: RouterHost>: ViewState {
  let credentialsTab: DashboardCredentialView<Router>?
  let addDocumentTab: AddDocumentView<Router>?
  let activitiesTab: ActivitiesTabView<Router>?
  let settingsTab: SettingsTabView<Router>?
  
  let hasIssuedDocuments: Bool
  let toolBarContent: ToolBarContent
  let navigationTitle: LocalizableStringKey
}

enum DashboardTab: String {
  case overview
  case activity
  case settings
  case qrReader
  
  var tabTitle: String {
    return switch self {
    case .overview: LocalizableStringKey.dashboardTabBarTitleLabelOverview.toString
    case .activity: LocalizableStringKey.dashboardTabBarTitleLabelActivity.toString
    case .settings: LocalizableStringKey.dashboardTabBarTitleLabelSettings.toString
    case .qrReader: ""
    }
  }
  
  var tabIcon: Image {
    return switch self {
    case .overview: Theme.shared.image.tabbarOverview
    case .activity: Theme.shared.image.tabbarActivity
    case .settings: Theme.shared.image.tabbarSettings
    case .qrReader: Theme.shared.image.tabbarQRReader
    }
  }
  
  var a11Text: String {
    return switch self {
    case .overview: LocalizableStringKey.dashboardTabBarTitleLabelOverview.toString
    case .activity: LocalizableStringKey.dashboardTabBarTitleLabelActivity.toString
    case .settings: LocalizableStringKey.dashboardTabBarTitleLabelSettings.toString
    case .qrReader: LocalizableStringKey.scanQrCode.toString
    }
  }
}

final class DashboardViewModel<Router: RouterHost>: ViewModel<Router, DashboardState<Router>> {

  private let dashboardInteractor: DashboardInteractor
  private let deepLinkController: DeepLinkController
  private let secureEnclaveController: SecureEnclaveController
  private let configLogic: ConfigLogic
  private let deviceOwnerAuthenticationController: DeviceOwnerAuthenticationController

  @Published var selectedTab: DashboardTab = .overview
  @Published private(set) var isActivityUnlocked: Bool = false

  private var tabBeforeActivity: DashboardTab = .overview
  private var isAuthenticating: Bool = false

  init(
    router: Router,
    dashboardInteractor: DashboardInteractor,
    settingsTabInteractor: SettingsTabInteractor,
    secureEnclaveController: SecureEnclaveController,
    configLogic: ConfigLogic,
    deepLinkController: DeepLinkController,
    deviceOwnerAuthenticationController: DeviceOwnerAuthenticationController,
    notificationCenter: NotificationCenter = .default
  ) {
    self.dashboardInteractor = dashboardInteractor
    self.deepLinkController = deepLinkController
    self.secureEnclaveController = secureEnclaveController
    self.configLogic = configLogic
    self.deviceOwnerAuthenticationController = deviceOwnerAuthenticationController
    
      super.init(
        router: router,
        initialState: .init(
          credentialsTab: nil,
          addDocumentTab: nil,
          activitiesTab: nil,
          settingsTab: nil,
          hasIssuedDocuments: dashboardInteractor.hasDocuments,
          toolBarContent: .init(
            trailingActions: nil,
            leadingActions: nil
          ),
          navigationTitle: .custom("")
        )
      )
      createTabs(
        settingsTabInteractor: settingsTabInteractor,
        secureEnclaveController: secureEnclaveController,
        configLogic: configLogic
      )
      observeAppLifecycle(notificationCenter: notificationCenter)
  }

    private func createTabs(
      settingsTabInteractor: SettingsTabInteractor,
      secureEnclaveController: SecureEnclaveController,
      configLogic: ConfigLogic
    ) {

      func updateState(toolbar: ToolBarContent, title: LocalizableStringKey) {
        self.setState {
          $0.copy(
            hasIssuedDocuments: dashboardInteractor.hasDocuments,
            toolBarContent: toolbar,
            navigationTitle: title
          )
        }
      }

      setState {
        $0.copy(
          credentialsTab: DashboardCredentialView(
            with: .init(
              router: router,
              interactor: dashboardInteractor,
              logger: DIGraph.resolver.force(Logging.self),
              analyticsController: DIGraph.resolver.force(AnalyticsController.self)
            )
          ),
          addDocumentTab: AddDocumentView(
            with: .init(
              router: router,
              interactor: DIGraph.resolver.force(AddDocumentInteractor.self),
              deepLinkController: deepLinkController,
              secureEnclaveController: secureEnclaveController,
              analyticsController: DIGraph.resolver.force(AnalyticsController.self),
              connectivityMonitor: DIGraph.resolver.force(NetworkConnectivityMonitor.self),
              config: IssuanceFlowUiConfig(flow: .noDocument)
            )
          ),
          activitiesTab: ActivitiesTabView(
            with: .init(
              router: router,
              interactor: DIGraph.resolver.force(ActivitiesInteractor.self),
              logger: DIGraph.resolver.force(Logging.self)
            )
          ),
          settingsTab: SettingsTabView(
            with: .init(
              router: router,
              interactor: settingsTabInteractor,
              configLogic: configLogic
            )
          )
        )
      }
    }
    
    func handleDeepLink() async {
      guard let deepLink = deepLinkController.getPendingDeepLinkAction(),
            deepLink.requiresCoordinator else {
        return
      }
      deepLinkController.handleDeepLinkAction(
        routerHost: router,
        deepLinkExecutable: deepLink,
        remoteSessionCoordinator: await dashboardInteractor.getWalletKitController().startSameDevicePresentation(deepLink: deepLink.link)
      )
    }

    func onTabRequested(_ tab: DashboardTab) async {
      guard tab != selectedTab else { return }
      guard tab != .qrReader else {
        router.push(with: .featureCommonModule(.qrScanner(config: ScannerUiConfig(flow: .presentation))))
        return
      }
      guard tab == .activity else {
        isActivityUnlocked = false
        selectedTab = tab
        return
      }
      guard await unlockActivity() == .authenticated else { return }
      tabBeforeActivity = selectedTab
      selectedTab = .activity
    }

    func onAppDidEnterBackground() {
      isActivityUnlocked = false
    }

    func onAppDidBecomeActive() async {
      guard selectedTab == .activity, !isActivityUnlocked, !isAuthenticating else { return }
      // An interrupted prompt keeps the tab locked and is shown again on the next activation
      guard await unlockActivity() == .denied else { return }
      let dashboard: AppRoute = .featureDashboardModule(.dashboard)
      if !router.isScreenForeground(with: dashboard) {
        router.popTo(with: dashboard)
      }
      selectedTab = tabBeforeActivity
    }

    private func unlockActivity() async -> DeviceOwnerAuthenticationResult? {
      guard !isAuthenticating else { return nil }
      isAuthenticating = true
      defer { isAuthenticating = false }
      let result = await deviceOwnerAuthenticationController.authenticate(
        localizedReason: LocalizableStringKey.globalNativeBioConsentParagraphIos.toString
      )
      isActivityUnlocked = result == .authenticated
      return result
    }

    // Background, not resign-active: the authentication prompt itself makes the app inactive,
    // so locking on resign-active would prompt again as soon as the prompt closes
    private func observeAppLifecycle(notificationCenter: NotificationCenter) {
      notificationCenter.publisher(for: UIApplication.didEnterBackgroundNotification)
        .sink { [weak self] _ in self?.onAppDidEnterBackground() }
        .store(in: &cancellables)
      notificationCenter.publisher(for: UIApplication.didBecomeActiveNotification)
        .sink { [weak self] _ in
          Task { await self?.onAppDidBecomeActive() }
        }
        .store(in: &cancellables)
    }

    func onAppear() {
        self.setState {
          $0.copy(
            hasIssuedDocuments: dashboardInteractor.hasDocuments
          )
        }
    }
}
