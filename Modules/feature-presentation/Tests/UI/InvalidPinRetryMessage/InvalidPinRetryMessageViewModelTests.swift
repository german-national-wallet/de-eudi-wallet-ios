//
//  InvalidPinRetryMessageViewModelTests.swift
//  InvalidPinRetryMessageViewModelTests
//
//  Created by Tamas Dancsi  on 05.05.26.
//

import XCTest
import Cuckoo
import logic_api
import logic_resources
import logic_ui
import feature_common
@testable import feature_presentation

@MainActor
final class InvalidPinRetryMessageViewModelTests: XCTestCase {

  private var router: MockRouterHost!
  private var pidRevokeInteractor: MockPIDRevokeInteractor!
  private var prefsController: MockPrefsController!
  private var deepLinkController: MockDeepLinkController!

  override func setUp() {
    super.setUp()

    router = MockRouterHost()
    pidRevokeInteractor = MockPIDRevokeInteractor()
    prefsController = MockPrefsController()
    deepLinkController = MockDeepLinkController()
  }

  override func tearDown() {
    deepLinkController = nil
    prefsController = nil
    pidRevokeInteractor = nil
    router = nil

    super.tearDown()
  }

  func testInit_WhenPINIsBlocked_ThenShowsBlockedUserState() {
    let sut = makeSUT(
      invalidPasswordResponse: .init(
        code: RWSCAServerErrorCode.accountLocked,
        message: nil,
        timestamp: "2026-05-05T10:00:00Z",
        traceId: "trace-id",
        tryCounter: 0
      )
    )

    XCTAssertFalse(sut.showCounterView)
    XCTAssertTrue(sut.showBlockedUserButtons)
    XCTAssertNotNil(sut.warningMessage)
    XCTAssertEqual(sut.titleKey, .pidPresentationRetryCounterLockedTitle)
  }

  func testInit_WhenPINIsNotBlocked_ThenKeepsConfiguredTitle() {
    let sut = makeSUT(
      invalidPasswordResponse: .init(
        code: "WRONG_PIN",
        message: nil,
        timestamp: "2026-05-05T10:00:00Z",
        traceId: "trace-id",
        tryAllowedAfter: nil,
        tryCounter: 2
      )
    )

    XCTAssertFalse(sut.showBlockedUserButtons)
    XCTAssertEqual(sut.titleKey, .walletPinMultipleWrongEntry)
  }

  func testSendUserToDashboard_WhenCalled_ThenReturnsToStartup() {
    let sut = makeSUT()
    stub(router) { mock in
      when(mock.popTo(with: any())).thenDoNothing()
    }

    sut.sendUserToDashboard()

    verify(router).popTo(with: any())
  }

  func testRequestPidDeletion_WhenCalled_ThenShowsDeletePidPopupWithoutNavigating() {
    let sut = makeSUT()

    sut.requestPidDeletion(navigatingTo: .addDocument)

    XCTAssertEqual(sut.showDeletePidPopupDestination, .addDocument)
    XCTAssertEqual(sut.deletePidPopupViewModel.title, LocalizableStringKey.pidInspectionDialogDeletePidTitle.toString)
    XCTAssertEqual(
      sut.deletePidPopupViewModel.secondaryButtontitle,
      LocalizableStringKey.pidInspectionDialogDeletePidSecButton.toString
    )
    verify(router, times(0)).popTo(with: any())
    verify(router, times(0)).push(with: any())
  }

  func testDeletePidPopupClose_WhenTapped_ThenHidesPopupWithoutDeleting() {
    let sut = makeSUT()
    sut.requestPidDeletion(navigatingTo: .overview)

    sut.deletePidPopupViewModel.secondaryAction?()

    XCTAssertNil(sut.showDeletePidPopupDestination)
    verify(pidRevokeInteractor, times(0)).deletePIDFromWallet()
  }

  func testResetWallet_WhenAddDocumentRequested_ThenOpensOnboardingCardOnTopOfDashboard() async {
    let sut = makeSUT()
    stubSuccessfulDeletion()
    stubRouter(isDashboardOnBackStack: true)
    sut.requestPidDeletion(navigatingTo: .addDocument)

    await sut.resetWallet()

    verify(pidRevokeInteractor).deletePIDFromWallet()
    verify(deepLinkController).setDeeplinkFlowFlag(equal(to: false))
    verify(router).popTo(with: equal(to: AppRoute.featureDashboardModule(.dashboard)))
    let captor = ArgumentCaptor<AppRoute>()
    verify(router).push(with: captor.capture())
    guard case .featureIssuanceModule(.issuanceOnboardingCardView) = captor.value else {
      return XCTFail("Expected the \"Before you start\" onboarding card")
    }
    XCTAssertNil(sut.showDeletePidPopupDestination)
  }

  func testResetWallet_WhenAddDocumentRequestedWithoutDashboard_ThenPushesDashboardThenOnboardingCard() async {
    let sut = makeSUT()
    stubSuccessfulDeletion()
    stubRouter(isDashboardOnBackStack: false)
    sut.requestPidDeletion(navigatingTo: .addDocument)

    await sut.resetWallet()

    let captor = ArgumentCaptor<AppRoute>()
    verify(router, times(2)).push(with: captor.capture())
    XCTAssertEqual(captor.allValues, [
      .featureDashboardModule(.dashboard),
      .featureIssuanceModule(.issuanceOnboardingCardView)
    ])
    verify(router, times(0)).popTo(with: any())
  }

  func testResetWallet_WhenOverviewRequested_ThenReturnsToDashboardOnly() async {
    let sut = makeSUT()
    stubSuccessfulDeletion()
    stubRouter(isDashboardOnBackStack: true)
    sut.requestPidDeletion(navigatingTo: .overview)

    await sut.resetWallet()

    verify(router).popTo(with: equal(to: AppRoute.featureDashboardModule(.dashboard)))
    verify(router, times(0)).push(with: any())
    XCTAssertNil(sut.showDeletePidPopupDestination)
  }

  func testResetWallet_WhenNoDestination_ThenReturnsToDashboard() async {
    let sut = makeSUT()
    stubSuccessfulDeletion()
    stubRouter(isDashboardOnBackStack: true)

    await sut.resetWallet()

    verify(router).popTo(with: equal(to: AppRoute.featureDashboardModule(.dashboard)))
    verify(router, times(0)).push(with: any())
  }

  func testResetWallet_WhenDeletePIDFails_ThenDoesNotClearFlagOrNavigate() async {
    struct DeleteError: Error {}
    let sut = makeSUT()
    stub(pidRevokeInteractor) { mock in
      when(mock.deletePIDFromWallet()).thenThrow(DeleteError())
    }
    sut.requestPidDeletion(navigatingTo: .addDocument)

    await sut.resetWallet()

    verify(pidRevokeInteractor).deletePIDFromWallet()
    verify(deepLinkController, times(0)).setDeeplinkFlowFlag(any())
    verify(router, times(0)).popTo(with: any())
    verify(router, times(0)).push(with: any())
    XCTAssertNil(sut.showDeletePidPopupDestination)
  }

  private func makeSUT(
    invalidPasswordResponse: InvalidPasswordResponse? = nil
  ) -> InvalidPinRetryMessageViewModel<MockRouterHost> {
    InvalidPinRetryMessageViewModel(
      router: router,
      config: UIConfig.InvalidPinRetryMessageConfig(
        mainTitle: .walletPinMultipleWrongEntry,
        retryMessage: .walletPinTryAgainIn,
        primaryButtonTitle: .walletPinForgotten,
        invalidPasswordResponse: invalidPasswordResponse
      ),
      pidRevokeInteractor: pidRevokeInteractor,
      prefsController: prefsController,
      deepLinkController: deepLinkController
    )
  }

  private func stubSuccessfulDeletion() {
    stub(pidRevokeInteractor) { mock in
      when(mock.deletePIDFromWallet()).thenDoNothing()
    }
    stub(deepLinkController) { mock in
      when(mock.setDeeplinkFlowFlag(any())).thenDoNothing()
    }
  }

  private func stubRouter(isDashboardOnBackStack: Bool) {
    stub(router) { mock in
      when(mock.isScreenOnBackStack(with: any())).thenReturn(isDashboardOnBackStack)
      when(mock.popTo(with: any())).thenDoNothing()
      when(mock.push(with: any())).thenDoNothing()
    }
  }
}
