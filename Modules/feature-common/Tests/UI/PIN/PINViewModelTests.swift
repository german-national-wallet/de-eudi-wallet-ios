//
//  PINViewModelTests.swift
//  PINViewModelTests
//
//  Created by Tamas Dancsi  on 05.05.26.
//

import XCTest
import Cuckoo
import logic_api
import logic_core
import logic_resources
import logic_ui
@testable import feature_common

@MainActor
final class PINViewModelTests: XCTestCase {

  private var router: MockRouterHost!
  private var interactor: MockBiometryInteractor!
  private var prefsController: MockPrefsController!
  private var secureEnclaveController: MockSecureEnclaveController!
  private var parInteractor: MockPARInteractor!
  private var pinSessionInteractor: MockPinSessionInteractor!
  private var issuanceCancellationInteractor: MockIssuanceCancellationInteractor!
  private var connectivityMonitor: MockNetworkConnectivityMonitor!
  private var presentationOriginStore: MockPresentationOriginStore!
  private var analyticsController: MockAnalyticsController!
  private var sut: PINViewModel<MockRouterHost>!

  override func setUp() {
    super.setUp()

    router = MockRouterHost()
    interactor = MockBiometryInteractor()
    prefsController = MockPrefsController()
    secureEnclaveController = MockSecureEnclaveController()
    parInteractor = MockPARInteractor()
    pinSessionInteractor = MockPinSessionInteractor()
    issuanceCancellationInteractor = MockIssuanceCancellationInteractor()
    connectivityMonitor = .stubbed()
    presentationOriginStore = MockPresentationOriginStore()
    analyticsController = MockAnalyticsController()
    stub(presentationOriginStore) { mock in
      when(mock.getServiceProviderURL()).thenReturn(nil)
    }
    stub(issuanceCancellationInteractor) { mock in
      when(mock.cancelIssuance(verificationInteractor: any())).thenDoNothing()
    }
    sut = PINViewModel(
      router: router,
      interactor: interactor,
      issuanceVarificationInteractor: nil,
      prefsController: prefsController,
      secureEnclaveController: secureEnclaveController,
      parInteractor: parInteractor,
      config: makeConfig(pinScreenType: .verifyWalletPinFlow),
      throttlePinInput: false,
      onPinEntered: nil,
      pinSessionInteractor: pinSessionInteractor,
      issuanceCancellationInteractor: issuanceCancellationInteractor,
      connectivityMonitor: connectivityMonitor,
      presentationOriginStore: presentationOriginStore,
      analyticsController: analyticsController,
      logger: nil
    )
  }

  override func tearDown() {
    sut = nil
    pinSessionInteractor = nil
    issuanceCancellationInteractor = nil
    connectivityMonitor = nil
    parInteractor = nil
    secureEnclaveController = nil
    prefsController = nil
    interactor = nil
    router = nil

    super.tearDown()
  }

  func testHandleInput_WhenDigitIsEntered_ThenAppendsDigitToPIN() {
    sut.handleInput("1")
    sut.handleInput("2")

    XCTAssertEqual(sut.pinString, "12")
  }

  func testHandleInput_WhenValueIsNotDigit_ThenIgnoresInput() {
    sut.handleInput("A")

    XCTAssertTrue(sut.pinString.isEmpty)
  }

  func testHandleBackspace_WhenPINHasDigits_ThenRemovesLastDigit() {
    sut.handleInput("1")
    sut.handleInput("2")

    sut.handleBackspace()

    XCTAssertEqual(sut.pinString, "1")
  }

  func testOnViewAppeared_WhenReturningAfterSubmit_ThenRestoresFocusAndResetsEntry() {
    enterPIN("111111")
    sut.isInvalidPin = true
    sut.canFocus = false

    sut.onViewAppeared()

    XCTAssertTrue(sut.canFocus)
    XCTAssertTrue(sut.pinString.isEmpty)
    XCTAssertFalse(sut.isInvalidPin)
  }

  func testOnViewAppeared_WhenConfigHasInitialError_ThenShowsIt() {
    sut = makeSUT(config: makeConfig(pinScreenType: .transportPinRetryFlow, initialErrorMessage: .transportPinWrongEntry))

    sut.onViewAppeared()

    XCTAssertTrue(sut.isInvalidPin)
    XCTAssertEqual(sut.errorMessage, LocalizableStringKey.transportPinWrongEntry.toString)
  }

  func testOnSendData_WhenTransportPinRetryFlow_ThenForwardsEnteredPin() async {
    let received = LockedValue<String?>(nil)
    sut = makeSUT(
      config: makeConfig(pinScreenType: .transportPinRetryFlow),
      onPinEntered: PinCallbackWrapper(onEntered: { received.set($0) })
    )
    enterPIN("54321")

    await sut.onSendData()

    XCTAssertEqual(received.get(), "54321")
  }

  func testOnSendData_WhenEidPinRetryFlow_ThenForwardsEnteredPin() async {
    let received = LockedValue<String?>(nil)
    sut = makeSUT(
      config: makeConfig(pinScreenType: .eidPinRetryFlow),
      onPinEntered: PinCallbackWrapper(onEntered: { received.set($0) })
    )
    enterPIN("654321")

    await sut.onSendData()

    XCTAssertEqual(received.get(), "654321")
  }

  func testOnSendData_WhenEidCanFlowHasOnCanEntered_ThenHandsTheCANBackWithoutSendingIt() async {
    let received = LockedValue<String?>(nil)
    let verificationInteractor = MockIssuanceVerificationInteractor()
    stub(verificationInteractor) { mock in
      when(mock.delegate.set(any())).thenDoNothing()
    }
    sut = makeSUT(
      config: makeConfig(pinScreenType: .eidCanFlow),
      issuanceVarificationInteractor: verificationInteractor,
      onPinEntered: PinCallbackWrapper(onEntered: { _ in }, onCanEntered: { received.set($0) })
    )
    enterPIN("123456")

    await sut.onSendData()

    XCTAssertEqual(received.get(), "123456")
    verify(verificationInteractor, never()).setCAN(any())
  }

  func testOnSendData_WhenEidPinAfterCanFlow_ThenHandsThePinBackWithoutSendingIt() async {
    let received = LockedValue<String?>(nil)
    let verificationInteractor = MockIssuanceVerificationInteractor()
    stub(verificationInteractor) { mock in
      when(mock.delegate.set(any())).thenDoNothing()
    }
    sut = makeSUT(
      config: makeConfig(pinScreenType: .eidPinAfterCanFlow),
      issuanceVarificationInteractor: verificationInteractor,
      onPinEntered: PinCallbackWrapper(onEntered: { received.set($0) })
    )
    enterPIN("112233")

    await sut.onSendData()

    XCTAssertEqual(received.get(), "112233")
    verify(verificationInteractor, never()).setPin(any())
  }

  func testOnSendData_WhenConfirmNewEIDPinFlowHasCallback_ThenHandsTheNewPinToTheCallbackOnly() async {
    let received = LockedValue<String?>(nil)
    sut = makeSUT(
      config: makeConfig(pinScreenType: .confirmNewEIDPinFlow, pinForConfirmationFlow: "654321"),
      onPinEntered: PinCallbackWrapper(onEntered: { received.set($0) })
    )
    enterPIN("654321")

    await sut.onSendData()

    XCTAssertEqual(received.get(), "654321")
    verify(router, never()).popTo(with: any())
  }

  func testChangePinOriginRoute_WhenConsentIsOnBackStack_ThenReturnsConsent() {
    stub(router) { mock in
      when(mock.isScreenOnBackStack(with: any())).then { route in
        route.info.key == AppRoute.featureIssuanceModule(.consentView(issuanceVerificationInteractor: nil)).info.key
      }
    }
    sut = makeSUT(config: makeConfig(pinScreenType: .transportPinFlow))

    let route = sut.changePinOriginRoute()

    guard case .featureIssuanceModule(.consentView) = route else {
      return XCTFail("Expected the consent screen as origin")
    }
  }

  func testChangePinOriginRoute_WhenOnlyPinKnowledgeScreenIsOnBackStack_ThenReturnsIt() {
    stub(router) { mock in
      when(mock.isScreenOnBackStack(with: any())).then { route in
        route.info.key == AppRoute.featureIssuanceModule(.issuanceOnboardingInstructionView(issuanceVerificationInteractor: nil)).info.key
      }
    }
    sut = makeSUT(config: makeConfig(pinScreenType: .transportPinFlow))

    let route = sut.changePinOriginRoute()

    guard case .featureIssuanceModule(.issuanceOnboardingInstructionView) = route else {
      return XCTFail("Expected the PIN knowledge screen as origin")
    }
  }

  func testOnChangePinCompleted_WhenSucceeded_ThenTheSuccessScreenContinuesTheIssuanceFromTheOverview() async throws {
    let pushed = expectation(description: "Wait for the success screen")
    stub(router) { mock in
      when(mock.push(with: any())).then { _ in pushed.fulfill() }
    }
    sut = makeSUT(config: makeConfig(pinScreenType: .transportPinFlow))

    sut.onChangePinCompleted(success: true)
    await fulfillment(of: [pushed], timeout: 6)

    let captor = ArgumentCaptor<AppRoute>()
    verify(router).push(with: captor.capture())
    guard case .featureIssuanceCardModule(.issuanceSuccessView(let config, let callback)) = captor.value else {
      return XCTFail("Expected the PIN set success screen")
    }
    XCTAssertNil((config as? UIConfig.Success)?.nextRoute)

    stub(router) { mock in
      when(mock.isScreenOnBackStack(with: any())).thenReturn(false)
      when(mock.push(with: any())).thenDoNothing()
    }
    try XCTUnwrap(callback)()

    verify(router, times(2)).push(with: captor.capture())
    guard case .featureIssuanceModule(.issuanceProcessOverviewView) = captor.allValues.last else {
      return XCTFail("Expected the overview of the steps after the success screen")
    }
  }

  func testOnChangePinCompleted_WhenFailed_ThenPopsToOrigin() {
    stub(router) { mock in
      when(mock.isScreenOnBackStack(with: any())).thenReturn(false)
      when(mock.popTo(with: any())).thenDoNothing()
    }
    sut = makeSUT(config: makeConfig(pinScreenType: .transportPinFlow))

    sut.onChangePinCompleted(success: false)

    let captor = ArgumentCaptor<AppRoute>()
    verify(router).popTo(with: captor.capture())
    guard case .featureIssuanceModule(.issuanceAddDocument) = captor.value else {
      return XCTFail("Expected add-document as fallback origin")
    }
  }

  func testDoNavigation_WhenNavigationTypePushes_ThenPushesRoute() {
    stub(router) { mock in
      when(mock.push(with: any())).thenDoNothing()
    }

    sut.doNavigation(navigationType: .push(.featureDashboardModule(.dashboard)))

    verify(router).push(with: any())
  }

  func testVerifyWalletPinFlow_WhenPinSessionFailsWithAttestationError_ThenShowsErrorDialog() async {
    var pushedRoute: AppRoute?
    stub(router) { mock in
      when(mock.push(with: any())).then { route in
        pushedRoute = route
      }
    }
    stub(pinSessionInteractor) { mock in
      when(mock.set(pin: equal(to: "111111")))
        .thenThrow(MDVMError(backendError: .serverError(
          code: MDVMServerErrorCode.iosAttestationFailure,
          description: "Attestation failed",
          traceID: "trace-id"
        )))
    }

    enterPIN("111111")
    await sut.onSendData()
    await waitUntil { self.sut.isErrorPopupVisible }

    XCTAssertNil(pushedRoute)
    XCTAssertFalse(sut.isInvalidPin)
    XCTAssertEqual(sut.errorPopupViewModel.errorCode, "IOS_ATTESTATION_FAILURE")
    XCTAssertEqual(sut.errorPopupViewModel.traceId, "trace-id")
  }

  func testVerifyWalletPinFlow_WhenPinSessionFailsWithoutAttestationError_ThenMarksPinInvalid() async {
    var pushedRoute: AppRoute?
    stub(router) { mock in
      when(mock.push(with: any())).then { route in
        pushedRoute = route
      }
    }
    stub(pinSessionInteractor) { mock in
      when(mock.set(pin: equal(to: "111111")))
        .thenThrow(TestError.expected)
    }

    enterPIN("111111")
    await sut.onSendData()
    await waitUntil { self.sut.isInvalidPin }

    XCTAssertNil(pushedRoute)
    XCTAssertTrue(sut.isInvalidPin)
    XCTAssertEqual(sut.errorMessage, LocalizableStringKey.walletPinWrongEntry.toString)
  }

  func testVerifyWalletPinFlow_WhenPinIsWrongWithTwoTriesLeft_ThenShowsTwoTriesLeftMessage() async {
    await enterWrongWalletPin(tryCounter: 2)

    XCTAssertTrue(sut.isInvalidPin)
    XCTAssertEqual(sut.errorMessage, LocalizableStringKey.walletPinWrongEntry.toString)
  }

  func testVerifyWalletPinFlow_WhenPinIsWrongWithOneTryLeft_ThenShowsLastTryMessage() async {
    await enterWrongWalletPin(tryCounter: 1)

    XCTAssertTrue(sut.isInvalidPin)
    XCTAssertEqual(sut.errorMessage, LocalizableStringKey.walletPinWrongEntryLastTry.toString)
  }

  func testVerifyWalletPinFlow_WhenPinIsWrongWithoutTryCounter_ThenShowsTwoTriesLeftMessage() async {
    await enterWrongWalletPin(tryCounter: nil)

    XCTAssertTrue(sut.isInvalidPin)
    XCTAssertEqual(sut.errorMessage, LocalizableStringKey.walletPinWrongEntry.toString)
  }

  private func enterWrongWalletPin(tryCounter: Int?) async {
    let error = RWSCAPinVerificationError(
      backendError: .serverError(code: RWSCAServerErrorCode.pinVerificationFailed, description: "", traceID: "trace-id"),
      tryCounter: tryCounter
    )
    stub(pinSessionInteractor) { mock in
      when(mock.set(pin: equal(to: "111111")))
        .thenThrow(error)
    }

    enterPIN("111111")
    await sut.onSendData()
    await waitUntil { self.sut.isInvalidPin }
  }

  func testVerifyWalletPinFlow_WhenPinSessionFailsWithMDVMDialogError_ThenShowsErrorDialog() async {
    stub(pinSessionInteractor) { mock in
      when(mock.set(pin: equal(to: "111111")))
        .thenThrow(MDVMError(backendError: .serverError(
          code: MDVMServerErrorCode.dbUnavailable,
          description: "Database unavailable",
          traceID: "trace-id"
        )))
    }

    enterPIN("111111")
    await sut.onSendData()
    await waitUntil { self.sut.isErrorPopupVisible }

    XCTAssertFalse(sut.isInvalidPin)
    XCTAssertEqual(sut.errorPopupViewModel.errorCode, "DB_UNAVAILABLE")
    XCTAssertEqual(sut.errorPopupViewModel.traceId, "trace-id")
    XCTAssertNotNil(sut.errorPopupViewModel.onLogConsent)
  }

  func testVerifyWalletPinFlow_WhenPinSessionFailsWithUnknownMDVMCode_ThenShowsErrorDialog() async {
    stub(pinSessionInteractor) { mock in
      when(mock.set(pin: equal(to: "111111")))
        .thenThrow(MDVMError(backendError: .serverError(
          code: "UNKNOWN_MDVM_CODE",
          description: "",
          traceID: "trace-id"
        )))
    }

    enterPIN("111111")
    await sut.onSendData()
    await waitUntil { self.sut.isErrorPopupVisible }

    XCTAssertFalse(sut.isInvalidPin)
    XCTAssertEqual(sut.errorPopupViewModel.errorCode, "UNKNOWN_MDVM_CODE")
  }

  func testVerifyWalletPinFlow_WhenPinSessionFailsWithNonMDVMServerCode_ThenDoesNotShowMDVMDialog() async {
    // A WPB / RWSCA error with a code MDVM also uses must not be routed to the MDVM handling
    stub(pinSessionInteractor) { mock in
      when(mock.set(pin: equal(to: "111111")))
        .thenThrow(RWSCARepositoryError.serverError(
          code: MDVMServerErrorCode.signatureVerificationFailure,
          description: "",
          traceID: "trace-id"
        ))
    }

    enterPIN("111111")
    await sut.onSendData()
    await waitUntil { self.sut.isInvalidPin }

    XCTAssertFalse(sut.isErrorPopupVisible)
  }

  func testConfirmNewWalletPinFlow_WhenPinSessionFailsWithUpdateRequired_ThenShowsNothingOnPinScreen() async {
    sut = makeConfirmNewWalletPinSUT()
    stub(pinSessionInteractor) { mock in
      when(mock.set(pin: equal(to: "111111")))
        .thenThrow(MDVMError(backendError: .serverError(
          code: MDVMServerErrorCode.outdatedOSVersion,
          description: "",
          traceID: "trace-id"
        )))
    }

    enterPIN("111111")
    await sut.onSendData()

    // The update required blocking screen is raised by MDVMInteractor, not by the PIN screen
    verify(pinSessionInteractor).set(pin: equal(to: "111111"))
    XCTAssertFalse(sut.isErrorPopupVisible)
    XCTAssertFalse(sut.isInvalidPin)
    XCTAssertFalse(sut.viewState.isLoading)
  }

  func testConfirmNewWalletPinFlow_WhenPinSessionFailsWithoutAttestationError_ThenMarksPinInvalid() async {
    var pushedRoute: AppRoute?
    sut = makeSUT(
      config: makeConfig(
        pinScreenType: .confirmNewWalletPinFlow,
        pinForConfirmationFlow: "111111",
        finishAuthorizationResponseDTO: makeFinishAuthorizationResponse()
      )
    )
    stub(router) { mock in
      when(mock.push(with: any())).then { route in
        pushedRoute = route
      }
    }
    stub(pinSessionInteractor) { mock in
      when(mock.set(pin: equal(to: "111111")))
        .thenThrow(TestError.expected)
    }
    stub(prefsController) { mock in
      when(mock.setValue(any(), forKey: any())).thenDoNothing()
    }

    enterPIN("111111")
    await sut.onSendData()

    XCTAssertNil(pushedRoute)
    XCTAssertTrue(sut.isInvalidPin)
    XCTAssertEqual(sut.errorMessage, LocalizableStringKey.walletPinWrongEntry.toString)
  }

  func testConfirmNewWalletPinFlow_WhenOffline_ThenShowsNoInternetDialogInsteadOfWrongPin() async {
    sut = makeConfirmNewWalletPinSUT()
    stub(pinSessionInteractor) { mock in
      when(mock.set(pin: equal(to: "111111"))).thenThrow(NetworkError.noInternet)
    }

    enterPIN("111111")
    await sut.onSendData()

    XCTAssertTrue(sut.noInternetDialog.isPresented)
    XCTAssertFalse(sut.isInvalidPin)
  }

  func testConfirmNewWalletPinFlow_WhenOfflineAndRetryTapped_ThenSetsTheSamePinAgain() async {
    let attempted = expectation(description: "pin set twice")
    attempted.expectedFulfillmentCount = 2
    sut = makeConfirmNewWalletPinSUT()
    stub(pinSessionInteractor) { mock in
      when(mock.set(pin: equal(to: "111111"))).then { _ in
        attempted.fulfill()
        throw NetworkError.noInternet
      }
    }

    enterPIN("111111")
    await sut.onSendData()
    sut.pin.removeAll()
    sut.noInternetDialog.retry()
    await fulfillment(of: [attempted], timeout: 5)

    verify(pinSessionInteractor, times(2)).set(pin: equal(to: "111111"))
  }

  func testConfirmNewWalletPinFlow_WhenOfflineAndCancelTapped_ThenGoesBack() async {
    sut = makeConfirmNewWalletPinSUT()
    stub(pinSessionInteractor) { mock in
      when(mock.set(pin: equal(to: "111111"))).thenThrow(NetworkError.noInternet)
    }
    stub(router) { mock in
      when(mock.pop()).thenDoNothing()
    }

    enterPIN("111111")
    await sut.onSendData()
    sut.noInternetDialog.cancel()

    verify(router).pop()
  }

  func testIssueEidPinFlow_WhenAuthenticationIsPrepared_ThenPushesCardScreenWithSameInteractorWithoutPAR() async throws {
    let tokenURL = try XCTUnwrap(URL(string: "https://issuer.example/authorize"))
    let verificationInteractor = MockIssuanceVerificationInteractor()
    stub(verificationInteractor) { mock in
      when(mock.delegate.set(any())).thenDoNothing()
      when(mock.authenticationTokenURL.get).thenReturn(tokenURL)
    }
    sut = makeSUT(
      config: makeConfig(pinScreenType: .issueEidPinFlow),
      issuanceVarificationInteractor: verificationInteractor
    )
    stub(router) { mock in
      when(mock.push(with: any())).thenDoNothing()
    }

    enterPIN("123456")
    await sut.onSendData()

    let captor = ArgumentCaptor<AppRoute>()
    verify(router).push(with: captor.capture())
    guard case .featureIssuanceCardModule(
      .issuanceCard(_, let requestURI, let eidPin, let eidPinFlow, _, let pushedInteractor)
    ) = captor.value else {
      return XCTFail("Expected the card screen to be pushed")
    }
    XCTAssertEqual(requestURI, tokenURL.absoluteString)
    XCTAssertEqual(eidPin, "123456")
    XCTAssertEqual(eidPinFlow, .authentication)
    XCTAssertTrue((pushedInteractor as? MockIssuanceVerificationInteractor) === verificationInteractor)
    verifyNoMoreInteractions(parInteractor)
  }

  func testTransportPinFlow_WhenOffline_ThenShowsNoInternetDialog() async {
    sut = makeSUT(config: makeConfig(pinScreenType: .transportPinFlow))
    stub(parInteractor) { mock in
      when(mock.fetchPushAuthorisationRequest()).thenThrow(NetworkError.noInternet)
    }

    enterPIN("12345")
    await sut.onSendData()
    await waitUntil { self.sut.noInternetDialog.isPresented }

    XCTAssertTrue(sut.noInternetDialog.isPresented)
  }

  // MARK: - Transport failures (timeout, rate limit)

  func testVerifyWalletPinFlow_WhenPinSessionTimesOut_ThenShowsTimeoutDialogInsteadOfWrongPin() async {
    stub(pinSessionInteractor) { mock in
      when(mock.set(pin: equal(to: "111111"))).thenThrow(NetworkError.internetFailure(URLError(.timedOut)))
    }

    enterPIN("111111")
    await sut.onSendData()
    await waitUntil { self.sut.isErrorPopupVisible }

    XCTAssertTrue(sut.isErrorPopupVisible)
    XCTAssertFalse(sut.isInvalidPin)
    XCTAssertFalse(sut.noInternetDialog.isPresented)
    XCTAssertEqual(sut.errorPopupViewModel.title, LocalizableStringKey.pidPresentationTimeoutRpTitle.toString)
    XCTAssertEqual(sut.errorPopupViewModel.detail, LocalizableStringKey.pidPresentationTimeoutRpParagraph.toString)
    // No service provider URL is known, so "Cancel verification" is the only button.
    XCTAssertEqual(
      sut.errorPopupViewModel.primaryButtontitle,
      LocalizableStringKey.pidPresentationTimeoutRpSecButton.toString
    )
    XCTAssertNil(sut.errorPopupViewModel.primaryButtonTrailingIcon)
    XCTAssertNil(sut.errorPopupViewModel.secondaryButtontitle)
  }

  func testVerifyWalletPinFlow_WhenPinSessionTimesOutWithServiceProviderURL_ThenOffersBackToServiceProvider() async {
    stub(presentationOriginStore) { mock in
      when(mock.getServiceProviderURL()).thenReturn(URL(string: "https://service-provider.example"))
    }
    stub(pinSessionInteractor) { mock in
      when(mock.set(pin: equal(to: "111111"))).thenThrow(NetworkError.internetFailure(URLError(.timedOut)))
    }

    enterPIN("111111")
    await sut.onSendData()
    await waitUntil { self.sut.isErrorPopupVisible }

    XCTAssertEqual(sut.errorPopupViewModel.title, LocalizableStringKey.pidPresentationTimeoutRpTitle.toString)
    XCTAssertEqual(
      sut.errorPopupViewModel.primaryButtontitle,
      LocalizableStringKey.pidPresentationTimeoutRpPrimButton.toString
    )
    XCTAssertNotNil(sut.errorPopupViewModel.primaryButtonTrailingIcon, "the external link icon marks leaving the app")
    XCTAssertEqual(
      sut.errorPopupViewModel.secondaryButtontitle,
      LocalizableStringKey.pidPresentationTimeoutRpSecButton.toString
    )
  }

  func testVerifyWalletPinFlow_WhenPinSessionTimesOut_ThenCancelVerificationClosesThePresentation() async {
    var closes = 0
    sut = makeSUT(config: makeConfig(pinScreenType: .verifyWalletPinFlow), onClose: { closes += 1 })
    stub(pinSessionInteractor) { mock in
      when(mock.set(pin: equal(to: "111111"))).thenThrow(NetworkError.internetFailure(URLError(.timedOut)))
    }

    enterPIN("111111")
    await sut.onSendData()
    await waitUntil { self.sut.isErrorPopupVisible }

    sut.errorPopupViewModel.primaryAction?()

    XCTAssertFalse(sut.isErrorPopupVisible)
    XCTAssertEqual(closes, 1, "Cancel verification runs the presentation's own cancellation")
    verify(router, never()).pop()
    verify(pinSessionInteractor, times(1)).set(pin: any())
  }

  func testTransportPinFlow_WhenParRequestTimesOut_ThenOffersToStartAddingTheIdAgain() async {
    sut = makeSUT(config: makeConfig(pinScreenType: .transportPinFlow))
    stub(parInteractor) { mock in
      when(mock.fetchPushAuthorisationRequest()).thenThrow(NetworkError.internetFailure(URLError(.timedOut)))
    }
    stub(router) { mock in
      when(mock.isScreenOnBackStack(with: any())).thenReturn(true)
      when(mock.popTo(with: any())).thenDoNothing()
    }

    enterPIN("12345")
    await sut.onSendData()
    await waitUntil { self.sut.isErrorPopupVisible }

    XCTAssertFalse(sut.isInvalidPin)
    XCTAssertFalse(sut.viewState.isLoading)
    XCTAssertEqual(
      sut.errorPopupViewModel.title,
      LocalizableStringKey.pidIssuanceTimeoutParRequestExpiredTitle.toString
    )

    sut.errorPopupViewModel.primaryAction?()

    XCTAssertFalse(sut.isErrorPopupVisible)
    verify(router).popTo(with: equal(to: .featureIssuanceModule(.issuanceOnboardingCardView)))
  }

  func testTransportPinFlow_WhenParRequestFails_ThenShowsInlineError() async {
    sut = makeSUT(config: makeConfig(pinScreenType: .transportPinFlow))
    stub(parInteractor) { mock in
      when(mock.fetchPushAuthorisationRequest()).thenThrow(PARGenerationError.wiaParCreationFailed)
    }

    enterPIN("12345")
    await sut.onSendData()
    await waitUntil { self.sut.isInvalidPin }

    XCTAssertTrue(sut.isInvalidPin)
    XCTAssertFalse(sut.isErrorPopupVisible)
    XCTAssertFalse(sut.viewState.isLoading)
    XCTAssertEqual(sut.errorMessage, LocalizableStringKey.genericErrorDesc.toString)
  }

  func testConfirmNewWalletPinFlow_WhenTimedOut_ThenOffersToStartAddingTheIdAgain() async {
    sut = makeConfirmNewWalletPinSUT()
    stub(pinSessionInteractor) { mock in
      when(mock.set(pin: equal(to: "111111"))).thenThrow(NetworkError.internetFailure(URLError(.timedOut)))
    }
    stub(router) { mock in
      when(mock.isScreenOnBackStack(with: any())).thenReturn(true)
      when(mock.popTo(with: any())).thenDoNothing()
    }

    enterPIN("111111")
    await sut.onSendData()

    XCTAssertTrue(sut.isErrorPopupVisible)
    XCTAssertFalse(sut.isInvalidPin)
    XCTAssertEqual(sut.errorPopupViewModel.title, LocalizableStringKey.pidIssuanceTimeoutParRequestExpiredTitle.toString)
    XCTAssertEqual(
      sut.errorPopupViewModel.primaryButtontitle,
      LocalizableStringKey.pidIssuanceTimeoutParRequestExpiredPrimButton.toString
    )
    XCTAssertEqual(
      sut.errorPopupViewModel.secondaryButtontitle,
      LocalizableStringKey.pidIssuanceTimeoutParRequestExpiredSecButton.toString
    )

    sut.errorPopupViewModel.primaryAction?()

    XCTAssertFalse(sut.isErrorPopupVisible)
    let captor = ArgumentCaptor<AppRoute>()
    verify(router).popTo(with: captor.capture())
    guard case .featureIssuanceModule(.issuanceOnboardingCardView) = captor.value else {
      return XCTFail("Expected to start over from the onboarding card")
    }
    verify(pinSessionInteractor, times(1)).set(pin: equal(to: "111111"))
  }

  func testConfirmNewWalletPinFlow_WhenTimedOutWithoutOnboardingCardOnStack_ThenStartsFromAddDocument() async {
    sut = makeConfirmNewWalletPinSUT()
    stub(pinSessionInteractor) { mock in
      when(mock.set(pin: equal(to: "111111"))).thenThrow(NetworkError.internetFailure(URLError(.timedOut)))
    }
    stub(router) { mock in
      when(mock.isScreenOnBackStack(with: any())).then { route in
        if case .featureIssuanceModule(.issuanceAddDocument) = route { return true }
        return false
      }
      when(mock.popTo(with: any())).thenDoNothing()
    }

    enterPIN("111111")
    await sut.onSendData()
    sut.errorPopupViewModel.primaryAction?()

    let captor = ArgumentCaptor<AppRoute>()
    verify(router).popTo(with: captor.capture())
    guard case .featureIssuanceModule(.issuanceAddDocument) = captor.value else {
      return XCTFail("Expected to start over from the add document screen")
    }
  }

  func testConfirmNewWalletPinFlow_WhenTimedOutAndCancelTapped_ThenAbandonsTheIssuance() async {
    sut = makeConfirmNewWalletPinSUT()
    stub(pinSessionInteractor) { mock in
      when(mock.set(pin: equal(to: "111111"))).thenThrow(NetworkError.internetFailure(URLError(.timedOut)))
    }
    stub(router) { mock in
      when(mock.isScreenOnBackStack(with: any())).thenReturn(true)
      when(mock.popTo(with: any())).thenDoNothing()
    }

    enterPIN("111111")
    await sut.onSendData()
    sut.errorPopupViewModel.secondaryAction?()

    XCTAssertFalse(sut.isErrorPopupVisible)
    let captor = ArgumentCaptor<AppRoute>()
    verify(router).popTo(with: captor.capture())
    guard case .featureDashboardModule(.dashboard) = captor.value else {
      return XCTFail("Expected the overview to be popped to")
    }
  }

  func testConfirmNewWalletPinFlow_WhenRateLimited_ThenRetryIsLockedUntilRetryAfter() async {
    sut = makeConfirmNewWalletPinSUT()
    stub(pinSessionInteractor) { mock in
      when(mock.set(pin: equal(to: "111111")))
        .thenThrow(NetworkError.httpError(code: 429, data: nil, headers: ["Retry-After": "60"]))
    }
    let before = Date()

    enterPIN("111111")
    // The submit button disables the field before sending.
    sut.canFocus = false
    await sut.onSendData()

    XCTAssertTrue(sut.isErrorPopupVisible)
    XCTAssertEqual(sut.errorPopupViewModel.title, LocalizableStringKey.globalTimeoutTooManyRequestsTitle.toString)
    XCTAssertEqual(
      sut.errorPopupViewModel.secondaryButtontitle,
      LocalizableStringKey.globalCloseButton.toString
    )
    let availableAt = sut.errorPopupViewModel.primaryButtonAvailableAt
    XCTAssertGreaterThanOrEqual(availableAt ?? .distantPast, before.addingTimeInterval(60))
    XCTAssertLessThanOrEqual(availableAt ?? .distantFuture, Date().addingTimeInterval(60))
    XCTAssertFalse(sut.canFocus, "the PIN field stays asleep behind the rate-limit dialog")
    verify(router, never()).pop()
    verify(router, never()).popTo(with: any())
    verify(issuanceCancellationInteractor, never()).cancelIssuance(verificationInteractor: any())
  }

  func testConfirmNewWalletPinFlow_WhenRateLimitedGotItTapped_ThenClosesTheDialogAndStaysOnThePin() async {
    sut = makeConfirmNewWalletPinSUT()
    stub(pinSessionInteractor) { mock in
      when(mock.set(pin: equal(to: "111111")))
        .thenThrow(NetworkError.httpError(code: 429, data: nil, headers: ["Retry-After": "60"]))
    }
    enterPIN("111111")
    sut.canFocus = false
    await sut.onSendData()

    sut.errorPopupViewModel.onCancel()

    XCTAssertFalse(sut.isErrorPopupVisible)
    XCTAssertTrue(sut.canFocus)
    verify(pinSessionInteractor, times(1)).set(pin: any())
    verify(router, never()).pop()
    verify(router, never()).popTo(with: any())
  }

  func testConfirmNewWalletPinFlow_WhenRateLimitedRetryTapped_ThenSetsThePinAgainWithoutLeaving() async {
    sut = makeConfirmNewWalletPinSUT()
    stub(pinSessionInteractor) { mock in
      when(mock.set(pin: equal(to: "111111")))
        .thenThrow(NetworkError.httpError(code: 429, data: nil, headers: ["Retry-After": "60"]))
    }
    enterPIN("111111")
    sut.canFocus = false
    await sut.onSendData()

    sut.errorPopupViewModel.onConfirm()
    XCTAssertFalse(sut.isErrorPopupVisible)
    await waitUntil { self.sut.isErrorPopupVisible }

    // The retry reuses the captured PIN; the field must not wake up while the request runs.
    verify(pinSessionInteractor, times(2)).set(pin: equal(to: "111111"))
    XCTAssertFalse(sut.canFocus)
    verify(router, never()).pop()
    verify(issuanceCancellationInteractor, never()).cancelIssuance(verificationInteractor: any())
  }

  func testVerifyWalletPinFlow_WhenRateLimitedRetryTapped_ThenVerifiesThePinAgainWithoutLeaving() async {
    stub(pinSessionInteractor) { mock in
      when(mock.set(pin: equal(to: "111111")))
        .thenThrow(NetworkError.httpError(code: 429, data: nil, headers: ["Retry-After": "60"]))
    }
    enterPIN("111111")
    await sut.onSendData()
    await waitUntil { self.sut.isErrorPopupVisible }
    XCTAssertNotNil(sut.errorPopupViewModel.primaryButtonAvailableAt)

    sut.errorPopupViewModel.onConfirm()
    XCTAssertFalse(sut.isErrorPopupVisible)
    await waitUntil { self.sut.isErrorPopupVisible }

    verify(pinSessionInteractor, times(2)).set(pin: equal(to: "111111"))
    verify(router, never()).pop()
  }

  func testTransportPinFlow_WhenRateLimitedRetryTapped_ThenFetchesPARAgainWithoutLeaving() async {
    sut = makeSUT(config: makeConfig(pinScreenType: .transportPinFlow))
    stub(parInteractor) { mock in
      when(mock.fetchPushAuthorisationRequest())
        .thenThrow(NetworkError.httpError(code: 429, data: nil, headers: ["Retry-After": "60"]))
    }
    enterPIN("12345")
    await sut.onSendData()
    await waitUntil { self.sut.isErrorPopupVisible }
    XCTAssertNotNil(sut.errorPopupViewModel.primaryButtonAvailableAt)

    sut.errorPopupViewModel.onConfirm()
    XCTAssertFalse(sut.isErrorPopupVisible)
    await waitUntil { self.sut.isErrorPopupVisible }

    verify(parInteractor, times(2)).fetchPushAuthorisationRequest()
    verify(router, never()).pop()
  }

  func testTransportPinFlow_WhenRateLimitedWithoutRetryAfter_ThenRetryIsAvailableAtOnce() async {
    // A 429 from the PID provider reaches the app without headers, so there is nothing to count down.
    sut = makeSUT(config: makeConfig(pinScreenType: .transportPinFlow))
    stub(parInteractor) { mock in
      when(mock.fetchPushAuthorisationRequest())
        .thenThrow(NetworkError.httpError(code: 429, data: nil, headers: nil))
    }
    enterPIN("12345")
    await sut.onSendData()
    await waitUntil { self.sut.isErrorPopupVisible }

    XCTAssertTrue(sut.isErrorPopupVisible)
    XCTAssertNil(sut.errorPopupViewModel.primaryButtonAvailableAt)
  }

  func testIssueEidPinFlow_WhenAuthenticationWasNotPrepared_ThenShowsInlineErrorAndStays() async {
    let verificationInteractor = MockIssuanceVerificationInteractor()
    stub(verificationInteractor) { mock in
      when(mock.delegate.set(any())).thenDoNothing()
      when(mock.authenticationTokenURL.get).thenReturn(nil)
    }
    sut = makeSUT(
      config: makeConfig(pinScreenType: .issueEidPinFlow),
      issuanceVarificationInteractor: verificationInteractor
    )

    enterPIN("123456")
    await sut.onSendData()

    XCTAssertTrue(sut.isInvalidPin)
    XCTAssertEqual(sut.errorMessage, LocalizableStringKey.genericErrorDesc.toString)
    verify(router, never()).push(with: any())
    verifyNoMoreInteractions(parInteractor)
  }

  func testSetCardPinTapped_WhenAuthenticationIsPrepared_ThenStopsItBeforeTheTransportPinFlow() async {
    let verificationInteractor = MockIssuanceVerificationInteractor()
    stub(verificationInteractor) { mock in
      when(mock.delegate.set(any())).thenDoNothing()
      when(mock.authenticationTokenURL.get).thenReturn(URL(string: "https://issuer.example/authorize"))
      when(mock.stop()).thenDoNothing()
    }
    sut = makeSUT(
      config: makeConfig(pinScreenType: .issueEidPinFlow),
      issuanceVarificationInteractor: verificationInteractor
    )
    let pushed = expectation(description: "Wait for the instructions to be pushed")
    stub(router) { mock in
      when(mock.push(with: any())).then { _ in
        pushed.fulfill()
      }
    }

    sut.setCardPinTapped()

    await fulfillment(of: [pushed], timeout: 2)
    verify(verificationInteractor).stop()
  }

  func testConfirmNewWalletPinFlow_WhenPinsDoNotMatch_ThenShowsConfiguredInvalidPinMessage() async {
    sut = makeSUT(
      config: makeConfig(
        pinScreenType: .confirmNewWalletPinFlow,
        pinForConfirmationFlow: "111111",
        finishAuthorizationResponseDTO: makeFinishAuthorizationResponse()
      )
    )

    enterPIN("222222")
    await sut.onSendData()

    XCTAssertTrue(sut.isInvalidPin)
    XCTAssertEqual(sut.errorMessage, LocalizableStringKey.invalidQuickPin.toString)
  }

  func testStopIssuanceFlow_WhenFlowStoppedIsSet_ThenHandsTheErrorOn() {
    let received = LockedValue(false)
    sut = makeSUT(
      config: makeConfig(pinScreenType: .eidPinAfterCanFlow),
      onPinEntered: PinCallbackWrapper(onEntered: { _ in }, onFlowStopped: { received.set($0 != nil) })
    )

    sut.stopIssuanceFlow(with: NSError(domain: "test", code: 1))

    XCTAssertTrue(received.get())
  }

  func testHandleCloseButton_WhenCancelFlowIsSet_ThenRunsItInsteadOfNavigating() {
    let cancelled = LockedValue(false)
    sut = makeSUT(
      config: makeConfig(pinScreenType: .transportPinRetryFlow),
      onPinEntered: PinCallbackWrapper(onEntered: { _ in }, onCancelFlow: { cancelled.set(true) })
    )

    sut.handleCloseButton()

    XCTAssertTrue(cancelled.get())
    verifyNoMoreInteractions(router)
    verifyNoMoreInteractions(issuanceCancellationInteractor)
  }

  func testHandleCloseButton_WhenEnteringTheTransportPin_ThenAbandonsIssuanceAndGoesToTheOverview() async {
    sut = makeSUT(config: makeConfig(pinScreenType: .transportPinFlow))
    let cancelled = expectation(description: "Wait for the issuance to be abandoned")
    stub(issuanceCancellationInteractor) { mock in
      when(mock.cancelIssuance(verificationInteractor: any())).then { _ in cancelled.fulfill() }
    }
    // First onboarding: the overview is not on the stack yet, so it is pushed.
    stub(router) { mock in
      when(mock.isScreenOnBackStack(with: any())).thenReturn(false)
      when(mock.push(with: any())).thenDoNothing()
    }

    sut.handleCloseButton()

    await fulfillment(of: [cancelled], timeout: 1)
    let captor = ArgumentCaptor<AppRoute>()
    verify(router).push(with: captor.capture())
    guard case .featureDashboardModule(.dashboard) = captor.value else {
      return XCTFail("Expected the overview to be shown")
    }
  }

  func testHandleCloseButton_WhenEnteringTheCardPinOrCan_ThenAbandonsIssuanceAndGoesToTheOverview() async {
    for pinScreenType: PINScreenType in [.issueEidPinFlow, .eidCanFlow, .eidPinAfterCanFlow] {
      router = MockRouterHost()
      issuanceCancellationInteractor = MockIssuanceCancellationInteractor()
      sut = makeSUT(config: makeConfig(pinScreenType: pinScreenType))
      let cancelled = expectation(description: "Wait for the issuance to be abandoned (\(pinScreenType))")
      stub(issuanceCancellationInteractor) { mock in
        when(mock.cancelIssuance(verificationInteractor: any())).then { _ in cancelled.fulfill() }
      }
      // First onboarding: the overview and add-document are not on the stack, so the overview is pushed.
      stub(router) { mock in
        when(mock.isScreenOnBackStack(with: any())).thenReturn(false)
        when(mock.push(with: any())).thenDoNothing()
      }

      sut.handleCloseButton()

      await fulfillment(of: [cancelled], timeout: 1)
      let captor = ArgumentCaptor<AppRoute>()
      verify(router).push(with: captor.capture())
      guard case .featureDashboardModule(.dashboard) = captor.value else {
        return XCTFail("Expected the overview to be shown for \(pinScreenType)")
      }
    }
  }

  func testHandleCloseButton_WhenRetryingTheEidPin_ThenAbandonsIssuanceAndUnwindsToTheStartScreen() async {
    sut = makeSUT(config: makeConfig(pinScreenType: .eidPinRetryFlow))
    let cancelled = expectation(description: "Wait for the issuance to be abandoned")
    stub(issuanceCancellationInteractor) { mock in
      when(mock.cancelIssuance(verificationInteractor: any())).then { _ in cancelled.fulfill() }
    }
    stub(router) { mock in
      when(mock.isScreenOnBackStack(with: any())).thenReturn(true)
      when(mock.popTo(with: any())).thenDoNothing()
    }

    sut.handleCloseButton()

    await fulfillment(of: [cancelled], timeout: 1)
    let captor = ArgumentCaptor<AppRoute>()
    verify(router).popTo(with: captor.capture())
    guard case .featureDashboardModule(.dashboard) = captor.value else {
      return XCTFail("Expected the overview to be popped to")
    }
  }

  func testHandleCloseButton_WhenVerifyingWalletPinWithCloseAction_ThenRunsItInsteadOfNavigating() {
    var closeActionCallCount = 0
    sut = makeSUT(
      config: makeConfig(pinScreenType: .verifyWalletPinFlow),
      onClose: { closeActionCallCount += 1 }
    )

    sut.handleCloseButton()

    XCTAssertEqual(closeActionCallCount, 1)
    verify(router, never()).popTo(with: any())
    verify(router, never()).push(with: any())
  }

  func testHandleCloseButton_WhenVerifyingWalletPinWithoutCloseAction_ThenFallsBackToCloseNavigation() {
    stub(router) { mock in
      when(mock.popTo(with: any())).thenDoNothing()
    }

    sut.handleCloseButton()

    let captor = ArgumentCaptor<AppRoute>()
    verify(router).popTo(with: captor.capture())
    guard case .featureIssuanceModule(.issuanceAddDocument) = captor.value else {
      return XCTFail("Expected the default close navigation")
    }
  }

  func testCancelConfirmationConfig_WhenCloseActionIsSet_ThenUsesPresentationCopy() {
    sut = makeSUT(config: makeConfig(pinScreenType: .verifyWalletPinFlow), onClose: {})

    XCTAssertEqual(sut.cancelConfirmationConfig.title, .pidPresentationDialogCancelTitle)
    XCTAssertEqual(sut.cancelConfirmationConfig.confirmTitle, .pidPresentationDialogCancelPrimButton)
  }

  func testCancelConfirmationConfig_WhenNoCloseActionIsSet_ThenUsesIssuanceCopy() {
    XCTAssertEqual(sut.cancelConfirmationConfig.title, .pidIssuanceDialogCancelTitle)
    XCTAssertEqual(sut.cancelConfirmationConfig.confirmTitle, .pidIssuanceDialogCancelPrimButton)
  }

  // Without an interactor there is nothing to hand the instructions screen, so closing the sheet
  // is all this can do.
  func testSetCardPinTapped_WhenThereIsNoVerificationInteractor_ThenOnlyClosesTheSheet() {
    sut.isSheetPresented = true

    sut.setCardPinTapped()

    XCTAssertFalse(sut.isSheetPresented)
    verify(router, never()).push(with: any())
  }

  func testSetCardPinTapped_WhenThereIsAVerificationInteractor_ThenPushesTheInstructions() async {
    let verificationInteractor = MockIssuanceVerificationInteractor()
    stub(verificationInteractor) { mock in
      when(mock.delegate.set(any())).thenDoNothing()
      when(mock.authenticationTokenURL.get).thenReturn(nil)
    }
    sut = makeSUT(
      config: makeConfig(pinScreenType: .issueEidPinFlow),
      issuanceVarificationInteractor: verificationInteractor
    )
    let pushed = expectation(description: "Wait for the instructions to be pushed")
    stub(router) { mock in
      when(mock.push(with: any())).then { _ in
        pushed.fulfill()
      }
    }
    sut.isSheetPresented = true

    sut.setCardPinTapped()

    // The sheet has to be dismissed before the push, so the push is deferred rather than inline.
    XCTAssertFalse(sut.isSheetPresented)
    await fulfillment(of: [pushed], timeout: 2)
    let captor = ArgumentCaptor<AppRoute>()
    verify(router).push(with: captor.capture())
    guard case .featureIssuanceModule(.setEidTransportPinInstructionsView) = captor.value else {
      return XCTFail("Expected the transport-PIN instructions to be pushed")
    }
  }

  private func makeSUT(
    config: UIConfig.Biometry,
    issuanceVarificationInteractor: IssuanceVerificationInteractor? = nil,
    onPinEntered: PinCallbackWrapper? = nil,
    onClose: (@MainActor () -> Void)? = nil
  ) -> PINViewModel<MockRouterHost> {
    PINViewModel(
      router: router,
      interactor: interactor,
      issuanceVarificationInteractor: issuanceVarificationInteractor,
      prefsController: prefsController,
      secureEnclaveController: secureEnclaveController,
      parInteractor: parInteractor,
      config: config,
      throttlePinInput: false,
      onPinEntered: onPinEntered,
      pinSessionInteractor: pinSessionInteractor,
      issuanceCancellationInteractor: issuanceCancellationInteractor,
      connectivityMonitor: connectivityMonitor,
      presentationOriginStore: presentationOriginStore,
      analyticsController: analyticsController,
      logger: nil,
      onClose: onClose
    )
  }

  private func makeConfig(
    pinScreenType: PINScreenType,
    initialErrorMessage: LocalizableStringKey? = nil,
    pinForConfirmationFlow: String? = nil,
    finishAuthorizationResponseDTO: FinishAuthorizationResponse? = nil
  ) -> UIConfig.Biometry {
    UIConfig.Biometry(
      navigationTitle: .enterPassword,
      caption: .loginCaption,
      quickPinOnlyCaption: .loginCaptionQuickPinOnly,
      navigationSuccessType: .push(.featureDashboardModule(.dashboard)),
      navigationErrorScreen: nil,
      navigationBackType: .pop,
      isPreAuthorization: false,
      shouldInitializeBiometricOnCreate: false,
      invalidPinTitle: .invalidQuickPin,
      initialErrorMessage: initialErrorMessage,
      pinScreenType: pinScreenType,
      pinForConfirmationFlow: pinForConfirmationFlow,
      finishAuthorizationResponseDTO: finishAuthorizationResponseDTO
    )
  }

  private func makeConfirmNewWalletPinSUT() -> PINViewModel<MockRouterHost> {
    makeSUT(
      config: makeConfig(
        pinScreenType: .confirmNewWalletPinFlow,
        pinForConfirmationFlow: "111111",
        finishAuthorizationResponseDTO: makeFinishAuthorizationResponse()
      )
    )
  }

  private func waitUntil(_ condition: () -> Bool) async {
    for _ in 0..<200 where !condition() {
      try? await Task.sleep(for: .milliseconds(10))
    }
  }

  private func enterPIN(_ pin: String) {
    pin.forEach { sut.handleInput(String($0)) }
  }

  private func makeFinishAuthorizationResponse() -> FinishAuthorizationResponse {
    FinishAuthorizationResponse(
      nonce: "nonce",
      code: "code",
      state: "state",
      location: "location"
    )
  }

  private func waitUntil(
    timeout: TimeInterval = 1,
    condition: @escaping () -> Bool
  ) async {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition(), Date() < deadline {
      await Task.yield()
    }
  }
}

private final class LockedValue<Value>: @unchecked Sendable {
  private let lock = NSLock()
  private var value: Value

  init(_ value: Value) {
    self.value = value
  }

  func get() -> Value {
    lock.withLock { value }
  }

  func set(_ newValue: Value) {
    lock.withLock { value = newValue }
  }
}

private enum TestError: Error {
  case expected
}
