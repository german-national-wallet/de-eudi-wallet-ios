//
//  InvalidPinRetryMessageViewModel.swift
//  feature-common
//

import logic_ui
import logic_resources
import logic_api
import feature_common

@Copyable
public struct InvalidPinRetryMessageViewState: ViewState {
  let config: UIConfig.InvalidPinRetryMessageConfig
}

final class InvalidPinRetryMessageViewModel<Router: RouterHost>: ViewModel<Router, InvalidPinRetryMessageViewState> {

  enum PidDeletionDestination {
    case addDocument
    case overview
  }

  @Published var countdownText: String = ""
  @Published var showInfoSheet: Bool = false
  @Published var showForgotPinPopup: Bool = false
  @Published var showDeletePidPopupDestination: PidDeletionDestination?
  @Published var showCounterView: Bool = true
  @Published var showWarningMessageView: Bool = true
  @Published var showBlockedUserButtons: Bool = false

  private var timer: Timer?
  private var targetDate: Date?
  var warningImage: Image = Theme.shared.image.errorIndicatorIcon
  var warningMessage: String?
  var topSpacerHeightFactor = 5.0

  var isBlocked: Bool {
    viewState.config.invalidPasswordResponse?.isBlocked == true
    || viewState.config.retryMessage == .walletPinBlockedMessage
  }

  var titleKey: LocalizableStringKey {
    isBlocked ? .pidPresentationRetryCounterLockedTitle : viewState.config.mainTitle
  }

  var confirmationPopupViewModel: ConfirmationPopupViewModel!
  let deletePidPopupViewModel = ConfirmationPopupViewModel()
  var pidRevokeInteractor: PIDRevokeInteractor
  private let prefsController: PrefsController
  private let deepLinkController: DeepLinkController
  
  public init(
    router: Router,
    config: any UIConfigType,
    pidRevokeInteractor: PIDRevokeInteractor,
    prefsController: PrefsController,
    deepLinkController: DeepLinkController
  ) {
    guard let config = config as? UIConfig.InvalidPinRetryMessageConfig else {
      fatalError("Config error :: config must be of type UIConfig.InstructionsViewConfig")
    }
    self.pidRevokeInteractor = pidRevokeInteractor
    self.prefsController = prefsController
    self.deepLinkController = deepLinkController
    
    super.init(
      router: router,
      initialState: .init(
        config: config
      )
    )
    setupWarningIcon()
    setupConfirmationPopup()
    setupDeletePidPopup()
    startTimer()
    setupWarningMessageView()
    setupButtons()
  }

  private func setupConfirmationPopup() {
    confirmationPopupViewModel = ConfirmationPopupViewModel()
    confirmationPopupViewModel.configure(
      title: LocalizableStringKey.pidPresentationRetryCounterResetOverlayTitle.toString,
      detail: LocalizableStringKey.pidPresentationRetryCounterResetOverlayParagraph.toString,
      titleIcon: Theme.shared.image.warningIndicator,
      confirmButtonBackgroundColor: DSColor.error,
      primaryButtontitle: LocalizableStringKey.pidPresentationRetryCounterResetOverlayButton.toString,
      secondaryButtontitle: LocalizableStringKey.back.toString,
      primaryAction: {
        Task {
          await self.resetWallet()
        }
      },
      secondaryAction: {
        self.showForgotPinPopup = false
      }
   )
  }

  private func setupDeletePidPopup() {
    deletePidPopupViewModel.configure(
      title: LocalizableStringKey.pidInspectionDialogDeletePidTitle.toString,
      detail: "",
      titleIcon: Theme.shared.image.warningCircle,
      confirmButtonBackgroundColor: DSColor.error,
      primaryButtontitle: LocalizableStringKey.pidPresentationRetryCounterResetOverlayButton.toString,
      secondaryButtontitle: LocalizableStringKey.pidInspectionDialogDeletePidSecButton.toString,
      primaryAction: { [weak self] in
        Task {
          await self?.resetWallet()
        }
      },
      secondaryAction: { [weak self] in
        self?.showDeletePidPopupDestination = nil
      }
    )
  }

  func requestPidDeletion(navigatingTo destination: PidDeletionDestination) {
    showDeletePidPopupDestination = destination
  }

  private func setupWarningIcon() {
    guard let response = viewState.config.invalidPasswordResponse else {
      return
    }
    if response.isBlocked {
      warningImage = Theme.shared.image.setupWalletPin
      warningMessage = LocalizableStringKey.pidPresentationRetryCounterBlockedParagraph.toString
      showCounterView = false
    } else {
      warningImage = Theme.shared.image.orangeRetryError
      if response.tryCounter == 1 {
        warningMessage = LocalizableStringKey.walletPinLastTryLeft.toString
      }
    }
  }

  private func setupWarningMessageView() {
    if let response = viewState.config.invalidPasswordResponse,
       let tryCounter = response.tryCounter {
      if tryCounter < 2 {
        showWarningMessageView = true
      }
    }
  }

  private func setupButtons() {
    if let response = viewState.config.invalidPasswordResponse, response.isBlocked {
      showBlockedUserButtons = true
    } else {
      showBlockedUserButtons = false
    }
  }

  func resetWallet() async {
    defer {
      showDeletePidPopupDestination = nil
    }
    do {
      try await pidRevokeInteractor.deletePIDFromWallet()
    } catch {
      // Reset did not complete; do not advance to startup with a half-torn-down wallet.
      return
    }
    await deepLinkController.setDeeplinkFlowFlag(false)

    navigate(afterPidDeletionTo: showDeletePidPopupDestination)
  }

  private func navigate(afterPidDeletionTo destination: PidDeletionDestination?) {
    switch destination {
    case .addDocument:
      cancelToDashboard()
      router.push(with: .featureIssuanceModule(.issuanceOnboardingCardView))
    case .overview, nil:
      cancelToDashboard()
    }
  }
  func sendUserToDashboard() {
    router.popTo(with: .featureStartupModule(.startup))
  }

  private func startTimer() {
    timer?.invalidate()

    timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
        self?.updateCountdown()
    }
  }

  private func updateCountdown() {
    guard let targetDate = viewState.config.invalidPasswordResponse?.tryAllowedAfter?.convertStringTimestampToDate() else { return }

    let now = Date()
    let remaining = targetDate.timeIntervalSince(now)

    if remaining <= 0 {
      timer?.invalidate()
      countdownText = "00:00:00"
      
      if let remoteSessionCoordinator = viewState.config.remoteSessionCoordinator {
        prefsController.remove(forKey: .invalidPinResponse)
        router.push(
          with: .featurePresentationModule(
            .presentationRPInfo(
              presentationCoordinator: remoteSessionCoordinator,
              originator: .featureDashboardModule(.dashboard)
            )
          )
        )
      } else {
        router.popTo(with: .featurePresentationModule(.showPinView(config: NoConfig())))
      }
    } else {
        countdownText = formatTime(from: remaining)
    }
  }

  private func formatTime(from interval: TimeInterval) -> String {
    let seconds = Int(interval)
    let hours = seconds / 3600
    let minutes = (seconds % 3600) / 60
    let secs = seconds % 60

    return String(format: "%02d:%02d:%02d", hours, minutes, secs)
  }

  func getTimeLeftToRetry() -> String {
    if let response = viewState.config.invalidPasswordResponse,
       let tryAllowedAfter = response.tryAllowedAfter,
        let result = response.timestamp.timeDifference(to: tryAllowedAfter) {
      return result
    }
    return ""
  }

  deinit {
    timer?.invalidate()
  }
  
}
