//
//  IssuanceCardViewModel+Extension.swift
//  feature-issuance
//
import logic_ui
import logic_resources
import feature_common
import logic_business
import JOSESwift
import MdocDataModel18013
import logic_api
import logic_core

extension IssuanceCardViewModel: IssuanceVerificationInteractorDelegate {
  func onBadState(error: String) {
    Task { @MainActor [weak self] in
      guard let self else { return }
      self.pendingCardCode = nil
      self.setState { $0.copy(isLoading: false) }
    }
  }
  
  func tcTokenExpired() {
    // Reached from the AusweisApp SDK callback chain, which is not main-actor isolated.
    Task { @MainActor [weak self] in
      guard let self else { return }
      self.setState({$0.copy(isLoading: false)})
      self.isErrorPopupVisible = true
      self.errorPopupViewModel.configureIssuanceRestart(
        startAgain: { [weak self] in
          self?.isErrorPopupVisible = false
          self?.restartIssuanceAfterExpiredPAR()
        },
        cancel: { [weak self] in
          self?.isErrorPopupVisible = false
          self?.stopIssuanceFlow(with: nil)
        }
      )
    }
  }

  @discardableResult
  func restartIssuanceAfterExpiredPAR() -> Task<Void, Never> {
    Task { [weak self] in
      guard let self else { return }
      self.setState({$0.copy(isLoading: true)})
      // Every exit path, including thrown errors, must drop the spinner.
      defer { self.setState({$0.copy(isLoading: false)}) }
      do {
        try await parInteractor.removePendingDocs(of: viewState.requestURI)
        let pendingDoc = try await parInteractor.issuePAR()
        guard let parURI = pendingDoc.authorizePresentationUrl else {
          throw PARGenerationError.wiaParCreationFailed
        }
        self.setState({$0.copy(requestURI: parURI)})
        if viewState.eidFlow == .authentication, let tokenURL = URL(string: parURI) {
          issuanceVarificationInteractor.prepareAuthentication(tokenURL: tokenURL)
        }
        self.startAusweisReadFlow()
      } catch where connectivityMonitor.isNoInternet(error) {
        noInternetDialog.present(
          retry: { [weak self] in self?.restartIssuanceAfterExpiredPAR() },
          cancel: { [weak self] in self?.router.pop() }
        )
      } catch where MDVMError.find(in: error)?.isBlocking == true {
        // Do nothing here. Shown by the full-screen blocking state.
      } catch {
        self.isErrorPopupVisible = true
        if let failure = TransportFailure.find(in: error) {
          errorPopupViewModel.configure(
            transportFailure: failure,
            dismiss: { [weak self] in
              self?.isErrorPopupVisible = false
              self?.router.pop()
            },
            close: { [weak self] in self?.isErrorPopupVisible = false }
          )
        } else {
          let analyticsTraceId = analyticsController.currentTraceID ?? ""
          let onLogConsent = analyticsController.sendRecentLogs(traceID:)
          let dismiss: () -> Void = { [weak self] in
            self?.isErrorPopupVisible = false
            self?.router.pop()
          }
          if let mdvmError = MDVMError.find(in: error) {
            errorPopupViewModel.configure(
              mdvmError: mdvmError,
              analyticsTraceId: analyticsTraceId,
              onLogConsent: onLogConsent,
              primaryAction: dismiss
            )
          } else {
            errorPopupViewModel.configure(
              backendError: (error as? BackendError) ?? .unknown,
              analyticsTraceId: analyticsTraceId,
              onLogConsent: onLogConsent,
              primaryAction: dismiss
            )
          }
        }
      }
    }
  }
  
  func canEnteredCorrectly() {
    Task { @MainActor [weak self] in
      guard let self else { return }
      self.missingCardCode = .pinAfterCan
      switch self.viewState.eidFlow {
      case .setEidPin:
        self.showTransportPinAfterCan()
      case .authentication:
        self.showCardPinAfterCan()
      case .confirmNewPin:
        break
      }
    }
  }
  
  func didSuccess(result: String) {
    Task {
      await finishAuthorization(with: result)
    }
  }

  private func finishAuthorization(with result: String) async {
    do {
      finishAuthorizationResponseDTO = try await interactor.executeFinishAuthorizationRequest(result)
      guard finishAuthorizationResponseDTO != nil else { return }
      issuanceVarificationInteractor.stop()
      self.setState({$0.copy(isLoading: false)})
      let config = UIConfig.IssuancePidPreviewViewConfig(
        primaryRoute: .featureIssuanceModule(
          .walletPinSetupInstructionView(
            config: makeInstructionsConfig()
          )
        )
      )
      router.push(with: .featureIssuanceCardModule(.issuancePidPreviewView(config: config)))
    } catch where connectivityMonitor.isNoInternet(error) {
      self.setState({$0.copy(isLoading: false)})
      noInternetDialog.present(
        retry: { [weak self] in
          Task { await self?.finishAuthorization(with: result) }
        },
        cancel: { [weak self] in self?.stopIssuanceFlow(with: error) }
      )
    } catch {
      self.setState({$0.copy(isLoading: false)})
      logger?.e(error.logDescriptor)
      if let failure = TransportFailure.find(in: error) {
        isErrorPopupVisible = true
        errorPopupViewModel.configure(
          transportFailure: failure,
          dismiss: { [weak self] in
            self?.isErrorPopupVisible = false
            self?.stopIssuanceFlow(with: error)
          }
        )
      }
    }
  }
  
  func didRecognizeCard() {
    logger?.d("didRecognizeCard")
  }
  
  func didNotRecognizeCard() {
    logger?.d("didNotRecognizeCard")
  }
  
  func requestPin() {
    issuanceVarificationInteractor.setPin(enteredPin)
  }
  
  func stopIssuanceFlow(with error: Error?) {
    if case .pinBlocked? = error as? IssuanceWorkflowError {
      isPinBlocked = true
      Task { @MainActor [weak self] in
        self?.showPinBlocked()
      }
      return
    }
    guard !isPinBlocked else { return }
    self.setState {
      $0.copy(isLoading: false)
    }
    abandonIssuance()
    // Add-document is not on the stack when the PID is re-added from the overview, so a bare
    // popTo(.issuanceAddDocument) would silently do nothing there.
    self.router.cancelToStart()
  }
  
  private func showPinBlocked() {
    setState { $0.copy(isLoading: false) }
    abandonIssuance()
    let isPinChange = viewState.eidFlow == .setEidPin
    let router = router
    router.push(with: .featureCommonModule(.illustratedNoticeView(config: IllustratedNoticeUiConfig(
      title: isPinChange ? .eidSetupPukRedirectToAusweisAppTitle : .pidPukRedirectToAusweisAppTitle,
      message: isPinChange ? .eidSetupPukRedirectToAusweisAppParagraph : .pidPukRedirectToAusweisAppParagraph,
      illustration: Theme.shared.image.ausweisAppHero,
      banner: isPinChange ? .eidSetupPukRedirectToAusweisAppBanner : .pidPukRedirectToAusweisAppBanner,
      primaryButtonTitle: isPinChange
        ? .eidSetupPukRedirectToAusweisAppPrimButton
        : .pidPukRedirectToAusweisAppPrimButton,
      primaryAction: .openAusweisApp,
      secondaryButtonTitle: isPinChange
        ? .eidSetupPukRedirectToAusweisAppSecButton
        : .pidPukRedirectToAusweisAppSecButton,
      onSecondary: { router.restartIssuance() },
      onClose: { router.cancelToDashboard() }
    ))))
  }

  func didRequestCAN() {
    logger?.d("didRequestCAN")
  }
  
  func invalidCANEntered(error: Error?, cardStatusInfo: CardStatusInfo?) {
    Task { @MainActor [weak self] in
      guard let self else { return }
      if error == nil {
        self.forgetEnteredPin()
        self.missingCardCode = .can
        self.doNavigation(navigationType: .push(self.getCANViewRoute()))
      } else {
        self.setState { $0.copy(isLoading: false) }
        self.doNavigation(navigationType: .push(self.canEntryRoute(initialErrorMessage: .issuanceErrorWrongCan)))
      }
    }
  }
  
  private func makeInstructionsConfig() -> UIConfig.InstructionsViewConfig {
    return UIConfig.InstructionsViewConfig(
      mainTitle: .walletPinSetupTitle,
      message: .walletPinSetupWarning,
      banner: .walletPinSetupBanner,
      image: Theme.shared.image.pinIllusItem,
      illustrationWidthFactor: 0.75,
      primaryButtonTitle: .walletPinSetupPrimaryButtonTitle,
      introStyle: .stepped(currentStep: 4, totalSteps: 4),
      primaryRoute: .featureIssuanceModule(.pinView(config: makeBiometryConfigForSetWalletPin(), issuanceVerificationInteractor: nil)),
      onClose: { [weak self] in self?.router.cancelToStart() },
      helpURL: AppEnvironment.faqSetupLink
    )
  }
  
  private func makeBiometryConfigForSetWalletPin() -> UIConfig.Biometry {
    return UIConfig.Biometry(
      navigationTitle: .setWalletPinTitle,
      primaryButtonTitle: .pidIssuanceWalletPinSetupPrimButton,
      quickPinOnlyCaption: .space,
      navigationSuccessType: .pop,
      navigationErrorScreen: nil,
      navigationBackType: .pop,
      isPreAuthorization: false,
      shouldInitializeBiometricOnCreate: true,
      invalidPinTitle: .issuanceCanEntryTitle,
      pinScreenType: .setupWalletPinflow,
      progressSteps: .init(current: 4, total: 4),
      imageIcon: Theme.shared.image.setupWalletPin,
      imageSize: CGSize(width: 80, height: 80),
      quickPinSize: 6,
      finishAuthorizationResponseDTO: finishAuthorizationResponseDTO
    )
  }
  
  private func canEntryRoute(initialErrorMessage: LocalizableStringKey? = nil) -> AppRoute {
    AppRoute.featureIssuanceModule(
      .pinView(config: UIConfig.Biometry(
        navigationTitle: .issuanceCanEntryTitle,
        caption: .canInfoTitle,
        primaryButtonTitle: .pidIssuanceCanEntryPrimButton,
        quickPinOnlyCaption: .space,
        navigationSuccessType: .pop,
        navigationErrorScreen: .push(getErrorRoute()),
        navigationBackType: .pop,
        isPreAuthorization: false,
        shouldInitializeBiometricOnCreate: true,
        invalidPinTitle: .issuanceErrorWrongCan,
        initialErrorMessage: initialErrorMessage,
        pinScreenType: .eidCanFlow,
        imageIcon: Theme.shared.image.ausweisCanHighlighted,
        imageSize: CGSize(width: 80, height: 80)
      ),
               onPinEntered:
                PinCallbackWrapper(
                  onEntered: { can in
                    Task { @MainActor in
                      if can == "success" {
                        self.router.pop(animated: true)
                      } else {
                        self.didSuccess(result: can)
                      }
                      self.issuanceVarificationInteractor.setDelegate(self)
                    }
                  }, onCanEntered: makeOnCanEntered(),
                  onCancelFlow: makeOnCancelFlow(),
                  onFlowStopped: makeOnFlowStopped()
                ),
               issuanceVerificationInteractor: issuanceVarificationInteractor
      )
    )
  }

  private func getCANViewRoute() -> AppRoute {
    let pinEntryView = canEntryRoute()

    let errorConfig = UIConfig.InvalidPin(
      title: .cardPinEnteredWrongTwice,
      caption: .cardPinEnteredWrongDescription,
      navigationSuccessType: .push(pinEntryView),
      navigationCancelType: .popTo(.featureIssuanceModule(.issuanceAddDocument(config: NoConfig()))),
      primaryButtonTitle: .canEingeben,
      secondaryButtonTitle: .canInfoTitle,
      pinScreenType: .eidCanFlow,
      onCancelFlow: makeOnCancelFlow()
    )
    return AppRoute.featureCommonModule(.errorView(config: errorConfig))
  }

  private func makeOnCancelFlow() -> @Sendable () -> Void {
    return { [weak self] in
      Task { @MainActor in
        guard let self else { return }
        self.abandonIssuance()
        self.cancelToDashboard()
      }
    }
  }

  private func makeOnFlowStopped() -> @Sendable ((any Error)?) -> Void {
    return { [weak self] error in
      guard case .pinBlocked? = error as? IssuanceWorkflowError else { return }
      Task { @MainActor in
        guard let self else { return }
        self.isPinBlocked = true
        self.issuanceVarificationInteractor.setDelegate(self)
        self.router.popTo(with: .featureIssuanceModule(
          .issuanceCard(config: NoConfig(), requestURI: "", eidPin: "", delegate: self)
        ))
        self.showPinBlocked()
      }
    }
  }

  private func makeOnCanEntered() -> @Sendable (String) -> Void {
    return { [weak self] can in
      Task { @MainActor in
        guard let self else { return }
        self.enteredCan = can
        self.pendingCardCode = .can
        self.setState { $0.copy(isLoading: false) }
        self.router.popTo(with: .featureIssuanceModule(
          .issuanceCard(config: NoConfig(), requestURI: "", eidPin: "", delegate: self)
        ))
      }
    }
  }

  private func showTransportPinAfterCan() {
    issuanceVarificationInteractor.setDelegate(self)
    router.popTo(with: scanRoute)
    let onCancelFlow = makeOnCancelFlow()
    doNavigation(navigationType: .push(.featureCommonModule(.lastTryPin(config: LastTryPinUiConfig.transportPin(
      onPrimary: { [weak self] in
        guard let self else { return }
        self.doNavigation(navigationType: .push(self.getTransportPinRetryRoute(initialErrorMessage: nil)))
      },
      onClose: { onCancelFlow() }
    )))))
  }

  private var scanRoute: AppRoute {
    .featureIssuanceModule(.issuanceCard(config: NoConfig(), requestURI: "", eidPin: "", delegate: self))
  }

  private func forgetEnteredPin() {
    enteredPin = ""
    pendingCardCode = nil
    setState { $0.copy(eidPin: "") }
  }

  func askForMissingCardCode(_ code: MissingCardCode) {
    switch (code, viewState.eidFlow) {
    case (.can, _):
      router.push(with: canEntryRoute())
    case (.pinAfterCan, .setEidPin):
      router.push(with: getTransportPinRetryRoute(initialErrorMessage: nil))
    case (.pinAfterCan, .authentication):
      router.push(with: cardPinAfterCanRoute())
    case (.pinAfterCan, .confirmNewPin):
      break
    }
  }

  private func showCardPinAfterCan() {
    setState { $0.copy(isLoading: false) }
    let config = UIConfig.Success(
      title: UIConfig.Success.Title(value: .canCorrect),
      description: .canCorrectDescription,
      buttons: [],
      visualKind: .defaultIcon,
      nextRoute: .pop,
      viewType: .canCorrect
    )
    router.push(with: .featureIssuanceCardModule(.issuanceSuccessView(config: config, callback: { @MainActor [weak self] in
      guard let self else { return }
      self.router.push(with: .featureCommonModule(.lastTryPin(config: LastTryPinUiConfig.cardPin(
        onPrimary: { [weak self] in
          guard let self else { return }
          self.router.push(with: self.cardPinAfterCanRoute())
        },
        onSetCardPin: { [weak self] in self?.setCardPinFromLastTryWarning() },
        onClose: makeOnCancelFlow()
      ))))
    })))
  }

  private func setCardPinFromLastTryWarning() {
    if issuanceVarificationInteractor.authenticationTokenURL != nil {
      issuanceVarificationInteractor.stop()
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
      guard let self else { return }
      self.router.push(with: .featureIssuanceModule(
        .setEidTransportPinInstructionsView(
          config: NoConfig(),
          issuanceVerificationInteractor: self.issuanceVarificationInteractor
        )
      ))
    }
  }

  private func cardPinAfterCanRoute() -> AppRoute {
    AppRoute.featureIssuanceModule(
      .pinView(
        config: UIConfig.Biometry(
          navigationTitle: .issuanceEidPinEntryTitle,
          caption: nil,
          primaryButtonTitle: .canCorrectPrimButton,
          quickPinOnlyCaption: .space,
          navigationSuccessType: .pop,
          navigationErrorScreen: .push(getErrorRoute()),
          navigationBackType: .pop,
          isPreAuthorization: false,
          shouldInitializeBiometricOnCreate: true,
          invalidPinTitle: .invalidQuickPin,
          pinScreenType: .eidPinAfterCanFlow,
          imageIcon: Theme.shared.image.personalausweisLogo,
          imageSize: CGSize(width: 105.0089, height: 144.0464),
          quickPinSize: 6
        ),
        onPinEntered: PinCallbackWrapper(
          onEntered: makeOnCardPinEntered(),
          onCancelFlow: makeOnCancelFlow(),
          onFlowStopped: makeOnFlowStopped()
        ),
        issuanceVerificationInteractor: issuanceVarificationInteractor
      )
    )
  }

  private func makeOnCardPinEntered() -> @Sendable (String) -> Void {
    return { [weak self] pin in
      Task { @MainActor in
        guard let self else { return }
        self.enteredPin = pin
        self.missingCardCode = nil
        self.setState { $0.copy(isLoading: false) }
        self.router.popTo(with: .featureIssuanceModule(
          .issuanceCard(config: NoConfig(), requestURI: "", eidPin: "", delegate: self)
        ))
      }
    }
  }

  private func getErrorRoute() -> AppRoute {
    let errorConfig = UIConfig.InvalidPin(
      title: .invalidQuickPin,
      navigationSuccessType: .pop,
      navigationCancelType: .popTo(.featureIssuanceModule(.issuanceAddDocument(config: NoConfig()))),
      primaryButtonTitle: .tryAgain,
      onCancelFlow: makeOnCancelFlow()
    )
    return AppRoute.featureCommonModule(.errorView(config: errorConfig))
  }

  func invalidPinErrorReceived(error: (any Error)?, cardStatusInfo: CardStatusInfo?) {
    Task { @MainActor [weak self] in
      guard let self else { return }
      switch self.viewState.eidFlow {
      case .setEidPin:
        self.doNavigation(navigationType: .push(self.getTransportPinRetryRoute()))
      case .authentication, .confirmNewPin:
        self.doNavigation(navigationType: .push(self.getInvalidPinRoute()))
      }
    }
  }

  func getTransportPinRetryRoute(initialErrorMessage: LocalizableStringKey? = .transportPinWrongEntry) -> AppRoute {
    AppRoute.featureIssuanceModule(
      .pinView(
        config: UIConfig.Biometry(
          navigationTitle: .transportPinViewTitle,
          caption: .setupPinTransportViewSecondaryButtonTitle,
          quickPinOnlyCaption: .space,
          navigationSuccessType: .pop,
          navigationErrorScreen: nil,
          navigationBackType: .pop,
          isPreAuthorization: true,
          shouldInitializeBiometricOnCreate: true,
          invalidPinTitle: .transportPinWrongEntry,
          initialErrorMessage: initialErrorMessage,
          pinScreenType: .transportPinRetryFlow,
          imageIcon: Theme.shared.image.transportPinLetter,
          imageSize: CGSize(width: 150, height: 200),
          quickPinSize: 5
        ),
        onPinEntered: PinCallbackWrapper(onEntered: { [weak self] pin in
          Task { @MainActor in
            guard let self else { return }
            self.enteredPin = pin
            self.missingCardCode = nil
            self.pendingCardCode = .transportPin
            self.setState { $0.copy(isLoading: false) }
            self.router.popTo(with: self.scanRoute)
          }
        }, onCancelFlow: makeOnCancelFlow()),
        issuanceVerificationInteractor: nil
      )
    )
  }
  
  func getEidPinRetryRoute() -> AppRoute {
    AppRoute.featureIssuanceModule(
      .pinView(
        config: UIConfig.Biometry(
          navigationTitle: .issuanceEidPinEntryTitle,
          caption: .pidCardPinEntrySecButton,
          quickPinOnlyCaption: .space,
          navigationSuccessType: .pop,
          navigationBackType: .pop,
          isPreAuthorization: true,
          shouldInitializeBiometricOnCreate: true,
          invalidPinTitle: .issuanceErrorWrongCan,
          pinScreenType: .eidPinRetryFlow,
          progressSteps: .init(current: 2, total: 4),
          imageIcon: nil
        ),
        onPinEntered: PinCallbackWrapper(
          onEntered: makeOnCardPinEntered(),
          onCancelFlow: makeOnCancelFlow(),
          onFlowStopped: makeOnFlowStopped()
        ),
        issuanceVerificationInteractor: issuanceVarificationInteractor
      )
    )
  }

  private func getInvalidPinRoute() -> AppRoute {
    let errorConfig = UIConfig.InvalidPin(
      title: .invalidQuickPin,
      navigationSuccessType: .push(getEidPinRetryRoute()),
      navigationCancelType: .popTo(.featureIssuanceModule(.issuanceAddDocument(config: NoConfig()))),
      primaryButtonTitle: .tryAgain,
      onCancelFlow: makeOnCancelFlow()
    )
    return AppRoute.featureCommonModule(.errorView(config: errorConfig))
  }
  
  private func doNavigation(navigationType: UIConfig.ThreeWayNavigationType) {
    switch navigationType {
    case .popTo(let route):
      router.popTo(with: route)
    case .push(let route):
      router.push(with: route)
    case .pop:
      router.pop()
    }
  }
  
  public func setNewPin() {
    router.push(with:
        .featureIssuanceCardModule(
            .setNewEidInstructionsPinView(
                config: NoConfig(),
                issuanceVerificationInteractor: issuanceVarificationInteractor,
                pinCallbackWrapper: PinCallbackWrapper(onEntered: { newPin in
                  Task { @MainActor in
                     self.issuanceVarificationInteractor.setDelegate(self)
                     self.issuanceVarificationInteractor.assignNewPin(newPin)
                     self.router.popTo(with: .featureIssuanceModule(.issuanceCard(config: NoConfig(), requestURI: "", eidPin: "", delegate: self)))
                    }
                }, onCancelFlow: makeOnCancelFlow()),
                pinScreenType: .setupNewEidPinFlow
            )
        )
    )
  }
  
  func onChangePinCompleted(success: Bool) {
    logger?.d("IssuanceCardViewModel:: change PIN completed, success: \(success)")
    Task { @MainActor [weak self] in
      guard let self else { return }
      self.setState { $0.copy(isLoading: false) }
      guard success || self.viewState.eidFlow != .setEidPin else {
        self.pendingCardCode = nil
        return
      }
      self.delegate.onChangePinCompleted(success: success)
    }
  }
}
