//
//  IssuanceCardViewModel.swift
//  feature-issuance
//

import logic_ui
import logic_resources
import feature_common
import logic_business
import JOSESwift
import MdocDataModel18013
import logic_api
import logic_analytics

@Copyable
struct IssuanceCardViewState: ViewState {
  let error: ContentErrorView.Config?
  let config: IssuanceFlowUiConfig
  var isLoading: Bool
  let eidPin: String
  let navigationTitle: LocalizableStringKey
  let eidFlow: EidFlowType
  let requestURI: String
  
  var isFlowCancellable: Bool {
    return config.isExtraDocumentFlow
  }
}

enum PendingCardCode {
  case can
  case transportPin
}

enum MissingCardCode {
  case can
  case pinAfterCan
}

final class IssuanceCardViewModel<Router: RouterHost>: ViewModel<Router, IssuanceCardViewState> {
  private let secureEnclaveController: SecureEnclaveController
  private let quickPinInteractor: QuickPinInteractor
  let delegate: IssuanceVerificationInteractorDelegate
  let analyticsController: AnalyticsController
  let logger: Logging?

  var errorPopupViewModel = ConfirmationPopupViewModel()
  var issuanceVarificationInteractor: IssuanceVerificationInteractor
  var interactor: IssuanceCardInteractor
  var parInteractor: PARInteractor
  let issuanceCancellationInteractor: IssuanceCancellationInteractor
  let connectivityMonitor: NetworkConnectivityMonitor
  var promptData = PromptData(
    title: "Lets get you started",
    description: "Press the NFC button to start"
  )
  
  @Published var enteredPin = String()
  @Published var enteredCan = String()
  @Published var showHelpAndTipsActionSheet: Bool = false
  @Published var isErrorPopupVisible = false
  @Published var noInternetDialog = NoInternetDialogState()
  
  var finishAuthorizationResponseDTO: FinishAuthorizationResponse?
  var pendingCardCode: PendingCardCode?
  var missingCardCode: MissingCardCode?
  var isPinBlocked = false
  var credentialsFound = false
  var requestStartTime: Date?
  
  init(
    router: Router,
    interactor: IssuanceCardInteractor,
    parInteractor: PARInteractor,
    issuanceVarificationInteractor: IssuanceVerificationInteractor,
    secureEnclaveController: SecureEnclaveController,
    quickPinInteractor: QuickPinInteractor,
    analyticsController: AnalyticsController,
    issuanceCancellationInteractor: IssuanceCancellationInteractor,
    connectivityMonitor: NetworkConnectivityMonitor,
    config: any UIConfigType,
    requestURI: String,
    eidPin: String,
    eidFlow: EidFlowType = .authentication,
    delegate: IssuanceVerificationInteractorDelegate,
    logger: Logging?
  ) {
    guard
      let config = config as? IssuanceFlowUiConfig
    else {
      fatalError("OfferCodeViewModel:: Invalid configuration")
    }
    self.parInteractor = parInteractor
    self.interactor = interactor
    self.issuanceVarificationInteractor = issuanceVarificationInteractor
    self.secureEnclaveController = secureEnclaveController
    self.quickPinInteractor = quickPinInteractor
    self.delegate = delegate
    self.analyticsController = analyticsController
    self.issuanceCancellationInteractor = issuanceCancellationInteractor
    self.connectivityMonitor = connectivityMonitor
    self.logger = logger

    super.init(
      router: router,
      initialState: .init(
        error: nil,
        config: config,
        isLoading: false,
        eidPin: eidPin,
        navigationTitle: .issuanceScanningTitle,
        eidFlow: eidFlow,
        requestURI: requestURI
      )
    )
    enteredPin = eidPin
    issuanceVarificationInteractor.setDelegate(self)
  }
  
  func onViewAppeared() {
    issuanceVarificationInteractor.setDelegate(self)
  }

  func startAusweisReadFlow() {
    if pendingCardCode == nil, let missingCardCode {
      askForMissingCardCode(missingCardCode)
      return
    }
    switch viewState.eidFlow {
      case .authentication:
        setState({$0.copy(isLoading: true)})
        let code = pendingCardCode
        pendingCardCode = nil
        if code == .can, !enteredCan.isEmpty {
          onCANSubmission()
        } else {
          startEidScanning()
        }
      case .setEidPin:
        setState({$0.copy(isLoading: true)})
        let code = pendingCardCode
        pendingCardCode = nil
        switch code {
        case .can where !enteredCan.isEmpty:
          onCANSubmission()
        case .transportPin:
          issuanceVarificationInteractor.setDelegate(self)
          issuanceVarificationInteractor.setPin(enteredPin)
        case .can, nil:
          startSetupEidFlow()
        }
      case .confirmNewPin:
        break
    }
  }
  
  func startSetupEidFlow() {
    guard let requestURL = URL(string: viewState.requestURI) else {
      return
    }
    issuanceVarificationInteractor.setDelegate(self)
    issuanceVarificationInteractor.startChangePinFlow(tokenURL: requestURL, transportPin: enteredPin)
  }
  
  func viewHelpAndTips() {
    showHelpAndTipsActionSheet = true
  }

  func startEidScanning() {
    guard finishAuthorizationResponseDTO == nil else {
      return
    }
    issuanceVarificationInteractor.setDelegate(self)
    issuanceVarificationInteractor.confirmAuthentication(pin: enteredPin)
  }
  
  func onCANSubmission() {
    if !enteredCan.isEmpty {
      issuanceVarificationInteractor.setDelegate(self)
      issuanceVarificationInteractor.setCAN(enteredCan)
      enteredCan = ""
    }
  }
  
  func onCancelPinSubmission() {
    abandonIssuance()
    closeButtonTapped()
  }

  func abandonIssuance() {
    Task { [issuanceCancellationInteractor, issuanceVarificationInteractor] in
      await issuanceCancellationInteractor.cancelIssuance(
        verificationInteractor: issuanceVarificationInteractor
      )
    }
  }
}
