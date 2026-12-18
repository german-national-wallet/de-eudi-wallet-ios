//
//  IssuanceWorkflowInteractor.swift
//  feature-issuance
//

import Foundation
import AusweisApp2SDKWrapper
import logic_ui
import logic_core
import logic_business
import logic_resources

protocol IssuanceWorkflowInteractorDelegate: AnyObject {
  func didRecognizeCardByWorkflowConroller()
  func didNotRecognizeCardByWorkflowConroller()
  func requestPinByWorkflowConroller()
  func didReceiveSuccessByWorkflowConroller(_ url: String)
  func stopIssuanceFlow(with error: Error?)
  func didRequestCAN()
  func enterCANErrorReceived(error: Error?, cardStatusInfo: CardStatusInfo?)
  func invalidPinErrorReceived(error: Error?, cardStatusInfo: CardStatusInfo?)
  func setNewPin()
  func onChangePinCompleted(success: Bool)
  func canEnteredCorrectly()
  func tcTokenExpired()
  func onBadState(error: String)
  func didReceiveConsentData(_ consentData: EIDConsentData)
}

protocol IssuanceWorkflowInteractor: AnyObject {
  var delegate: IssuanceWorkflowInteractorDelegate? { get set }
  func prepare(tokenURL: URL)
  func confirm(pin: String)
  func startPinChangeFlow(tokenURL: URL, transportPin: String)
  func stop()
  func setPin(_ pin: String)
  func assignNewPin(_ pin: String)
  func setCAN(_ can: String)
  func changeWorkFlowType(_ type: EidFlowType)
}

public enum IssuanceWorkflowError: Error {
  case getTcTokenNetworkError
  case userCancelled
  case authenticationStartFailed
  case internalError
  case invalidCAN
  case invalidPin
  case pinBlocked
}

final class IssuanceWorkflowInteractorImpl: IssuanceWorkflowInteractor {
  private enum ResultKey {
    static let major = "ResultMajor"
    static let minor = "ResultMinor"
    static let message = "ResultMessage"
  }
  
  private enum ResultMajor {
    static let ok = "ok"
  }
  
  private enum ResultSpecialError {
    static let userCancelled = "User_Cancelled"
    static let tceFailed = "trustedChannelEstablishmentFailed"
  }
  
  private var tokenURL: URL?
  private let controller = AA2SDKWrapper.workflowController
  private let logger: Logging?
  private let simulatedCardKeyGenerator: SimulatedEIDCardKeyGenerator
  private var canRequested = false
  private var sentCan: String?
  private var can: String?
  private var isCanReplayed = false
  private var isPinIncorrect = false
  private var isTransportPinSubmitted = false
  private var enteredPin: String?
  private var workflowType: EidFlowType = .authentication
  private var areCallbacksRegistered = false
  private var isAuthenticationConfirmed = false
  private var isAuthenticationAccepted = false
  private var isConsentDataReceived = false
  private var requestedAttributes: [EIDAttribute] = []
  
  var delegate: IssuanceWorkflowInteractorDelegate?
  
  init(
    logger: Logging?,
    simulatedCardKeyGenerator: SimulatedEIDCardKeyGenerator = SimulatedEIDCardKeyGenerator()
  ) {
    self.logger = logger
    self.simulatedCardKeyGenerator = simulatedCardKeyGenerator
  }
  
  func startPinChangeFlow(tokenURL: URL, transportPin: String) {
    registerCallbacksIfNeeded()
    self.tokenURL = tokenURL
    self.enteredPin = transportPin
    isTransportPinSubmitted = false
    canRequested = false
    isCanReplayed = false
    if controller.isStarted {
      controller.stop()
    }
    controller.start()
  }
  
  func prepare(tokenURL: URL) {
    registerCallbacksIfNeeded()
    self.tokenURL = tokenURL
    canRequested = false
    sentCan = nil
    can = nil
    isCanReplayed = false
    isPinIncorrect = false
    resetAuthenticationConsent()

    if !controller.isStarted {
      controller.start()
    } else {
      startAuthentication()
    }
  }

  func confirm(pin: String) {
    enteredPin = pin
    guard !isAuthenticationAccepted else {
      setPin(pin)
      return
    }
    isAuthenticationConfirmed = true
    acceptAuthenticationIfReady()
  }

  private func acceptAuthenticationIfReady() {
    guard isAuthenticationConfirmed, isConsentDataReceived, !isAuthenticationAccepted else {
      return
    }
    isAuthenticationAccepted = true
    controller.accept()
  }

  private func resetAuthenticationConsent() {
    isAuthenticationConfirmed = false
    isAuthenticationAccepted = false
    isConsentDataReceived = false
    requestedAttributes = []
  }
  
  func stop() {
    if controller.isStarted {
      controller.stop()
    }
    unregisterCallbacksIfNeeded()
    controller.cancel()
    tokenURL = nil
    sentCan = nil
    can = nil
    resetAuthenticationConsent()
  }
  
  func setPin(_ pin: String) {
    enteredPin = pin
    if workflowType == .setEidPin {
      isTransportPinSubmitted = true
    }
    if AppEnvironment.isUITesting || AppState.shared.useSimulatedEIDCard {
      controller.setPin(nil)
    } else {
      controller.setPin(pin)
    }
  }
  
  func setCAN(_ can: String) {
    sentCan = can
    controller.setCan(can)
  }
  
  func changeWorkFlowType(_ type: EidFlowType) {
    workflowType = type
  }
  
  func assignNewPin(_ newPin: String) {
    controller.setNewPin(newPin)
  }

  private func registerCallbacksIfNeeded() {
    guard !areCallbacksRegistered else {
      return
    }
    controller.registerCallbacks(self)
    areCallbacksRegistered = true
  }

  private func unregisterCallbacksIfNeeded() {
    guard areCallbacksRegistered else {
      return
    }
    controller.unregisterCallbacks(self)
    areCallbacksRegistered = false
  }
}

extension IssuanceWorkflowInteractorImpl: WorkflowCallbacks {
  func onAccessRights(error: String?, accessRights: AusweisApp2SDKWrapper.AccessRights?) {
    if let error {
      logger?.e("IDGO -> 3. onAccessRights called, error: \(error)")
    }

    guard let accessRights else {
      delegate?.stopIssuanceFlow(with: IssuanceWorkflowError.internalError)
      return
    }

    guard accessRights.requiredRights == accessRights.effectiveRights else {
      controller.setAccessRights([])
      return
    }

    do {
      requestedAttributes = try accessRights.requiredRights.map(EIDAttribute.init)
    } catch {
      logger?.e("IDGO -> 3. onAccessRights unexpected attribute")
      delegate?.stopIssuanceFlow(with: IssuanceWorkflowError.internalError)
      return
    }
    controller.getCertificate()
  }
  
  private func getURLComponents(from url: URL?) -> URLComponents? {
    guard let refreshURLOrCommunicationErrorAddress = url,
          let refreshURLOrCommunicationErrorAddressComponents = URLComponents(
            url: refreshURLOrCommunicationErrorAddress,
            resolvingAgainstBaseURL: false
          ) else {
      return nil
    }
    return refreshURLOrCommunicationErrorAddressComponents
  }
  
  private func authenticationCompletedWithSuccess(url: URL?) {
    guard let refreshUrlComponent = getURLComponents(from: url) else {
      return
    }
    var queryItems = refreshUrlComponent.queryItems ?? []
    queryItems.append(URLQueryItem(name: ResultKey.major, value: ResultMajor.ok))
    var refreshURLComponents = refreshUrlComponent
    refreshURLComponents.queryItems = refreshURLComponents.queryItems?.filter { $0.name == "issuer_state" }
    
    if let modifiedURL = refreshURLComponents.url?.absoluteString {
      Task {
        await delegate?.didReceiveSuccessByWorkflowConroller(modifiedURL)
      }
    } else {
      logger?.e("Error: Could not generate modified URL")
    }
  }
  
  func onAuthenticationCompleted(authResult: AusweisApp2SDKWrapper.AuthResult) {
    guard let resultData = authResult.result,
          let resultMajorSuffix = resultData.major.split(separator: "#").last else {
      return
    }
    let resultMajor = String(resultMajorSuffix)
    
    if resultMajor == ResultMajor.ok {
      authenticationCompletedWithSuccess(url: authResult.url)
      
    } else if resultData.reason == ResultSpecialError.userCancelled {
      logger?.d("IDGO -> onAuthenticationCompleted: user cancelled")
      controller.stop()
      delegate?.stopIssuanceFlow(with: IssuanceWorkflowError.userCancelled)
    } else {
      var resultMinor: String?
      var urlComponent = getURLComponents(from: authResult.url)
      var queryItems = urlComponent?.queryItems ?? []
      
      if let resultMinorSuffix = resultData.minor?.split(separator: "#").last {
        resultMinor = String(resultMinorSuffix)
        queryItems.append(URLQueryItem(name: ResultKey.minor, value: resultMinor))
      }
      
      if resultMinor == ResultSpecialError.tceFailed, let resultMessage = resultData.reason {
        queryItems.append(URLQueryItem(name: ResultKey.message, value: resultMessage))
        delegate?.tcTokenExpired()
      }
      urlComponent?.queryItems = queryItems
      
      logger?.e("IDGO -> onAuthenticationCompleted error minor: \(String(describing: resultMinor))")
      if let resultMinor = resultMinor, resultMinor == "cancellationByUser" {
        stop()
        delegate?.stopIssuanceFlow(with: IssuanceWorkflowError.userCancelled)
      } else {
        //  delegate?.stopIssuanceFlow(with: nil)
      }
    }
    stop()
  }
  
  func onAuthenticationStarted() {
    
  }
  
  func onAuthenticationStartFailed(error: String) {
    logger?.e("IDGO -> onAuthenticationStartFailed: Auth Failed")
    delegate?.stopIssuanceFlow(with: IssuanceWorkflowError.authenticationStartFailed)
  }
  
  func onBadState(error: String) {
    logger?.e("IDGO -> onBadState: \(error)")
    delegate?.onBadState(error: error)
  }
  
  func onCertificate(certificateDescription: AusweisApp2SDKWrapper.CertificateDescription) {
    let consentData = EIDConsentData(
      attributes: requestedAttributes.compactMap(\.displayKey),
      certificate: EIDCertificateInfo(
        subjectName: certificateDescription.subjectName,
        subjectURL: certificateDescription.subjectUrl?.absoluteString,
        issuerName: certificateDescription.issuerName,
        issuerURL: certificateDescription.issuerUrl?.absoluteString,
        termsOfUsage: certificateDescription.termsOfUsage,
        validFrom: certificateDescription.validity.effectiveDate,
        validUntil: certificateDescription.validity.expirationDate
      )
    )
    isConsentDataReceived = true
    delegate?.didReceiveConsentData(consentData)
    acceptAuthenticationIfReady()
  }
  
  func onChangePinCompleted(changePinResult: AusweisApp2SDKWrapper.ChangePinResult) {
    if controller.isStarted {
      controller.stop()
    }
    unregisterCallbacksIfNeeded()
    controller.cancel()
    
    tokenURL = nil
    canRequested = false
    isPinIncorrect = false
    isTransportPinSubmitted = false
    enteredPin = nil
    workflowType = .authentication
    resetAuthenticationConsent()
    if changePinResult.success {
      sentCan = nil
      can = nil
    } else {
      logger?.d("IDGO -> onChangePinCompleted failed: \(String(describing: changePinResult.reason))")
    }

    delegate?.onChangePinCompleted(success: changePinResult.success)
  }
  
  func onChangePinStarted() {
    logger?.d("on change pin started")

  }
  
  func onEnterCan(error: String?, reader: AusweisApp2SDKWrapper.Reader) {
    logger?.e("IDGO -> onEnterCan: Please enter CAN (\(String(describing: error))")

    if workflowType == .setEidPin, !canRequested, let can {
      canRequested = true
      isCanReplayed = true
      controller.setCan(can)
      return
    }

    controller.interrupt()
    enteredPin = nil
    
    let cardStatusInfo = CardStatusInfo(deactivated: reader.card?.deactivated, inoperative: reader.card?.inoperative, pinRetryCounter: reader.card?.pinRetryCounter)
    
    if !canRequested {
      canRequested.toggle()
      delegate?.enterCANErrorReceived(error: nil, cardStatusInfo: cardStatusInfo)
    } else {
      delegate?.enterCANErrorReceived(error: IssuanceWorkflowError.invalidCAN, cardStatusInfo: cardStatusInfo)
    }
  }
  
  func onEnterNewPin(error: String?, reader: AusweisApp2SDKWrapper.Reader) {
    logger?.e("IDGO -> onEnterNewPin:")
    controller.interrupt()
    delegate?.setNewPin()
  }
  
  func onEnterPin(error: String?, reader: AusweisApp2SDKWrapper.Reader) {
   
    if canRequested {
      canRequested = false
      if let sentCan {
        can = sentCan
      }
      if isCanReplayed {
        isCanReplayed = false
      } else {
        controller.interrupt()
        delegate?.canEnteredCorrectly()
        return
      }
    }
    
    switch workflowType {
    case .setEidPin:
      if !isTransportPinSubmitted {
        isTransportPinSubmitted = true
        controller.setPin(enteredPin)
      } else {
        controller.interrupt()
        let cardStatusInfo = CardStatusInfo(deactivated: reader.card?.deactivated, inoperative: reader.card?.inoperative, pinRetryCounter: reader.card?.pinRetryCounter)
        delegate?.invalidPinErrorReceived(error: IssuanceWorkflowError.invalidPin, cardStatusInfo: cardStatusInfo)
      }
    case .authentication:
      if !isPinIncorrect {
       isPinIncorrect = true
        delegate?.requestPinByWorkflowConroller()
      } else if isPinIncorrect {
        controller.interrupt()
        let cardStatusInfo = CardStatusInfo(deactivated: reader.card?.deactivated, inoperative: reader.card?.inoperative, pinRetryCounter: reader.card?.pinRetryCounter)
        delegate?.invalidPinErrorReceived(error: IssuanceWorkflowError.invalidPin, cardStatusInfo: cardStatusInfo)
      }
    case .confirmNewPin:
      break
    }
  }
  
  func onEnterPuk(error: String?, reader: AusweisApp2SDKWrapper.Reader) {
    logger?.e("IDGO -> onEnterPuk: \(String(describing: error))")
    if AppEnvironment.isUITesting || AppState.shared.useSimulatedEIDCard {
      controller.setPuk("1133557799")
      return
    }
    controller.interrupt()
    delegate?.stopIssuanceFlow(with: IssuanceWorkflowError.pinBlocked)
  }
  
  func onInfo(versionInfo: AusweisApp2SDKWrapper.VersionInfo) {
    logger?.d("IDGO -> onInfo: \(versionInfo)")
  }
  
  func onInsertCard(error: String?) {
    logger?.e("IDGO -> 4. onInsertCard")
    if AppEnvironment.isUITesting || AppState.shared.useSimulatedEIDCard {
      controller.setCard(
        name: AppEnvironment.ausweisSdkSimulatorIdentifier,
        simulator: makeSimulatedCard()
      )
    }
  }

  private func makeSimulatedCard() -> Simulator? {
    guard let pseudonymKey = simulatedCardKeyGenerator.generatePseudonymKeyHex() else {
      logger?.e("IDGO -> Failed to generate simulated eID card pseudonym key")
      return nil
    }
    return Simulator(
      withFiles: SimulatedEIDCardDataFiles.ausweisAppDefaults,
      withKeys: [SimulatorKey(withId: SimulatedEIDCardKeyGenerator.pseudonymKeyId, withContent: pseudonymKey)]
    )
  }
  
  func onInternalError(error: String) {
    logger?.e("IDGO -> onInternalError: \(error)")
    delegate?.stopIssuanceFlow(with: IssuanceWorkflowError.internalError)
  }
  
  func onPause(cause: AusweisApp2SDKWrapper.Cause) {
    logger?.d("IDGO -> onPause: \(cause)")
  }
  
  func onReader(reader: AusweisApp2SDKWrapper.Reader?) {
    guard let reader,
          let card = reader.card else {
      logger?.e("IDGO -> onReader: reader is nil")
      return
    }
    
    if card.deactivated == true {
      self.delegate?.didNotRecognizeCardByWorkflowConroller()
    } else {
      self.delegate?.didRecognizeCardByWorkflowConroller()
    }
  }
  
  func onReaderList(readers: [AusweisApp2SDKWrapper.Reader]?) {
    logger?.e("IDGO -> onReaderList: \(String(describing: readers))")
  }
  
  func onStarted() {
    if workflowType == .setEidPin {
      controller.startChangePin(withUserInfoMessages: Self.userInfoMessages(for: .setEidPin))
    } else {
      startAuthentication()
    }
  }

  private func startAuthentication() {
    guard let tokenURL, !tokenURL.absoluteString.isEmpty else {
      logger?.e("IssuanceWorkflowInteractor :: tokenURL is empty")
      return
    }
    controller.startAuthentication(
      withTcTokenUrl: tokenURL,
      withDeveloperMode: AppBuildVariant.current.offersSimulatedEIDCard,
      withUserInfoMessages: Self.userInfoMessages(for: .authentication),
      withStatusMsgEnabled: true
    )
  }

  static func userInfoMessages(for flow: EidFlowType) -> AA2UserInfoMessages {
    let successParagraph: LocalizableStringKey
    let errorParagraph: LocalizableStringKey
    switch flow {
    case .setEidPin, .confirmNewPin:
      successParagraph = .nfcSystemSheetParagraphSuccessOneTimePin
      errorParagraph = .nfcSystemSheetParagraphErrorOneTimePin
    case .authentication:
      successParagraph = .nfcSystemSheetParagraphSuccessCardPin
      errorParagraph = .nfcSystemSheetParagraphErrorCardPin
    }

    func sheetText(_ title: LocalizableStringKey, _ paragraph: LocalizableStringKey) -> String {
      "\(title.toString)\n\(paragraph.toString)"
    }

    // iOS shows its own "Ready to Scan" title above this message.
    return AA2UserInfoMessages(
      sessionStarted: LocalizableStringKey.nfcSystemSheetParagraphStartTop.toString,
      sessionFailed: sheetText(.nfcSystemSheetTitleError, errorParagraph),
      sessionSucceeded: sheetText(.nfcSystemSheetTitleSuccess, successParagraph),
      sessionInProgress: sheetText(.nfcSystemSheetTitleProgress, .nfcSystemSheetParagraphProgress)
    )
  }
  
  func onStatus(workflowProgress: AusweisApp2SDKWrapper.WorkflowProgress) {
    
  }
  
  func onWrapperError(error: AusweisApp2SDKWrapper.WrapperError) {
    
  }
}
