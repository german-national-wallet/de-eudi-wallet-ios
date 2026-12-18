//
//  IssuanceCardViewModelTests.swift
//  IssuanceCardViewModelTests
//
//  Created by Tamas Dancsi  on 05.05.26.
//

import XCTest
import Cuckoo
import feature_common
import logic_api
import logic_core
import logic_resources
import logic_ui
@testable import feature_issuance

@MainActor
final class IssuanceCardViewModelTests: XCTestCase {

  private var router: MockRouterHost!
  private var interactor: MockIssuanceCardInteractor!
  private var parInteractor: MockPARInteractor!
  private var issuanceVerificationInteractor: MockIssuanceVerificationInteractor!
  private var secureEnclaveController: MockSecureEnclaveController!
  private var quickPinInteractor: MockQuickPinInteractor!
  private var delegate: MockIssuanceVerificationInteractorDelegate!
  private var connectivityMonitor: MockNetworkConnectivityMonitor!

  override func setUp() {
    super.setUp()

    router = MockRouterHost()
    interactor = MockIssuanceCardInteractor()
    parInteractor = MockPARInteractor()
    issuanceVerificationInteractor = MockIssuanceVerificationInteractor()
    secureEnclaveController = MockSecureEnclaveController()
    quickPinInteractor = MockQuickPinInteractor()
    delegate = MockIssuanceVerificationInteractorDelegate()
    connectivityMonitor = .stubbed()
    stub(issuanceVerificationInteractor) { mock in
      when(mock.setDelegate(any())).thenDoNothing()
    }
  }

  override func tearDown() {
    connectivityMonitor = nil
    delegate = nil
    quickPinInteractor = nil
    secureEnclaveController = nil
    issuanceVerificationInteractor = nil
    parInteractor = nil
    interactor = nil
    router = nil

    super.tearDown()
  }

  func testStartAusweisReadFlow_WhenAuthenticationFlow_ThenConfirmsPreparedAuthenticationWithPin() {
    let sut = makeSUT(eidFlow: .authentication)
    stub(issuanceVerificationInteractor) { mock in
      when(mock.confirmAuthentication(pin: equal(to: "123456"))).thenDoNothing()
    }

    sut.startAusweisReadFlow()

    verify(issuanceVerificationInteractor).confirmAuthentication(pin: equal(to: "123456"))
    verify(issuanceVerificationInteractor, never()).prepareAuthentication(tokenURL: any())
  }

  func testStartAusweisReadFlow_WhenSetEIDPINFlow_ThenStartsPINChangeFlow() throws {
    let sut = makeSUT(eidFlow: .setEidPin)
    let url = try XCTUnwrap(URL(string: "https://issuer.example/authorize"))
    stub(issuanceVerificationInteractor) { mock in
      when(mock.startChangePinFlow(tokenURL: equal(to: url), transportPin: equal(to: "123456"))).thenDoNothing()
    }

    sut.startAusweisReadFlow()

    verify(issuanceVerificationInteractor).startChangePinFlow(tokenURL: equal(to: url), transportPin: equal(to: "123456"))
  }

  func testOnViewAppeared_WhenCalled_ThenTakesBackTheInteractorDelegate() {
    let sut = makeSUT(eidFlow: .setEidPin)
    clearInvocations(issuanceVerificationInteractor)

    sut.onViewAppeared()

    verify(issuanceVerificationInteractor).setDelegate(any())
  }

  func testOnChangePinCompleted_WhenSucceeded_ThenStopsLoadingAndForwardsToDelegate() async {
    let sut = makeSUT(eidFlow: .setEidPin)
    stub(delegate) { mock in
      when(mock.onChangePinCompleted(success: any())).thenDoNothing()
    }
    sut.setState { $0.copy(isLoading: true) }

    sut.onChangePinCompleted(success: true)
    await runMainActorTasks()

    XCTAssertFalse(sut.viewState.isLoading)
    verify(delegate).onChangePinCompleted(success: equal(to: true))
  }

  func testOnChangePinCompleted_WhenFailed_ThenStaysOnScanAndStartsThePinChangeAgain() async throws {
    let sut = makeSUT(eidFlow: .setEidPin)
    let url = try XCTUnwrap(URL(string: "https://issuer.example/authorize"))
    stub(issuanceVerificationInteractor) { mock in
      when(mock.setPin(any())).thenDoNothing()
      when(mock.startChangePinFlow(tokenURL: any(), transportPin: any())).thenDoNothing()
    }
    sut.pendingCardCode = .transportPin
    sut.setState { $0.copy(isLoading: true) }

    sut.onChangePinCompleted(success: false)
    await runMainActorTasks()

    XCTAssertFalse(sut.viewState.isLoading)
    verifyNoMoreInteractions(delegate)
    verifyNoMoreInteractions(router)

    sut.startAusweisReadFlow()

    verify(issuanceVerificationInteractor).startChangePinFlow(tokenURL: equal(to: url), transportPin: equal(to: "123456"))
    verify(issuanceVerificationInteractor, never()).setPin(any())
  }

  func testOnCANSubmission_WhenCANIsEntered_ThenDelegatesToVerificationInteractor() {
    let sut = makeSUT(eidFlow: .authentication)
    stub(issuanceVerificationInteractor) { mock in
      when(mock.setCAN(equal(to: "123456"))).thenDoNothing()
    }

    sut.enteredCan = "123456"
    sut.onCANSubmission()

    verify(issuanceVerificationInteractor).setCAN(equal(to: "123456"))
    XCTAssertTrue(sut.enteredCan.isEmpty)
  }

  func testStartAusweisReadFlow_WhenSetEIDPINFlowAndCANIsMissing_ThenStartsThePinChangeAgain() throws {
    let sut = makeSUT(eidFlow: .setEidPin)
    let url = try XCTUnwrap(URL(string: "https://issuer.example/authorize"))
    stub(issuanceVerificationInteractor) { mock in
      when(mock.startChangePinFlow(tokenURL: any(), transportPin: any())).thenDoNothing()
    }
    sut.pendingCardCode = .can

    sut.startAusweisReadFlow()

    verify(issuanceVerificationInteractor).startChangePinFlow(tokenURL: equal(to: url), transportPin: equal(to: "123456"))
    verify(issuanceVerificationInteractor, never()).setCAN(any())
  }

  func testOnBadState_ThenStopsLoadingAndTheNextScanStartsThePinChangeAgain() async {
    let sut = makeSUT(eidFlow: .setEidPin)
    sut.pendingCardCode = .transportPin
    sut.setState { $0.copy(isLoading: true) }

    sut.onBadState(error: "BAD_STATE")
    await runMainActorTasks()

    XCTAssertFalse(sut.viewState.isLoading)
    XCTAssertNil(sut.pendingCardCode)
  }

  func testViewHelpAndTips_WhenCalled_ThenShowsHelpSheet() {
    let sut = makeSUT(eidFlow: .authentication)

    sut.viewHelpAndTips()

    XCTAssertTrue(sut.showHelpAndTipsActionSheet)
  }

  func testInvalidPinErrorReceived_WhenSetEIDPINFlow_ThenPushesTransportPinRetryScreen() async {
    let sut = makeSUT(eidFlow: .setEidPin)
    stub(router) { mock in
      when(mock.push(with: any())).thenDoNothing()
    }

    sut.invalidPinErrorReceived(error: IssuanceWorkflowError.invalidPin, cardStatusInfo: nil)
    await runMainActorTasks()

    let config = capturedPinViewConfig()
    XCTAssertEqual(config?.pinScreenType, .transportPinRetryFlow)
    XCTAssertEqual(config?.quickPinSize, 5)
    XCTAssertEqual(config?.initialErrorMessage, .transportPinWrongEntry)
  }

  func testInvalidPinErrorReceived_WhenAuthenticationFlow_ThenPushesInvalidPinErrorScreenThatRetriesOnEidPinRetryScreen() async {
    let sut = makeSUT(eidFlow: .authentication)
    stub(router) { mock in
      when(mock.push(with: any())).thenDoNothing()
    }

    sut.invalidPinErrorReceived(error: IssuanceWorkflowError.invalidPin, cardStatusInfo: nil)
    await runMainActorTasks()

    let captor = ArgumentCaptor<AppRoute>()
    verify(router).push(with: captor.capture())
    guard case .featureCommonModule(.errorView(let config)) = captor.value,
          case .push(.featureIssuanceModule(.pinView(let pinConfig, _, _))) = (config as? UIConfig.InvalidPin)?.primaryActionNavigation else {
      return XCTFail("Expected the invalid PIN error view to push the eID PIN retry screen")
    }
    XCTAssertEqual((pinConfig as? UIConfig.Biometry)?.pinScreenType, .eidPinRetryFlow)
  }

  func testEidPinRetryRoute_WhenPinEntered_ThenReturnsToScanAndSendsThePinOnlyWhenTheScanStarts() async throws {
    let sut = makeSUT(eidFlow: .authentication)
    let returned = expectation(description: "Wait for the scan screen to be shown again")
    stub(issuanceVerificationInteractor) { mock in
      when(mock.confirmAuthentication(pin: any())).thenDoNothing()
    }
    stub(router) { mock in
      when(mock.popTo(with: any())).then { _ in returned.fulfill() }
    }

    guard case .featureIssuanceModule(.pinView(_, let onPinEntered, let verificationInteractor)) = sut.getEidPinRetryRoute() else {
      return XCTFail("Expected a PIN view route")
    }
    XCTAssertNotNil(verificationInteractor)
    onPinEntered?.onEntered("654321")

    await fulfillment(of: [returned], timeout: 1)
    verify(issuanceVerificationInteractor, never()).confirmAuthentication(pin: any())
    XCTAssertEqual(sut.enteredPin, "654321")
    XCTAssertFalse(sut.viewState.isLoading)

    sut.startAusweisReadFlow()

    verify(issuanceVerificationInteractor).confirmAuthentication(pin: equal(to: "654321"))
    verifyNoMoreInteractions(parInteractor)
    XCTAssertTrue(sut.viewState.isLoading)
  }

  func testTransportPinRetryRoute_WhenPinEntered_ThenReturnsToScanAndSendsPinOnlyWhenTheScanStarts() async {
    let sut = makeSUT(eidFlow: .setEidPin)
    let returned = expectation(description: "Wait for the scan screen to be shown again")
    stub(issuanceVerificationInteractor) { mock in
      when(mock.setPin(any())).thenDoNothing()
    }
    stub(router) { mock in
      when(mock.popTo(with: any())).then { route in
        if case .featureIssuanceModule(.issuanceCard) = route { returned.fulfill() }
      }
    }

    guard case .featureIssuanceModule(.pinView(_, let onPinEntered, let verificationInteractor)) = sut.getTransportPinRetryRoute() else {
      return XCTFail("Expected a PIN view route")
    }
    XCTAssertNil(verificationInteractor)
    onPinEntered?.onEntered("54321")

    await fulfillment(of: [returned], timeout: 1)
    verify(issuanceVerificationInteractor, never()).setPin(any())
    XCTAssertFalse(sut.viewState.isLoading)
    XCTAssertEqual(sut.enteredPin, "54321")

    sut.startAusweisReadFlow()

    verify(issuanceVerificationInteractor).setPin(equal(to: "54321"))
    verify(issuanceVerificationInteractor, never()).startChangePinFlow(tokenURL: any(), transportPin: any())
    XCTAssertTrue(sut.viewState.isLoading)
  }

  // MARK: - Cancel

  func testCancelFlow_WhenSetEIDPINFlow_ThenEveryPushedScreenCancelsTheIssuanceToTheOverview() async throws {
    let cancellation = MockIssuanceCancellationInteractor()
    let cancelled = expectation(description: "Wait for the issuance to be abandoned")
    stub(cancellation) { mock in
      when(mock.cancelIssuance(verificationInteractor: any())).then { _ in cancelled.fulfill() }
    }
    let sut = makeSUT(eidFlow: .setEidPin, issuanceCancellationInteractor: cancellation)
    stub(router) { mock in
      when(mock.push(with: any())).thenDoNothing()
      when(mock.isScreenOnBackStack(with: any())).thenReturn(true)
      when(mock.popTo(with: any())).thenDoNothing()
    }

    guard case .featureIssuanceModule(.pinView(_, let transportPinCallbacks, _)) = sut.getTransportPinRetryRoute() else {
      return XCTFail("Expected a PIN view route")
    }
    sut.invalidCANEntered(error: nil, cardStatusInfo: nil)
    await runMainActorTasks()
    let canCallbacks = capturedCANCallbacks()
    let captor = ArgumentCaptor<AppRoute>()
    verify(router).push(with: captor.capture())
    guard case .featureCommonModule(.errorView(let errorConfig)) = captor.value else {
      return XCTFail("Expected the CAN error view")
    }
    XCTAssertNotNil(canCallbacks?.onCancelFlow)
    XCTAssertNotNil((errorConfig as? UIConfig.InvalidPin)?.onCancelFlow)

    try XCTUnwrap(transportPinCallbacks?.onCancelFlow)()
    await fulfillment(of: [cancelled], timeout: 1)

    let popCaptor = ArgumentCaptor<AppRoute>()
    verify(router).popTo(with: popCaptor.capture())
    guard case .featureDashboardModule(.dashboard) = popCaptor.value else {
      return XCTFail("Expected the overview to be popped to")
    }
  }

  func testStopIssuanceFlow_WhenPinBlocked_ThenAbandonsIssuanceAndShowsTheAusweisAppScreen() async throws {
    let cancellation = MockIssuanceCancellationInteractor()
    let cancelled = expectation(description: "Wait for the issuance to be abandoned")
    stub(cancellation) { mock in
      when(mock.cancelIssuance(verificationInteractor: any())).then { _ in cancelled.fulfill() }
    }
    let sut = makeSUT(eidFlow: .setEidPin, issuanceCancellationInteractor: cancellation)
    let pushed = expectation(description: "Wait for the blocked PIN screen")
    stub(router) { mock in
      when(mock.push(with: any())).then { _ in pushed.fulfill() }
    }
    sut.setState { $0.copy(isLoading: true) }

    sut.stopIssuanceFlow(with: IssuanceWorkflowError.pinBlocked)
    await fulfillment(of: [pushed, cancelled], timeout: 1)

    XCTAssertFalse(sut.viewState.isLoading)
    XCTAssertFalse(sut.isErrorPopupVisible)
    let blocked = try capturedPinBlockedConfig()
    XCTAssertEqual(blocked.title, .eidSetupPukRedirectToAusweisAppTitle)
    XCTAssertEqual(blocked.message, .eidSetupPukRedirectToAusweisAppParagraph)
    XCTAssertEqual(blocked.banner, .eidSetupPukRedirectToAusweisAppBanner)
    XCTAssertEqual(blocked.primaryButtonTitle, .eidSetupPukRedirectToAusweisAppPrimButton)
    XCTAssertEqual(blocked.secondaryButtonTitle, .eidSetupPukRedirectToAusweisAppSecButton)
    XCTAssertEqual(blocked.primaryAction, .openAusweisApp)
  }

  func testStopIssuanceFlow_WhenStoppedAgainAfterPinBlocked_ThenKeepsTheAusweisAppScreen() async throws {
    let sut = makeSUT(eidFlow: .authentication)
    let pushed = expectation(description: "Wait for the blocked PIN screen")
    stub(router) { mock in
      when(mock.push(with: any())).then { _ in pushed.fulfill() }
      when(mock.isScreenOnBackStack(with: any())).thenReturn(true)
      when(mock.popTo(with: any())).thenDoNothing()
    }
    sut.stopIssuanceFlow(with: IssuanceWorkflowError.pinBlocked)
    sut.stopIssuanceFlow(with: IssuanceWorkflowError.userCancelled)
    await fulfillment(of: [pushed], timeout: 1)

    _ = try capturedPinBlockedConfig()
    verify(router, never()).popTo(with: any())
  }

  func testPinBlockedScreen_WhenClosed_ThenGoesToTheOverview() async throws {
    let sut = makeSUT(eidFlow: .setEidPin)
    let pushed = expectation(description: "Wait for the blocked PIN screen")
    stub(router) { mock in
      when(mock.push(with: any())).then { _ in pushed.fulfill() }
      when(mock.isScreenOnBackStack(with: any())).thenReturn(true)
      when(mock.popTo(with: any())).thenDoNothing()
    }
    sut.stopIssuanceFlow(with: IssuanceWorkflowError.pinBlocked)
    await fulfillment(of: [pushed], timeout: 1)

    try XCTUnwrap(capturedPinBlockedConfig().onClose)()

    let popCaptor = ArgumentCaptor<AppRoute>()
    verify(router).popTo(with: popCaptor.capture())
    guard case .featureDashboardModule(.dashboard) = popCaptor.value else {
      return XCTFail("Expected the overview to be popped to")
    }
  }

  func testPinBlockedScreen_WhenStartedAgain_ThenRestartsTheIssuance() async throws {
    let sut = makeSUT(eidFlow: .setEidPin)
    let pushed = expectation(description: "Wait for the blocked PIN screen")
    stub(router) { mock in
      when(mock.push(with: any())).then { _ in pushed.fulfill() }
      when(mock.isScreenOnBackStack(with: any())).thenReturn(true)
      when(mock.popTo(with: any())).thenDoNothing()
    }
    sut.stopIssuanceFlow(with: IssuanceWorkflowError.pinBlocked)
    await fulfillment(of: [pushed], timeout: 1)

    try XCTUnwrap(capturedPinBlockedConfig().onSecondary)()

    let popCaptor = ArgumentCaptor<AppRoute>()
    verify(router).popTo(with: popCaptor.capture())
    guard case .featureIssuanceModule(.issuanceOnboardingCardView) = popCaptor.value else {
      return XCTFail("Expected the issuance to start again from its first question")
    }
  }

  func testPinBlockedOnPinScreen_WhenAuthenticationFlow_ThenReturnsToScanAndShowsTheAusweisAppScreen() async throws {
    let sut = makeSUT(eidFlow: .authentication)
    stub(router) { mock in
      when(mock.push(with: any())).thenDoNothing()
      when(mock.popTo(with: any())).thenDoNothing()
    }
    sut.invalidCANEntered(error: nil, cardStatusInfo: nil)
    await runMainActorTasks()
    let onFlowStopped = try XCTUnwrap(capturedCANCallbacks()?.onFlowStopped)

    onFlowStopped(IssuanceWorkflowError.pinBlocked)
    await runMainActorTasks()

    let popCaptor = ArgumentCaptor<AppRoute>()
    verify(router).popTo(with: popCaptor.capture())
    guard case .featureIssuanceModule(.issuanceCard) = popCaptor.value else {
      return XCTFail("Expected the scan screen to be popped to")
    }
    let blocked = try capturedPinBlockedConfig()
    XCTAssertEqual(blocked.title, .pidPukRedirectToAusweisAppTitle)
    XCTAssertEqual(blocked.message, .pidPukRedirectToAusweisAppParagraph)
    XCTAssertEqual(blocked.banner, .pidPukRedirectToAusweisAppBanner)
    XCTAssertEqual(blocked.secondaryButtonTitle, .pidPukRedirectToAusweisAppSecButton)
    XCTAssertFalse(sut.isErrorPopupVisible)
  }

  func testPinScreenFlowStopped_WhenNotBlocked_ThenStaysOnThePinScreen() async throws {
    let sut = makeSUT(eidFlow: .authentication)
    stub(router) { mock in
      when(mock.push(with: any())).thenDoNothing()
    }
    sut.invalidCANEntered(error: nil, cardStatusInfo: nil)
    await runMainActorTasks()
    let onFlowStopped = try XCTUnwrap(capturedCANCallbacks()?.onFlowStopped)

    onFlowStopped(IssuanceWorkflowError.internalError)
    await runMainActorTasks()

    XCTAssertFalse(sut.isErrorPopupVisible)
    verify(router, never()).popTo(with: any())
  }

  func testCancelFlow_WhenAuthenticationFlow_ThenPushedScreensCancelToTheOverview() async throws {
    let cancellation = MockIssuanceCancellationInteractor()
    let cancelled = expectation(description: "Wait for the issuance to be abandoned")
    stub(cancellation) { mock in
      when(mock.cancelIssuance(verificationInteractor: any())).then { _ in cancelled.fulfill() }
    }
    let sut = makeSUT(eidFlow: .authentication, issuanceCancellationInteractor: cancellation)
    stub(router) { mock in
      when(mock.push(with: any())).thenDoNothing()
      when(mock.isScreenOnBackStack(with: any())).thenReturn(true)
      when(mock.popTo(with: any())).thenDoNothing()
    }
    sut.invalidPinErrorReceived(error: nil, cardStatusInfo: nil)
    await runMainActorTasks()
    let captor = ArgumentCaptor<AppRoute>()
    verify(router).push(with: captor.capture())
    guard case .featureCommonModule(.errorView(let config)) = captor.value else {
      return XCTFail("Expected the wrong PIN screen")
    }

    try XCTUnwrap((config as? UIConfig.InvalidPin)?.onCancelFlow)()
    await fulfillment(of: [cancelled], timeout: 1)

    let popCaptor = ArgumentCaptor<AppRoute>()
    verify(router).popTo(with: popCaptor.capture())
    guard case .featureDashboardModule(.dashboard) = popCaptor.value else {
      return XCTFail("Expected the overview to be popped to")
    }
  }

  func testCancelFlow_WhenAuthenticationFlowAsksForTheCAN_ThenWrongTwiceScreenCancelsToTheOverview() async throws {
    let cancellation = MockIssuanceCancellationInteractor()
    let cancelled = expectation(description: "Wait for the issuance to be abandoned")
    stub(cancellation) { mock in
      when(mock.cancelIssuance(verificationInteractor: any())).then { _ in cancelled.fulfill() }
    }
    let sut = makeSUT(eidFlow: .authentication, issuanceCancellationInteractor: cancellation)
    stub(router) { mock in
      when(mock.push(with: any())).thenDoNothing()
      when(mock.isScreenOnBackStack(with: any())).thenReturn(false)
    }
    sut.invalidCANEntered(error: nil, cardStatusInfo: nil)
    await runMainActorTasks()
    let captor = ArgumentCaptor<AppRoute>()
    verify(router).push(with: captor.capture())
    guard case .featureCommonModule(.errorView(let config)) = captor.value,
          let invalidPin = config as? UIConfig.InvalidPin,
          invalidPin.title == .cardPinEnteredWrongTwice else {
      return XCTFail("Expected the PIN entered wrong twice screen")
    }

    try XCTUnwrap(invalidPin.onCancelFlow)()
    await fulfillment(of: [cancelled], timeout: 1)

    // First onboarding: the overview is not on the stack yet, so it is pushed.
    verify(router, times(2)).push(with: captor.capture())
    guard case .featureDashboardModule(.dashboard) = captor.allValues.last else {
      return XCTFail("Expected the overview to be shown")
    }
  }

  // MARK: - After the CAN

  func testInvalidCANEntered_WhenSetEIDPINFlow_ThenCANScreenHandsTheCANBack() async {
    let sut = makeSUT(eidFlow: .setEidPin)
    stub(router) { mock in
      when(mock.push(with: any())).thenDoNothing()
    }

    sut.invalidCANEntered(error: nil, cardStatusInfo: nil)
    await runMainActorTasks()

    XCTAssertNotNil(capturedCANCallbacks()?.onCanEntered)
  }

  func testInvalidCANEntered_WhenAuthenticationFlow_ThenCANScreenHandsTheCANBack() async {
    let sut = makeSUT(eidFlow: .authentication)
    stub(router) { mock in
      when(mock.push(with: any())).thenDoNothing()
    }

    sut.invalidCANEntered(error: nil, cardStatusInfo: nil)
    await runMainActorTasks()

    XCTAssertNotNil(capturedCANCallbacks()?.onCanEntered)
  }

  func testCANEntered_WhenAuthenticationFlow_ThenReturnsToScanAndSendsTheCANOnlyWhenTheScanStarts() async throws {
    let sut = makeSUT(eidFlow: .authentication)
    stub(router) { mock in
      when(mock.push(with: any())).thenDoNothing()
    }
    sut.invalidCANEntered(error: nil, cardStatusInfo: nil)
    await runMainActorTasks()
    let onCanEntered = try XCTUnwrap(capturedCANCallbacks()?.onCanEntered)

    let returned = expectation(description: "Wait for the scan screen")
    stub(router) { mock in
      when(mock.popTo(with: any())).then { _ in returned.fulfill() }
    }
    stub(issuanceVerificationInteractor) { mock in
      when(mock.setCAN(any())).thenDoNothing()
    }

    onCanEntered("123456")
    await fulfillment(of: [returned], timeout: 1)
    verify(issuanceVerificationInteractor, never()).setCAN(any())
    XCTAssertFalse(sut.viewState.isLoading)

    sut.startAusweisReadFlow()

    verify(issuanceVerificationInteractor).setCAN(equal(to: "123456"))
    verify(issuanceVerificationInteractor, never()).confirmAuthentication(pin: any())
    XCTAssertTrue(sut.viewState.isLoading)
  }

  func testCanEnteredCorrectly_WhenAuthenticationFlow_ThenShowsCanCorrectTheLastTryWarningAndACardPinSentOnlyWhenTheScanStarts() async throws {
    let sut = makeSUT(eidFlow: .authentication)
    sut.setState { $0.copy(isLoading: true) }

    let lastTry = try await showLastTryAfterCanCorrect(sut)
    XCTAssertFalse(sut.viewState.isLoading)
    XCTAssertEqual(lastTry.title, .pidCardPinLastRetryIntroTitle)
    XCTAssertEqual(lastTry.paragraph, .pidCardPinLastRetryIntroParagraph)
    XCTAssertEqual(lastTry.primaryButtonTitle, .pidCardPinLastRetryIntroPrimButton)
    XCTAssertEqual(lastTry.secondaryButtonTitle, .pidCardPinLastRetryIntroSecButton)
    XCTAssertEqual(lastTry.illustrationLayout, .fixed(width: 214, height: 154))

    lastTry.onPrimary()

    let pinCaptor = ArgumentCaptor<AppRoute>()
    verify(router, times(3)).push(with: pinCaptor.capture())
    guard case .featureIssuanceModule(.pinView(let pinConfig, let onPinEntered, _)) = pinCaptor.allValues.last else {
      return XCTFail("Expected the card PIN screen after the last try warning")
    }
    XCTAssertEqual((pinConfig as? UIConfig.Biometry)?.pinScreenType, .eidPinAfterCanFlow)
    XCTAssertEqual((pinConfig as? UIConfig.Biometry)?.quickPinSize, 6)

    let returned = expectation(description: "Wait for the scan screen")
    stub(router) { mock in
      when(mock.popTo(with: any())).then { _ in returned.fulfill() }
    }
    stub(issuanceVerificationInteractor) { mock in
      when(mock.confirmAuthentication(pin: any())).thenDoNothing()
    }
    try XCTUnwrap(onPinEntered).onEntered("112233")
    await fulfillment(of: [returned], timeout: 1)
    verify(issuanceVerificationInteractor, never()).confirmAuthentication(pin: any())

    sut.startAusweisReadFlow()

    verify(issuanceVerificationInteractor).confirmAuthentication(pin: equal(to: "112233"))
  }

  func testLastTryWarning_WhenClosed_ThenCancelsTheIssuanceToTheOverview() async throws {
    let cancellation = MockIssuanceCancellationInteractor()
    let cancelled = expectation(description: "Wait for the issuance to be cancelled")
    stub(cancellation) { mock in
      when(mock.cancelIssuance(verificationInteractor: any())).then { _ in cancelled.fulfill() }
    }
    let sut = makeSUT(eidFlow: .authentication, issuanceCancellationInteractor: cancellation)
    let lastTry = try await showLastTryAfterCanCorrect(sut)
    let returned = expectation(description: "Wait for the overview")
    stub(router) { mock in
      when(mock.isScreenOnBackStack(with: any())).thenReturn(true)
      when(mock.popTo(with: any())).then { _ in returned.fulfill() }
    }

    lastTry.onClose()

    await fulfillment(of: [cancelled, returned], timeout: 1)
    let popCaptor = ArgumentCaptor<AppRoute>()
    verify(router).popTo(with: popCaptor.capture())
    guard case .featureDashboardModule(.dashboard) = popCaptor.value else {
      return XCTFail("Expected the overview to be popped to")
    }
  }

  func testLastTryWarning_WhenSetCardPinIsChosen_ThenOpensTheTransportPinInstructions() async throws {
    let sut = makeSUT(eidFlow: .authentication)
    let lastTry = try await showLastTryAfterCanCorrect(sut)
    guard case .cardPin(let onSetCardPin) = lastTry.infoSheet else {
      return XCTFail("Expected the card PIN explanation")
    }
    let pushed = expectation(description: "Wait for the transport PIN instructions")
    stub(router) { mock in
      when(mock.push(with: any())).then { route in
        if case .featureIssuanceModule(.setEidTransportPinInstructionsView) = route { pushed.fulfill() }
      }
    }
    stub(issuanceVerificationInteractor) { mock in
      when(mock.authenticationTokenURL.get).thenReturn(URL(string: "https://issuer.example/token"))
      when(mock.stop()).thenDoNothing()
    }

    onSetCardPin()

    await fulfillment(of: [pushed], timeout: 1)
    verify(issuanceVerificationInteractor).stop()
  }

  func testCANEntered_WhenSetEIDPINFlow_ThenReturnsToScanAndSendsTheCANOnlyWhenTheScanStarts() async throws {
    let sut = makeSUT(eidFlow: .setEidPin)
    stub(router) { mock in
      when(mock.push(with: any())).thenDoNothing()
    }
    sut.invalidCANEntered(error: nil, cardStatusInfo: nil)
    await runMainActorTasks()
    let onCanEntered = try XCTUnwrap(capturedCANCallbacks()?.onCanEntered)

    let returned = expectation(description: "Wait for the scan screen")
    stub(router) { mock in
      when(mock.popTo(with: any())).then { _ in returned.fulfill() }
    }
    stub(issuanceVerificationInteractor) { mock in
      when(mock.setCAN(any())).thenDoNothing()
    }

    onCanEntered("123456")
    await fulfillment(of: [returned], timeout: 1)

    let popCaptor = ArgumentCaptor<AppRoute>()
    verify(router).popTo(with: popCaptor.capture())
    guard case .featureIssuanceModule(.issuanceCard) = popCaptor.value else {
      return XCTFail("Expected to return to the scan screen")
    }
    verify(issuanceVerificationInteractor, never()).setCAN(any())

    sut.startAusweisReadFlow()

    verify(issuanceVerificationInteractor).setCAN(equal(to: "123456"))
    verify(issuanceVerificationInteractor, never()).startChangePinFlow(tokenURL: any(), transportPin: any())
    XCTAssertTrue(sut.viewState.isLoading)
  }

  func testCanEnteredCorrectly_WhenSetEIDPINFlow_ThenWarnsOfTheLastTryAndThenAsksForTheTransportPin() async throws {
    let sut = makeSUT(eidFlow: .setEidPin)
    let pushed = expectation(description: "Wait for the last try warning")
    pushed.assertForOverFulfill = false
    stub(router) { mock in
      when(mock.popTo(with: any())).thenDoNothing()
      when(mock.push(with: any())).then { _ in pushed.fulfill() }
    }

    sut.canEnteredCorrectly()
    await fulfillment(of: [pushed], timeout: 1)

    let popCaptor = ArgumentCaptor<AppRoute>()
    verify(router).popTo(with: popCaptor.capture())
    guard case .featureIssuanceModule(.issuanceCard) = popCaptor.value else {
      return XCTFail("Expected to return to the scan screen before the last try warning")
    }
    let lastTry = try capturedLastTryConfig()
    XCTAssertEqual(lastTry.title, .eidSetupOneTimeLastRetryIntroTitle)
    XCTAssertEqual(lastTry.paragraph, .eidSetupOneTimeLastRetryIntroParagraph)
    XCTAssertEqual(lastTry.primaryButtonTitle, .eidSetupOneTimeLastRetryIntroPrimButton)
    XCTAssertEqual(lastTry.secondaryButtonTitle, .eidSetupOneTimeLastRetryIntroSecButton)
    XCTAssertEqual(lastTry.illustrationAccessibilityLabel, .eidSetupOneTimeLastRetryIntroImageA11y)
    guard case .transportPin = lastTry.infoSheet else {
      return XCTFail("Expected the transport PIN explanation")
    }

    lastTry.onPrimary()

    let captor = ArgumentCaptor<AppRoute>()
    verify(router, times(2)).push(with: captor.capture())
    guard case .featureIssuanceModule(.pinView(let route, _, _)) = captor.allValues.last else {
      return XCTFail("Expected the transport PIN entry after the last try warning")
    }
    let config = route as? UIConfig.Biometry
    XCTAssertEqual(config?.pinScreenType, .transportPinRetryFlow)
    XCTAssertEqual(config?.quickPinSize, 5)
    XCTAssertNil(config?.initialErrorMessage)
  }

  func testLastTryWarning_WhenSetEIDPINFlowAndClosed_ThenCancelsTheIssuanceToTheOverview() async throws {
    let cancellation = MockIssuanceCancellationInteractor()
    let cancelled = expectation(description: "Wait for the issuance to be abandoned")
    stub(cancellation) { mock in
      when(mock.cancelIssuance(verificationInteractor: any())).then { _ in cancelled.fulfill() }
    }
    let sut = makeSUT(eidFlow: .setEidPin, issuanceCancellationInteractor: cancellation)
    let pushed = expectation(description: "Wait for the last try warning")
    stub(router) { mock in
      when(mock.popTo(with: any())).thenDoNothing()
      when(mock.isScreenOnBackStack(with: any())).thenReturn(true)
      when(mock.push(with: any())).then { _ in pushed.fulfill() }
    }
    sut.canEnteredCorrectly()
    await fulfillment(of: [pushed], timeout: 1)

    try capturedLastTryConfig().onClose()
    await fulfillment(of: [cancelled], timeout: 1)

    let popCaptor = ArgumentCaptor<AppRoute>()
    verify(router, times(2)).popTo(with: popCaptor.capture())
    guard case .featureDashboardModule(.dashboard) = popCaptor.allValues.last else {
      return XCTFail("Expected the overview to be popped to")
    }
  }

  func testInvalidCANEntered_WhenSetEIDPINFlowAndCANWasWrong_ThenAsksForTheCANAgainWithError() async {
    await assertWrongCANAsksForTheCANAgain(eidFlow: .setEidPin)
  }

  func testInvalidCANEntered_WhenAuthenticationFlowAndCANWasWrong_ThenAsksForTheCANAgainWithError() async {
    await assertWrongCANAsksForTheCANAgain(eidFlow: .authentication)
  }

  private func assertWrongCANAsksForTheCANAgain(eidFlow: EidFlowType) async {
    let sut = makeSUT(eidFlow: eidFlow)
    let pushed = expectation(description: "Wait for the CAN screen")
    stub(router) { mock in
      when(mock.push(with: any())).then { _ in pushed.fulfill() }
    }
    sut.setState { $0.copy(isLoading: true) }

    sut.invalidCANEntered(error: IssuanceWorkflowError.invalidCAN, cardStatusInfo: nil)
    await fulfillment(of: [pushed], timeout: 1)

    let config = capturedPinViewConfig()
    XCTAssertEqual(config?.pinScreenType, .eidCanFlow)
    XCTAssertEqual(config?.initialErrorMessage, .issuanceErrorWrongCan)
    XCTAssertFalse(sut.viewState.isLoading)
  }

  func testInvalidCANEntered_WhenTheCardAsksForTheCAN_ThenForgetsTheEnteredPinInBothFlows() async {
    for eidFlow: EidFlowType in [.authentication, .setEidPin] {
      let sut = makeSUT(eidFlow: eidFlow)
      stub(router) { mock in
        when(mock.push(with: any())).thenDoNothing()
      }
      XCTAssertEqual(sut.enteredPin, "123456")

      sut.invalidCANEntered(error: nil, cardStatusInfo: nil)
      await runMainActorTasks()

      XCTAssertEqual(sut.enteredPin, "", "\(eidFlow)")
      XCTAssertEqual(sut.viewState.eidPin, "", "\(eidFlow)")
    }
  }

  func testStartAusweisReadFlow_WhenTheCANWasAskedForButNotEntered_ThenAsksForTheCANInsteadOfScanning() async {
    for eidFlow: EidFlowType in [.authentication, .setEidPin] {
      router = MockRouterHost()
      let sut = makeSUT(eidFlow: eidFlow)
      stub(router) { mock in
        when(mock.push(with: any())).thenDoNothing()
      }
      sut.invalidCANEntered(error: nil, cardStatusInfo: nil)
      await runMainActorTasks()

      sut.startAusweisReadFlow()

      let captor = ArgumentCaptor<AppRoute>()
      verify(router, times(2)).push(with: captor.capture())
      guard case .featureIssuanceModule(.pinView(let config, _, _)) = captor.allValues.last else {
        return XCTFail("Expected the CAN screen in \(eidFlow)")
      }
      XCTAssertEqual((config as? UIConfig.Biometry)?.pinScreenType, .eidCanFlow)
      XCTAssertFalse(sut.viewState.isLoading)
    }
    verify(issuanceVerificationInteractor, never()).confirmAuthentication(pin: any())
    verify(issuanceVerificationInteractor, never()).startChangePinFlow(tokenURL: any(), transportPin: any())
  }

  func testStartAusweisReadFlow_WhenTheCANWasCorrectButNoPinWasEnteredAgain_ThenAsksForThePinInsteadOfScanning() async {
    let expectedScreens: [(EidFlowType, PINScreenType)] = [
      (.authentication, .eidPinAfterCanFlow),
      (.setEidPin, .transportPinRetryFlow)
    ]
    for (eidFlow, pinScreenType) in expectedScreens {
      router = MockRouterHost()
      let sut = makeSUT(eidFlow: eidFlow)
      stub(router) { mock in
        when(mock.push(with: any())).thenDoNothing()
        when(mock.popTo(with: any())).thenDoNothing()
      }
      sut.invalidCANEntered(error: nil, cardStatusInfo: nil)
      sut.canEnteredCorrectly()
      await runMainActorTasks()

      sut.startAusweisReadFlow()

      let captor = ArgumentCaptor<AppRoute>()
      verify(router, atLeastOnce()).push(with: captor.capture())
      guard case .featureIssuanceModule(.pinView(let config, _, _)) = captor.allValues.last else {
        return XCTFail("Expected the PIN screen in \(eidFlow)")
      }
      XCTAssertEqual((config as? UIConfig.Biometry)?.pinScreenType, pinScreenType)
      XCTAssertFalse(sut.viewState.isLoading)
    }
    verify(issuanceVerificationInteractor, never()).confirmAuthentication(pin: any())
    verify(issuanceVerificationInteractor, never()).setPin(any())
    verify(issuanceVerificationInteractor, never()).startChangePinFlow(tokenURL: any(), transportPin: any())
  }

  func testDidSuccess_WhenOffline_ThenShowsNoInternetDialogAndRetriesTheFinishAuthorization() async {
    let requested = expectation(description: "finish authorization requested twice")
    requested.expectedFulfillmentCount = 2
    let sut = makeSUT(eidFlow: .authentication)
    stub(interactor) { mock in
      when(mock.executeFinishAuthorizationRequest(equal(to: "https://issuer.example/redirect"))).then { _ in
        requested.fulfill()
        throw NetworkError.noInternet
      }
    }

    sut.didSuccess(result: "https://issuer.example/redirect")
    await waitUntil { sut.noInternetDialog.isPresented }
    XCTAssertTrue(sut.noInternetDialog.isPresented)

    sut.noInternetDialog.retry()
    await fulfillment(of: [requested], timeout: 5)
  }

  func testDidSuccess_WhenOfflineAndCancelTapped_ThenAbandonsIssuance() async {
    let sut = makeSUT(eidFlow: .authentication)
    stub(interactor) { mock in
      when(mock.executeFinishAuthorizationRequest(any())).thenThrow(NetworkError.noInternet)
    }
    stub(router) { mock in
      when(mock.isScreenOnBackStack(with: any())).thenReturn(false)
      when(mock.popTo(with: any())).thenDoNothing()
    }

    sut.didSuccess(result: "https://issuer.example/redirect")
    await waitUntil { sut.noInternetDialog.isPresented }
    sut.noInternetDialog.cancel()

    let captor = ArgumentCaptor<AppRoute>()
    verify(router).popTo(with: captor.capture())
    XCTAssertEqual(captor.value?.info.key, AppRoute.featureIssuanceModule(.issuanceAddDocument(config: NoConfig())).info.key)
  }

  func testDidSuccess_WhenTimedOut_ThenShowsTimeoutDialogAndAbandonsIssuanceOnDismiss() async {
    let sut = makeSUT(eidFlow: .authentication)
    stub(interactor) { mock in
      when(mock.executeFinishAuthorizationRequest(any())).thenThrow(NetworkError.internetFailure(URLError(.timedOut)))
    }
    stub(router) { mock in
      when(mock.isScreenOnBackStack(with: any())).thenReturn(false)
      when(mock.popTo(with: any())).thenDoNothing()
    }

    sut.didSuccess(result: "https://issuer.example/redirect")
    await waitUntil { sut.isErrorPopupVisible }

    XCTAssertFalse(sut.viewState.isLoading)
    XCTAssertFalse(sut.noInternetDialog.isPresented)
    XCTAssertEqual(sut.errorPopupViewModel.title, LocalizableStringKey.globalTimeoutSlowInternetErrorTitle.toString)

    sut.errorPopupViewModel.onConfirm()

    XCTAssertFalse(sut.isErrorPopupVisible)
    let captor = ArgumentCaptor<AppRoute>()
    verify(router).popTo(with: captor.capture())
    XCTAssertEqual(captor.value?.info.key, AppRoute.featureIssuanceModule(.issuanceAddDocument(config: NoConfig())).info.key)
  }

  func testDidSuccess_WhenWalletPinSetupInstructionsClosed_ThenReturnsToOverview() async {
    let sut = makeSUT(eidFlow: .authentication)
    let pushed = expectation(description: "PID preview pushed")
    stub(interactor) { mock in
      when(mock.executeFinishAuthorizationRequest(any())).thenReturn(
        FinishAuthorizationResponse(nonce: "nonce", code: "code", state: nil, location: "https://issuer.example/redirect")
      )
    }
    stub(issuanceVerificationInteractor) { mock in
      when(mock.stop()).thenDoNothing()
    }
    stub(router) { mock in
      when(mock.push(with: any())).then { _ in pushed.fulfill() }
      when(mock.isScreenOnBackStack(with: any())).thenReturn(true)
      when(mock.popTo(with: any())).thenDoNothing()
    }

    sut.didSuccess(result: "https://issuer.example/redirect")
    await fulfillment(of: [pushed], timeout: 1)

    let captor = ArgumentCaptor<AppRoute>()
    verify(router).push(with: captor.capture())
    guard case .featureIssuanceCardModule(.issuancePidPreviewView(let previewConfig)) = captor.value,
          case .featureIssuanceModule(.walletPinSetupInstructionView(let config)) = (previewConfig as? UIConfig.IssuancePidPreviewViewConfig)?.primaryRoute,
          let instructionsConfig = config as? UIConfig.InstructionsViewConfig else {
      return XCTFail("Expected the PID preview to lead to the wallet PIN setup instructions")
    }

    instructionsConfig.onClose?()

    let popCaptor = ArgumentCaptor<AppRoute>()
    verify(router).popTo(with: popCaptor.capture())
    XCTAssertEqual(popCaptor.value?.info.key, AppRoute.featureDashboardModule(.dashboard).info.key)
  }

  func testTcTokenExpired_WhenOffline_ThenShowsNoInternetDialogInsteadOfErrorPopup() async {
    let sut = makeSUT(eidFlow: .authentication)
    stub(parInteractor) { mock in
      when(mock.removePendingDocs(of: any())).thenDoNothing()
      when(mock.issuePAR()).thenThrow(NetworkError.noInternet)
    }

    sut.tcTokenExpired()
    await waitUntil { sut.isErrorPopupVisible }
    XCTAssertTrue(sut.isErrorPopupVisible)
    sut.errorPopupViewModel.primaryAction?()
    await waitUntil { sut.noInternetDialog.isPresented }
    
    XCTAssertTrue(sut.noInternetDialog.isPresented)
    XCTAssertFalse(sut.isErrorPopupVisible)
  }

  /// The SDK callbacks navigate from a main-actor task; this lets it run.
  private func runMainActorTasks() async {
    for _ in 0..<5 {
      await Task.yield()
    }
  }

  private func waitUntil(_ condition: () -> Bool) async {
    for _ in 0..<200 where !condition() {
      try? await Task.sleep(for: .milliseconds(10))
    }
  }

  private func capturedPinViewConfig() -> UIConfig.Biometry? {
    let captor = ArgumentCaptor<AppRoute>()
    verify(router).push(with: captor.capture())
    guard case .featureIssuanceModule(.pinView(let config, _, _)) = captor.value else {
      return nil
    }
    return config as? UIConfig.Biometry
  }

  private func capturedLastTryConfig() throws -> LastTryPinUiConfig {
    let captor = ArgumentCaptor<AppRoute>()
    verify(router, atLeastOnce()).push(with: captor.capture())
    guard case .featureCommonModule(.lastTryPin(let config)) = captor.allValues.last else {
      XCTFail("Expected the last try warning")
      return try XCTUnwrap(nil as LastTryPinUiConfig?)
    }
    return try XCTUnwrap(config as? LastTryPinUiConfig)
  }

  private func capturedPinBlockedConfig() throws -> IllustratedNoticeUiConfig {
    let captor = ArgumentCaptor<AppRoute>()
    verify(router, atLeastOnce()).push(with: captor.capture())
    guard case .featureCommonModule(.illustratedNoticeView(let config)) = captor.allValues.last else {
      XCTFail("Expected the blocked PIN screen")
      return try XCTUnwrap(nil as IllustratedNoticeUiConfig?)
    }
    return try XCTUnwrap(config as? IllustratedNoticeUiConfig)
  }

  private struct UnexpectedRoute: Error {}

  private func showLastTryAfterCanCorrect(_ sut: IssuanceCardViewModel<MockRouterHost>) async throws -> LastTryPinUiConfig {
    let pushed = expectation(description: "Wait for the CAN correct screen")
    pushed.assertForOverFulfill = false
    stub(router) { mock in
      when(mock.push(with: any())).then { _ in pushed.fulfill() }
    }
    sut.canEnteredCorrectly()
    await fulfillment(of: [pushed], timeout: 1)

    let captor = ArgumentCaptor<AppRoute>()
    verify(router, atLeastOnce()).push(with: captor.capture())
    guard case .featureIssuanceCardModule(.issuanceSuccessView(let successConfig, let callback)) = captor.allValues.first,
          (successConfig as? UIConfig.Success)?.viewType == .canCorrect else {
      XCTFail("Expected the CAN correct screen")
      throw UnexpectedRoute()
    }
    try XCTUnwrap(callback)()
    verify(router, atLeastOnce()).push(with: captor.capture())
    guard case .featureCommonModule(.lastTryPin(let config)) = captor.allValues.last,
          let lastTry = config as? LastTryPinUiConfig else {
      XCTFail("Expected the last try warning after the CAN correct screen")
      throw UnexpectedRoute()
    }
    return lastTry
  }

  /// The CAN screen is reached through the "PIN entered wrong twice" error view's primary action.
  private func capturedCANCallbacks() -> PinCallbackWrapper? {
    let captor = ArgumentCaptor<AppRoute>()
    verify(router).push(with: captor.capture())
    guard case .featureCommonModule(.errorView(let config)) = captor.value,
          case .push(.featureIssuanceModule(.pinView(let pinConfig, let onPinEntered, _))) =
            (config as? UIConfig.InvalidPin)?.primaryActionNavigation,
          (pinConfig as? UIConfig.Biometry)?.pinScreenType == .eidCanFlow else {
      return nil
    }
    return onPinEntered
  }

  // MARK: - Expired PAR

  func testTcTokenExpired_ThenAsksWhetherToStartAgain() async {
    let sut = makeSUT(eidFlow: .authentication)

    sut.tcTokenExpired()
    await waitUntil { sut.isErrorPopupVisible }

    XCTAssertTrue(sut.isErrorPopupVisible)
    XCTAssertEqual(
      sut.errorPopupViewModel.title,
      LocalizableStringKey.pidIssuanceTimeoutParRequestExpiredTitle.toString
    )
    XCTAssertEqual(
      sut.errorPopupViewModel.detail,
      LocalizableStringKey.pidIssuanceTimeoutParRequestExpiredParagraph.toString
    )
    XCTAssertEqual(
      sut.errorPopupViewModel.primaryButtontitle,
      LocalizableStringKey.pidIssuanceTimeoutParRequestExpiredPrimButton.toString
    )
    XCTAssertEqual(
      sut.errorPopupViewModel.secondaryButtontitle,
      LocalizableStringKey.pidIssuanceTimeoutParRequestExpiredSecButton.toString
    )
    verifyNoMoreInteractions(parInteractor)
  }

  func testTcTokenExpired_WhenCancelled_ThenUnwindsToTheStartScreen() async {
    let sut = makeSUT(eidFlow: .authentication)
    // The PID is re-added from the overview: add-document is not on the stack, the overview is.
    stub(router) { mock in
      when(mock.isScreenOnBackStack(with: any())).then { route in
        if case .featureDashboardModule(.dashboard) = route { return true }
        return false
      }
      when(mock.popTo(with: any())).thenDoNothing()
    }
    sut.tcTokenExpired()
    await waitUntil { sut.isErrorPopupVisible }

    sut.errorPopupViewModel.onCancel()

    XCTAssertFalse(sut.isErrorPopupVisible)
    verify(router).popTo(with: equal(to: .featureDashboardModule(.dashboard)))
    verifyNoMoreInteractions(parInteractor)
  }

  func testTcTokenExpired_WhenStartAgain_ThenRequestsFreshPAR() async {
    let sut = makeSUT(eidFlow: .authentication)
    stub(parInteractor) { mock in
      when(mock.removePendingDocs(of: any())).thenDoNothing()
      when(mock.issuePAR()).thenThrow(NetworkError.httpError(code: 504, data: nil, headers: nil))
    }
    sut.tcTokenExpired()
    await waitUntil { sut.isErrorPopupVisible }

    // "Start again" hides the popup and kicks off the restart; the fresh PAR request's failure shows it again.
    // The title can't be the signal: the expired-PAR and timeout dialogs share the same title text.
    sut.errorPopupViewModel.onConfirm()
    XCTAssertFalse(sut.isErrorPopupVisible)
    await waitUntil { sut.isErrorPopupVisible }

    verify(parInteractor).removePendingDocs(of: equal(to: "https://issuer.example/authorize"))
    verify(parInteractor).issuePAR()
    XCTAssertTrue(sut.isErrorPopupVisible, "the fresh PAR's transport failure is shown as a timeout")
    XCTAssertEqual(sut.errorPopupViewModel.title, LocalizableStringKey.globalTimeoutSlowInternetErrorTitle.toString)
    XCTAssertEqual(
      sut.errorPopupViewModel.primaryButtontitle,
      LocalizableStringKey.globalNoInternetErrorPrimButton.toString
    )
  }

  func testRestartAfterExpiredPAR_WhenNoAuthorizeURL_ThenStopsLoadingAndShowsError() async {
    let sut = makeSUT(eidFlow: .authentication)
    let pendingDoc = WalletStorage.Document(
      id: "par-document",
      docType: "testType",
      docDataFormat: .cbor,
      data: Data(),
      docKeyInfo: nil,
      createdAt: nil,
      metadata: nil,
      displayName: "Test Document",
      status: .pending
    )
    stub(parInteractor) { mock in
      when(mock.removePendingDocs(of: any())).thenDoNothing()
      when(mock.issuePAR()).thenReturn(pendingDoc)
    }

    await sut.restartIssuanceAfterExpiredPAR().value

    XCTAssertFalse(sut.viewState.isLoading)
    XCTAssertTrue(sut.isErrorPopupVisible)
  }

  func testRestartAfterExpiredPAR_WhenRateLimited_ThenGotItOnlyClosesTheDialog() async {
    let sut = makeSUT(eidFlow: .authentication)
    stub(parInteractor) { mock in
      when(mock.removePendingDocs(of: any())).thenDoNothing()
      when(mock.issuePAR()).thenThrow(NetworkError.httpError(code: 429, data: nil, headers: ["Retry-After": "60"]))
    }

    await sut.restartIssuanceAfterExpiredPAR().value

    XCTAssertTrue(sut.isErrorPopupVisible)
    XCTAssertEqual(sut.errorPopupViewModel.title, LocalizableStringKey.globalTimeoutTooManyRequestsTitle.toString)
    XCTAssertEqual(
      sut.errorPopupViewModel.primaryButtontitle,
      LocalizableStringKey.globalNoInternetErrorPrimButton.toString
    )
    XCTAssertNil(sut.errorPopupViewModel.secondaryButtontitle)

    sut.errorPopupViewModel.onConfirm()

    XCTAssertFalse(sut.isErrorPopupVisible)
    verify(router, never()).pop()
    verify(parInteractor, times(1)).issuePAR()
  }

  private func makeSUT(
    eidFlow: EidFlowType,
    issuanceCancellationInteractor: MockIssuanceCancellationInteractor? = nil
  ) -> IssuanceCardViewModel<MockRouterHost> {
    // Abandoning cancels the issuance in a detached task, so the stub has to exist even for
    // the tests that do not assert on it.
    let issuanceCancellationInteractor = issuanceCancellationInteractor ?? {
      let mock = MockIssuanceCancellationInteractor()
      stub(mock) { mock in
        when(mock.cancelIssuance(verificationInteractor: any())).thenDoNothing()
      }
      return mock
    }()
    return IssuanceCardViewModel(
      router: router,
      interactor: interactor,
      parInteractor: parInteractor,
      issuanceVarificationInteractor: issuanceVerificationInteractor,
      secureEnclaveController: secureEnclaveController,
      quickPinInteractor: quickPinInteractor,
      analyticsController: AnalyticsControllerStub(),
      issuanceCancellationInteractor: issuanceCancellationInteractor,
      connectivityMonitor: connectivityMonitor,
      config: IssuanceFlowUiConfig(flow: .noDocument),
      requestURI: "https://issuer.example/authorize",
      eidPin: "123456",
      eidFlow: eidFlow,
      delegate: delegate,
      logger: nil
    )
  }
}
