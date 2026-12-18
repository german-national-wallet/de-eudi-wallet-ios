//
//  IssuanceConsentViewModelTests.swift
//  IssuanceConsentViewModelTests
//
//  Created by Tamas Dancsi  on 05.05.26.
//

import XCTest
import Cuckoo
import logic_ui
import logic_api
import logic_analytics
import logic_resources
import feature_common
@testable import feature_issuance

@MainActor
final class IssuanceConsentViewModelTests: XCTestCase {

  private var router: MockRouterHost!
  private var issuanceCancellationInteractor: MockIssuanceCancellationInteractor!
  private var parInteractor: MockPARInteractor!
  private var issuanceVerificationInteractor: MockIssuanceVerificationInteractor!
  private var connectivityMonitor: MockNetworkConnectivityMonitor!
  private var sut: IssuanceConsentViewModel<MockRouterHost>!

  private let certificate = EIDCertificateInfo(
    subjectName: "Test Provider",
    subjectURL: "https://provider.example",
    issuerName: "Test Issuer",
    issuerURL: "https://issuer.example",
    termsOfUsage: "Data protection authority",
    validFrom: Date(timeIntervalSince1970: 0),
    validUntil: Date(timeIntervalSince1970: 86_400)
  )

  private var consentData: EIDConsentData {
    EIDConsentData(
      attributes: [.eIDAttributeName, .eIDAttributeFirstNames, .eIDAttributeBirthDate],
      certificate: certificate
    )
  }

  override func setUp() {
    super.setUp()

    router = MockRouterHost()
    issuanceCancellationInteractor = MockIssuanceCancellationInteractor()
    parInteractor = MockPARInteractor()
    issuanceVerificationInteractor = MockIssuanceVerificationInteractor()
    connectivityMonitor = .stubbed()

    stub(issuanceCancellationInteractor) { mock in
      when(mock.cancelIssuance(verificationInteractor: any())).thenDoNothing()
    }
    stub(issuanceVerificationInteractor) { mock in
      when(mock.setDelegate(any())).thenDoNothing()
      when(mock.prepareAuthentication(tokenURL: any())).thenDoNothing()
    }
    sut = makeSUT(issuanceInteractor: issuanceVerificationInteractor)
  }

  override func tearDown() {
    sut = nil
    connectivityMonitor = nil
    issuanceVerificationInteractor = nil
    parInteractor = nil
    issuanceCancellationInteractor = nil
    router = nil

    super.tearDown()
  }

  func testInit_WhenCreated_ThenIsLoadingWithoutConsentData() {
    XCTAssertTrue(sut.viewState.isLoading)
    XCTAssertTrue(sut.viewState.consentItems.isEmpty)
    XCTAssertNil(sut.viewState.certificate)
  }

  func testDoWork_WhenConsentDataIsLoading_ThenDoesNotNavigate() {
    sut.doWork()

    verify(router, never()).push(with: any())
  }

  func testDoWork_WhenConsentDataIsShown_ThenPushesPrimaryRoute() {
    stub(router) { mock in
      when(mock.push(with: any())).thenDoNothing()
    }
    sut.showConsentData(consentData)

    sut.doWork()

    verify(router).push(with: any())
  }

  func testShowConsentData_WhenReceived_ThenShowsRequestedAttributesAndProvider() {
    sut.showConsentData(consentData)

    XCTAssertFalse(sut.viewState.isLoading)
    XCTAssertEqual(
      sut.viewState.consentItems,
      consentData.attributes.map { ConsentItem(title: $0.toString) }
    )
    XCTAssertEqual(sut.viewState.certificate, certificate)
  }

  func testDidReceiveConsentData_WhenCalledFromWorkflow_ThenUpdatesStateOnMainActor() async {
    sut.didReceiveConsentData(consentData)

    await waitUntil { !self.sut.viewState.isLoading }

    XCTAssertEqual(sut.viewState.certificate?.subjectName, "Test Provider")
    XCTAssertEqual(sut.viewState.consentItems.count, 3)
  }

  func testRequestConsentData_WhenNoInteractor_ThenShowsErrorWithoutFetchingPAR() async {
    sut = makeSUT(issuanceInteractor: nil)

    await sut.requestConsentData()

    XCTAssertTrue(sut.isErrorPopupVisible)
    verifyNoMoreInteractions(parInteractor)
  }

  func testRequestConsentData_WhenPARHasNoAuthorizeURL_ThenShowsErrorAndDoesNotPrepare() async {
    stub(parInteractor) { mock in
      when(mock.fetchPushAuthorisationRequest()).thenReturn(nil)
    }

    await sut.requestConsentData()

    XCTAssertTrue(sut.isErrorPopupVisible)
    verify(issuanceVerificationInteractor, never()).prepareAuthentication(tokenURL: any())
  }

  func testRequestConsentData_WhenNoInternet_ThenPresentsNoInternetDialog() async {
    stub(parInteractor) { mock in
      when(mock.fetchPushAuthorisationRequest()).thenThrow(NetworkError.noInternet)
    }

    await sut.requestConsentData()

    XCTAssertTrue(sut.noInternetDialog.isPresented)
    XCTAssertFalse(sut.isErrorPopupVisible)
    verify(issuanceVerificationInteractor, never()).prepareAuthentication(tokenURL: any())
  }

  func testRequestConsentData_WhenPARFailsWithMDVMServerError_ThenShowsErrorDialogWithCodeAndTraceID() async {
    stub(parInteractor) { mock in
      when(mock.fetchPushAuthorisationRequest()).thenThrow(MDVMError(backendError: .serverError(
        code: MDVMServerErrorCode.malformedKey,
        description: "",
        traceID: "trace-id"
      )))
    }

    await sut.requestConsentData()

    XCTAssertTrue(sut.isErrorPopupVisible)
    XCTAssertEqual(sut.errorPopupViewModel.errorCode, "MALFORMED_KEY")
    XCTAssertEqual(sut.errorPopupViewModel.traceId, "trace-id")
    XCTAssertNotNil(sut.errorPopupViewModel.onLogConsent)
    verify(issuanceVerificationInteractor, never()).prepareAuthentication(tokenURL: any())
  }

  func testRequestConsentData_WhenPARFailsWithMDVMUpdateRequired_ThenShowsNoPopup() async {
    stub(parInteractor) { mock in
      when(mock.fetchPushAuthorisationRequest()).thenThrow(MDVMError(backendError: .serverError(
        code: MDVMServerErrorCode.outdatedOSVersion,
        description: "",
        traceID: "trace-id"
      )))
    }

    await sut.requestConsentData()

    // The update required blocking screen is raised by MDVMInteractor, not by the consent screen
    XCTAssertFalse(sut.isErrorPopupVisible)
    verify(issuanceVerificationInteractor, never()).prepareAuthentication(tokenURL: any())
  }

  func testRequestConsentData_WhenRateLimited_ThenRetryIsLockedUntilRetryAfter() async {
    stub(parInteractor) { mock in
      when(mock.fetchPushAuthorisationRequest())
        .thenThrow(NetworkError.httpError(code: 429, data: nil, headers: ["Retry-After": "60"]))
    }
    let before = Date()

    await sut.requestConsentData()

    XCTAssertTrue(sut.isErrorPopupVisible)
    XCTAssertEqual(sut.errorPopupViewModel.title, LocalizableStringKey.globalTimeoutTooManyRequestsTitle.toString)
    let availableAt = try? XCTUnwrap(sut.errorPopupViewModel.primaryButtonAvailableAt)
    XCTAssertGreaterThanOrEqual(availableAt ?? .distantPast, before.addingTimeInterval(60))
    XCTAssertLessThanOrEqual(availableAt ?? .distantFuture, Date().addingTimeInterval(60))
    verify(issuanceVerificationInteractor, never()).prepareAuthentication(tokenURL: any())
  }

  func testRequestConsentData_WhenRateLimitedRetryTapped_ThenFetchesPARAgainWithoutLeaving() async {
    stub(parInteractor) { mock in
      when(mock.fetchPushAuthorisationRequest())
        .thenThrow(NetworkError.httpError(code: 429, data: nil, headers: ["Retry-After": "60"]))
    }
    await sut.requestConsentData()

    sut.errorPopupViewModel.onConfirm()
    XCTAssertFalse(sut.isErrorPopupVisible)
    await waitUntil { self.sut.isErrorPopupVisible }

    verify(parInteractor, times(2)).fetchPushAuthorisationRequest()
    verify(issuanceCancellationInteractor, never()).cancelIssuance(verificationInteractor: any())
    verify(router, never()).pop()
  }

  func testRequestConsentData_WhenRateLimitedWithoutRetryAfter_ThenRetryIsAvailableAtOnce() async {
    stub(parInteractor) { mock in
      when(mock.fetchPushAuthorisationRequest())
        .thenThrow(NetworkError.httpError(code: 429, data: nil, headers: nil))
    }

    await sut.requestConsentData()

    XCTAssertTrue(sut.isErrorPopupVisible)
    XCTAssertNil(sut.errorPopupViewModel.primaryButtonAvailableAt)
  }

  func testOnViewAppeared_WhenAuthenticationWasStoppedAfterConsent_ThenRequestsConsentDataAgain() async {
    stub(parInteractor) { mock in
      when(mock.fetchPushAuthorisationRequest()).thenReturn(nil)
    }
    stub(issuanceVerificationInteractor) { mock in
      when(mock.authenticationTokenURL.get).thenReturn(nil)
    }
    sut.onViewAppeared()
    await waitUntil { self.sut.isErrorPopupVisible }
    sut.isErrorPopupVisible = false
    sut.showConsentData(consentData)

    sut.onViewAppeared()
    await waitUntil { self.sut.isErrorPopupVisible }

    verify(parInteractor, times(2)).fetchPushAuthorisationRequest()
  }

  func testOnViewAppeared_WhenAuthenticationIsStillPrepared_ThenDoesNotRequestAgain() async {
    stub(parInteractor) { mock in
      when(mock.fetchPushAuthorisationRequest()).thenReturn(nil)
    }
    stub(issuanceVerificationInteractor) { mock in
      when(mock.authenticationTokenURL.get).thenReturn(URL(string: "https://issuer.example/authorize"))
    }
    sut.onViewAppeared()
    await waitUntil { self.sut.isErrorPopupVisible }
    sut.showConsentData(consentData)

    sut.onViewAppeared()
    await Task.yield()

    verify(parInteractor, times(1)).fetchPushAuthorisationRequest()
  }

  func testStopIssuanceFlow_WhenConsentDataIsLoading_ThenShowsError() async {
    sut.stopIssuanceFlow(with: nil)

    await waitUntil { self.sut.isErrorPopupVisible }

    XCTAssertTrue(sut.isErrorPopupVisible)
  }

  func testBackTapped_WhenCalled_ThenCancelsIssuanceAndPops() async {
    let cancelled = expectation(description: "Wait for the issuance to be cancelled")
    stub(issuanceCancellationInteractor) { mock in
      when(mock.cancelIssuance(verificationInteractor: any())).then { _ in cancelled.fulfill() }
    }
    stub(router) { mock in
      when(mock.pop()).thenDoNothing()
    }

    sut.backTapped()

    await fulfillment(of: [cancelled], timeout: 1)
    verify(router).pop()
  }

  func testGoToPIDIssuer_WhenCertificateIsShown_ThenPushesIssuerDetailsWithCertificate() {
    stub(router) { mock in
      when(mock.push(with: any())).thenDoNothing()
    }
    sut.showConsentData(consentData)

    sut.goToPidIssuer()

    let captor = ArgumentCaptor<AppRoute>()
    verify(router).push(with: captor.capture())
    guard case .featureIssuanceModule(.issuerDetailsView(let config)) = captor.value else {
      return XCTFail("Expected the issuer details to be pushed")
    }
    XCTAssertEqual((config as? UIConfig.IssuerDetailsViewConfig)?.certificate, certificate)
  }

  func testGoToPIDIssuer_WhenCertificateIsNotLoaded_ThenDoesNotNavigate() {
    sut.goToPidIssuer()

    verify(router, never()).push(with: any())
  }

  func testRejectButtonTapped_WhenCalled_ThenOpensRejectSheet() {
    XCTAssertFalse(sut.isRejectSheetOpen)

    sut.rejectButtonTapped()

    XCTAssertTrue(sut.isRejectSheetOpen)
  }

  func testRejectConfirmed_WhenCalled_WithDashboardOnBackStack_ThenClosesSheetAndLeavesFlow() {
    stub(router) { mock in
      when(mock.popTo(with: any())).thenDoNothing()
      when(mock.isScreenOnBackStack(with: any())).thenReturn(true)
    }

    sut.rejectButtonTapped()
    sut.rejectConfirmed()

    XCTAssertFalse(sut.isRejectSheetOpen)
    verify(router).popTo(with: any())
  }

  func testRejectConfirmed_WhenCalled_WithoutDashboardOnBackStack_ThenClosesSheetAndLeavesFlow() {
    stub(router) { mock in
      when(mock.push(with: any())).thenDoNothing()
      when(mock.isScreenOnBackStack(with: any())).thenReturn(false)
    }

    sut.rejectButtonTapped()
    sut.rejectConfirmed()

    XCTAssertFalse(sut.isRejectSheetOpen)
    verify(router).push(with: any())
  }

  private func makeSUT(issuanceInteractor: IssuanceVerificationInteractor?) -> IssuanceConsentViewModel<MockRouterHost> {
    IssuanceConsentViewModel(
      router: router,
      config: UIConfig.IssuanceConsentViewConfig(
        primaryRoute: .featureIssuanceModule(.issuanceAddDocument(config: NoConfig())),
        issuanceInteractor: issuanceInteractor
      ),
      issuanceCancellationInteractor: issuanceCancellationInteractor,
      parInteractor: parInteractor,
      connectivityMonitor: connectivityMonitor,
      analyticsController: MockAnalyticsController(),
      logger: nil
    )
  }

  private func waitUntil(_ condition: @escaping @MainActor () -> Bool) async {
    var attempts = 0
    while !condition() && attempts < 100 {
      await Task.yield()
      attempts += 1
    }
  }
}
