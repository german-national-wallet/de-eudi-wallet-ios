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
import logic_ui
import logic_business
import logic_core
import logic_api
import logic_analytics
import feature_issuance
import feature_common
import logic_authentication

@MainActor
public final class DashboardRouter {

  public static func resolve(module: FeatureDashboardRouteModule, host: some RouterHost) -> AnyView {
    switch module {
    case .dashboard:
      DashboardView(
        with: .init(
          router: host,
          dashboardInteractor: DIGraph.resolver.force(DashboardInteractor.self),
          settingsTabInteractor: DIGraph.resolver.force(SettingsTabInteractor.self),
          secureEnclaveController: DIGraph.resolver.force(SecureEnclaveController.self),
          configLogic: DIGraph.resolver.force(ConfigLogic.self),
          deepLinkController: DIGraph.resolver.force(DeepLinkController.self),
          deviceOwnerAuthenticationController: DIGraph.resolver.force(DeviceOwnerAuthenticationController.self)
        )
      ).eraseToAnyView()
    case .debugConfig:
      DebugConfigView(
        with: .init(
          router: host,
          interactor: DIGraph.resolver.force(
            DebugConfigInteractor.self
          )
        )
      ).eraseToAnyView()
    case .walletLossProtection:
      WalletLossProtectionView(
        with: .init(
          router: host,
          interactor: DIGraph.resolver.force(
            SettingsTabInteractor.self
          )
        )
      ).eraseToAnyView()
    case .credentialDetail(let detail):
      CredentialDetailView(
        with: .init(
          router: host,
          interactor: DIGraph.resolver.force(
            DashboardInteractor.self
          ),
          document: detail,
          deepLinkController: DIGraph.resolver.force(
            DeepLinkController.self
          ),
          pidRevokeInteractor: DIGraph.resolver.force(
            PIDRevokeInteractor.self
          ),
          connectivityMonitor: DIGraph.resolver.force(
            NetworkConnectivityMonitor.self
          ),
          analyticsController: DIGraph.resolver.force(
            AnalyticsController.self
          )
        )
      ).eraseToAnyView()
    case .personalDetail(let detail):
      PersonalDetailView(
        with: .init(
          router: host,
          interactor: DIGraph.resolver.force(
            DashboardInteractor.self
          ),
          document: detail
        )
      ).eraseToAnyView()
    case .activityDetail(let id):
      ActivityDetailView(
        with: .init(
          router: host,
          interactor: DIGraph.resolver.force(ActivitiesInteractor.self),
          activityId: id,
          logger: DIGraph.resolver.force(Logging.self)
        )
      ).eraseToAnyView()
    }
  }
}
