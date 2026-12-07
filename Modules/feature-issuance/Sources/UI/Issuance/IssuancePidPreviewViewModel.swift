//
//  IssuancePidPreviewViewModel.swift
//  feature-issuance
//

import Foundation
import logic_ui
import logic_core
import feature_common
import logic_resources

@Copyable
public struct IssuancePidPreviewViewState: ViewState {
  let config: UIConfig.IssuancePidPreviewViewConfig
  let issuerName: String?
}

public extension UIConfig {
  struct IssuancePidPreviewViewConfig: UIConfigType {

    let primaryRoute: AppRoute

    public var log: String {
      return "IssuancePidPreviewViewConfig"
    }

    public init(primaryRoute: AppRoute) {
      self.primaryRoute = primaryRoute
    }
  }
}

final class IssuancePidPreviewViewModel<Router: RouterHost>: ViewModel<Router, IssuancePidPreviewViewState> {
  @Published var isRejectDialogOpen = false

  private let issuanceCancellationInteractor: IssuanceCancellationInteractor
  private let pidIssuerRegistrationInteractor: PidIssuerRegistrationInteractor

  init(
    router: Router,
    config: any UIConfigType,
    issuanceCancellationInteractor: IssuanceCancellationInteractor,
    pidIssuerRegistrationInteractor: PidIssuerRegistrationInteractor
  ) {
    guard let config = config as? UIConfig.IssuancePidPreviewViewConfig else {
      fatalError("Config error :: config must be of type UIConfig.IssuancePidPreviewViewConfig")
    }
    self.issuanceCancellationInteractor = issuanceCancellationInteractor
    self.pidIssuerRegistrationInteractor = pidIssuerRegistrationInteractor
    super.init(
      router: router,
      initialState: .init(config: config, issuerName: nil)
    )
  }

  func loadIssuerName() async {
    guard let tradeName = await pidIssuerRegistrationInteractor.pidIssuerRegistration()?.name,
          !tradeName.isEmpty else { return }
    setState { $0.copy(issuerName: tradeName) }
  }

  func continueTapped() {
    router.push(with: viewState.config.primaryRoute)
  }

  func rejectButtonTapped() {
    isRejectDialogOpen = true
  }

  func rejectConfirmed() {
    isRejectDialogOpen = false
    Task { [issuanceCancellationInteractor] in
      await issuanceCancellationInteractor.cancelIssuance(verificationInteractor: nil)
    }
    cancelToDashboard()
  }

  func reportProblem() {
    // TODO: - Provide action here
  }

  func showIssuerDetails() {
    router.push(with: .featureIssuanceModule(.pidIssuerDetailsView))
  }
}
