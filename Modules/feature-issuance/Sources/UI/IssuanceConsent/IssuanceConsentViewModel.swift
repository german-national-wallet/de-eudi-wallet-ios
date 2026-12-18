//
//  IssuanceConsentViewModel.swift
//  feature-issuance
//

import Foundation
import logic_ui
import logic_core
import feature_common
import logic_resources
import logic_business
import logic_api
import logic_analytics

public struct ConsentItem: Equatable {
  let title: String
}

@Copyable
public struct IssuanceConsentViewState: ViewState {
  let config: UIConfig.IssuanceConsentViewConfig
  let isLoading: Bool
  let consentItems: [ConsentItem]
  let certificate: EIDCertificateInfo?
}

public extension UIConfig {
   struct IssuanceConsentViewConfig: UIConfigType {
    let issuanceInteractor: IssuanceVerificationInteractor?
    let primaryRoute: AppRoute
    
    public var log: String {
      return "IssuanceConsentViewConfig"
    }
    
    init (
      primaryRoute: AppRoute,
      issuanceInteractor: IssuanceVerificationInteractor?
    ) {
      self.primaryRoute = primaryRoute
      self.issuanceInteractor = issuanceInteractor
    }
  }
}

final class IssuanceConsentViewModel<Router: RouterHost>: ViewModel<Router, IssuanceConsentViewState> {
  @Published var isRejectSheetOpen = false
  @Published var noInternetDialog = NoInternetDialogState()
  @Published var isErrorPopupVisible = false
  let errorPopupViewModel = ConfirmationPopupViewModel()

  private let issuanceCancellationInteractor: IssuanceCancellationInteractor
  private let parInteractor: PARInteractor
  private let connectivityMonitor: NetworkConnectivityMonitor
  private let analyticsController: AnalyticsController
  private let logger: Logging?
  private var hasRequestedConsentData = false

  public init(
    router: Router,
    config: any UIConfigType,
    issuanceCancellationInteractor: IssuanceCancellationInteractor,
    parInteractor: PARInteractor,
    connectivityMonitor: NetworkConnectivityMonitor,
    analyticsController: AnalyticsController,
    logger: Logging?
  ) {
    guard let config = config as? UIConfig.IssuanceConsentViewConfig else {
      fatalError("Config error :: config must be of type UIConfig.IssuanceConsentViewConfig")
    }
    self.issuanceCancellationInteractor = issuanceCancellationInteractor
    self.parInteractor = parInteractor
    self.connectivityMonitor = connectivityMonitor
    self.analyticsController = analyticsController
    self.logger = logger
    super.init(
      router: router,
      initialState: .init(
        config: config,
        isLoading: true,
        consentItems: [],
        certificate: nil
      )
    )
  }

  func onViewAppeared() {
    guard !hasRequestedConsentData || isAuthenticationLost else {
      return
    }
    hasRequestedConsentData = true
    Task {
      await requestConsentData()
    }
  }

  private var isAuthenticationLost: Bool {
    !viewState.isLoading && viewState.config.issuanceInteractor?.authenticationTokenURL == nil
  }

  func requestConsentData() async {
    guard let issuanceInteractor = viewState.config.issuanceInteractor else {
      logger?.e("IssuanceConsentViewModel:: missing issuance interactor")
      showGenericError()
      return
    }
    setState { $0.copy(isLoading: true) }
    do {
      let pendingDoc = try await parInteractor.fetchPushAuthorisationRequest()
      guard let parURI = pendingDoc?.authorizePresentationUrl,
            let tokenURL = URL(string: parURI) else {
        throw PARGenerationError.wiaParCreationFailed
      }
      issuanceInteractor.setDelegate(self)
      issuanceInteractor.prepareAuthentication(tokenURL: tokenURL)
    } catch where connectivityMonitor.isNoInternet(error) {
      noInternetDialog.present(
        retry: { [weak self] in
          Task { await self?.requestConsentData() }
        },
        cancel: { [weak self] in self?.backTapped() }
      )
    } catch let error where TransportFailure.find(in: error) != nil {
      showTransportFailure(for: error)
    } catch let error where MDVMError.find(in: error) != nil {
      guard let mdvmError = MDVMError.find(in: error) else { return }
      logger?.e(
        "IssuanceConsentViewModel:: PAR failed, MDVM error code=\(mdvmError.errorCode) traceID=\(mdvmError.traceId)"
      )
      showMDVMError(mdvmError)
    } catch {
      logger?.e("IssuanceConsentViewModel:: PAR failed \(error.logDescriptor)")
      showGenericError()
    }
  }

  func doWork() {
    guard !viewState.isLoading else {
      return
    }
    router.push(with: viewState.config.primaryRoute)
  }
  
  func goToPidIssuer() {
    guard let certificate = viewState.certificate else {
      return
    }
    router.push(
      with: .featureIssuanceModule(
        .issuerDetailsView(config: UIConfig.IssuerDetailsViewConfig(certificate: certificate))
      )
    )
  }
  
  func openBurgeramtWebpage() {
    if let url = AppEnvironment.burgeramtServiceLink {
      UIApplication.shared.open(url)
    }
  }

  func backTapped() {
    abandonIssuance()
    router.pop()
  }

  func rejectButtonTapped() {
    isRejectSheetOpen = true
  }

  func reportProblem() {
    // TODO: - Provide action here
  }

  func rejectConfirmed() {
    isRejectSheetOpen = false
    abandonIssuance()
    cancelToDashboard()
  }

  func showConsentData(_ consentData: EIDConsentData) {
    setState {
      $0.copy(
        isLoading: false,
        consentItems: consentData.attributes.map { ConsentItem(title: $0.toString) },
        certificate: consentData.certificate
      )
    }
  }

  private func abandonIssuance() {
    Task { [issuanceCancellationInteractor, interactor = viewState.config.issuanceInteractor] in
      await issuanceCancellationInteractor.cancelIssuance(verificationInteractor: interactor)
    }
  }

  private func showTransportFailure(for error: Error) {
    guard let failure = TransportFailure.find(in: error) else {
      return
    }
    isErrorPopupVisible = true
    errorPopupViewModel.configure(
      transportFailure: failure,
      retry: { [weak self] in
        self?.isErrorPopupVisible = false
        Task { await self?.requestConsentData() }
      },
      dismiss: { [weak self] in
        self?.isErrorPopupVisible = false
        self?.backTapped()
      },
      retryAfterCountdown: true
    )
  }

  private func showMDVMError(_ error: MDVMError) {
    // The update required blocking screen is raised by MDVMInteractor, the consent screen shows nothing
    guard case .server = error.kind else {
      return
    }
    isErrorPopupVisible = true
    errorPopupViewModel.configure(
      mdvmError: error,
      onLogConsent: analyticsController.sendRecentLogs(traceID:)
    ) { [weak self] in
      self?.isErrorPopupVisible = false
      self?.backTapped()
    }
  }

  private func showGenericError() {
    isErrorPopupVisible = true
    errorPopupViewModel.configureDefaultError { [weak self] in
      self?.isErrorPopupVisible = false
      self?.backTapped()
    }
  }
}

extension IssuanceConsentViewModel: IssuanceVerificationInteractorDelegate {
  func didReceiveConsentData(_ consentData: EIDConsentData) {
    Task { @MainActor [weak self] in
      self?.showConsentData(consentData)
    }
  }

  func stopIssuanceFlow(with error: Error?) {
    Task { @MainActor [weak self] in
      guard let self, self.viewState.isLoading else { return }
      self.logger?.e("IssuanceConsentViewModel:: eID start failed \(String(describing: error))")
      self.showGenericError()
    }
  }

  func onBadState(error: String) {
    Task { @MainActor [weak self] in
      guard let self, self.viewState.isLoading else { return }
      self.logger?.e("IssuanceConsentViewModel:: eID bad state")
      self.showGenericError()
    }
  }

  func didRecognizeCard() {}
  func didNotRecognizeCard() {}
  func requestPin() {}
  func didSuccess(result: String) {}
  func didRequestCAN() {}
  func invalidCANEntered(error: Error?, cardStatusInfo: CardStatusInfo?) {}
  func invalidPinErrorReceived(error: Error?, cardStatusInfo: CardStatusInfo?) {}
  func setNewPin() {}
  func onChangePinCompleted(success: Bool) {}
  func canEnteredCorrectly() {}
  func tcTokenExpired() {}
}
