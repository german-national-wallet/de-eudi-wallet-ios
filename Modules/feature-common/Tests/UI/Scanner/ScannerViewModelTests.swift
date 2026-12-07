//
//  ScannerViewModelTests.swift
//  feature-common
//
//  Created by Ameen Qadri on 16.11.26.
//

import XCTest
import Cuckoo
import logic_api
import logic_business
import logic_core
import logic_resources
@testable import logic_ui
@testable import feature_common
@testable import feature_test

@MainActor
final class ScannerViewModelTests: XCTestCase {

  private let credentialOfferUrl = "openid-credential-offer://?credential_offer_uri=https%3A%2F%2Fissuer.example%2Foffer"
  private let presentationUrl = "openid4vp://authorize?client_id=verifier.example&request_uri=https%3A%2F%2Fverifier.example%2Frequest"
  private let externalUrl = "https://attacker.example"

  private var router: MockRouterHost!
  private var interactor: MockScannerInteractor!
  private var deepLinkController: MockDeepLinkController!
  private var prefsController: InvalidPinPrefsController!
  private var sut: ScannerViewModel<MockRouterHost>!

  override func setUp() {
    super.setUp()

    router = MockRouterHost()
    interactor = MockScannerInteractor()
    deepLinkController = MockDeepLinkController()
    prefsController = InvalidPinPrefsController()
    sut = ScannerViewModel(
      config: ScannerUiConfig(flow: .presentation),
      router: router,
      interactor: interactor,
      deepLinkController: deepLinkController,
      prefsController: prefsController
    )
  }

  override func tearDown() {
    sut = nil
    prefsController = nil
    deepLinkController = nil
    interactor = nil
    router = nil

    super.tearDown()
  }

  func testInit_WhenCreated_ThenAllowsScanningWithoutBannerOrError() {
    XCTAssertTrue(sut.viewState.allowScanning)
    XCTAssertFalse(sut.viewState.showInformativeText)
    XCTAssertNil(sut.viewState.error)
  }

  func testOnResult_WhenQrCodeIsNotAUrl_ThenShowsBannerAndKeepsScanning() async {
    stubValidation(isValid: false)

    sut.onResult(scanResult: "not a url")
    await waitUntil { self.sut.viewState.showInformativeText }

    XCTAssertTrue(sut.viewState.showInformativeText)
    XCTAssertTrue(sut.viewState.allowScanning)
    verify(router, never()).push(with: any())
  }

  func testOnResult_WhenUrlHasUnsupportedScheme_ThenShowsBannerAndDoesNotStartSession() async {
    stubValidation(isValid: true)
    stubDeepLink(externalUrl, action: .external)

    sut.onResult(scanResult: externalUrl)
    await waitUntil { self.sut.viewState.showInformativeText }

    XCTAssertTrue(sut.viewState.showInformativeText)
    XCTAssertTrue(sut.viewState.allowScanning)
    verify(interactor, never()).startCrossDevicePresentation(scanResult: any())
    verify(router, never()).push(with: any())
  }

  func testOnResult_WhenCredentialOfferScannedFromPresentationScanner_ThenOpensCredentialOffer() async {
    stubValidation(isValid: true)
    stubDeepLink(credentialOfferUrl, action: .credential_offer)
    let pushed = stubPush()

    sut.onResult(scanResult: credentialOfferUrl)
    await fulfillment(of: [pushed], timeout: 1)

    let route = capturePushedRoute()
    guard case .featureIssuanceModule(.credentialOfferConsentView) = route else {
      return XCTFail("Expected the credential offer consent to be pushed")
    }
    verify(interactor, never()).startCrossDevicePresentation(scanResult: any())
    XCTAssertFalse(sut.viewState.showInformativeText)
  }

  func testOnResult_WhenPresentationRequestScanned_ThenOpensRelyingPartyInfo() async {
    stubValidation(isValid: true)
    stubDeepLink(presentationUrl, action: .openid4vp)
    stubPresentationSession()
    let pushed = stubPush()

    sut.onResult(scanResult: presentationUrl)
    await fulfillment(of: [pushed], timeout: 1)

    guard case .featurePresentationModule(.presentationRPInfo) = capturePushedRoute() else {
      return XCTFail("Expected the relying party info to be pushed")
    }
    verify(interactor).startCrossDevicePresentation(scanResult: presentationUrl)
  }

  func testOnResult_WhenPresentationRequestScannedWithBlockedPin_ThenOpensPinRetryCounter() async {
    prefsController.invalidPinResponse = makeInvalidPinResponse(code: RWSCAServerErrorCode.accountLocked)
    stubValidation(isValid: true)
    stubDeepLink(presentationUrl, action: .openid4vp)
    stubPresentationSession()
    let pushed = stubPush()

    sut.onResult(scanResult: presentationUrl)
    await fulfillment(of: [pushed], timeout: 1)

    guard case .featurePresentationModule(.pinRetryCounterView) = capturePushedRoute() else {
      return XCTFail("Expected the PIN retry counter to be pushed")
    }
  }

  func testOnResult_WhenPresentationRequestScannedDuringPinCooldown_ThenOpensPinRetryCounter() async {
    prefsController.invalidPinResponse = makeInvalidPinResponse(
      code: "WRONG_PIN",
      tryAllowedAfter: futureTimestamp()
    )
    stubValidation(isValid: true)
    stubDeepLink(presentationUrl, action: .openid4vp)
    stubPresentationSession()
    let pushed = stubPush()

    sut.onResult(scanResult: presentationUrl)
    await fulfillment(of: [pushed], timeout: 1)

    guard case .featurePresentationModule(.pinRetryCounterView) = capturePushedRoute() else {
      return XCTFail("Expected the PIN retry counter to be pushed")
    }
  }

  func testOnResult_WhenScanIsInProgress_ThenIgnoresFurtherScans() async {
    stubValidation(isValid: true)
    stubDeepLink(credentialOfferUrl, action: .credential_offer)
    let pushed = stubPush()

    sut.onResult(scanResult: credentialOfferUrl)
    sut.onResult(scanResult: credentialOfferUrl)
    await fulfillment(of: [pushed], timeout: 1)

    verify(interactor, times(1)).validateForm(form: any())
    verify(router, times(1)).push(with: any())
  }

  func testOnError_WhenCameraFails_ThenShowsCameraAccessError() {
    sut.onError()

    guard case .cameraError = sut.viewState.error else {
      return XCTFail("Expected the camera access error")
    }
  }

  func testPop_WhenCloseTapped_ThenPopsScanner() {
    stub(router) { mock in
      when(mock.pop()).thenDoNothing()
    }

    sut.pop()

    verify(router).pop()
  }

  private func stubValidation(isValid: Bool) {
    stub(interactor) { mock in
      when(mock.validateForm(form: any())).thenReturn(FormValidationResult(isValid: isValid))
    }
  }

  private func stubDeepLink(_ link: String, action: DeepLink.Action) {
    let url = URL(string: link)!
    let components = URLComponents(url: url, resolvingAgainstBaseURL: true)!
    stub(deepLinkController) { mock in
      when(mock.hasDeepLink(url: any()))
        .thenReturn(DeepLink.Executable(link: components, plainUrl: url, action: action))
    }
  }

  private func stubPresentationSession() {
    stub(interactor) { mock in
      when(mock.startCrossDevicePresentation(scanResult: any()))
        .thenReturn(MockRemoteSessionCoordinator(session: Constants.mockPresentationSession))
    }
  }

  private func stubPush() -> XCTestExpectation {
    let pushed = expectation(description: "route pushed")
    stub(router) { mock in
      when(mock.push(with: any())).then { _ in pushed.fulfill() }
    }
    return pushed
  }

  private func capturePushedRoute() -> AppRoute? {
    let captor = ArgumentCaptor<AppRoute>()
    verify(router).push(with: captor.capture())
    return captor.value
  }

  private func makeInvalidPinResponse(code: String, tryAllowedAfter: String? = nil) -> InvalidPasswordResponse {
    InvalidPasswordResponse(
      code: code,
      message: nil,
      timestamp: "",
      traceId: "",
      tryAllowedAfter: tryAllowedAfter
    )
  }

  private func futureTimestamp() -> String {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter.string(from: Date().addingTimeInterval(3600))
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

private final class InvalidPinPrefsController: PrefsControllerStub, @unchecked Sendable {

  var invalidPinResponse: InvalidPasswordResponse?

  override func getObject<T: Decodable>(forKey key: Prefs.Key, as type: T.Type) -> T? {
    guard key == .invalidPinResponse else { return nil }
    return invalidPinResponse as? T
  }
}
