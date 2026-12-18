//
//  ConfirmationPopupViewModelTransportTests.swift
//  feature-common
//

import XCTest
import logic_api
import logic_core
import logic_resources
@testable import feature_common

@MainActor
final class ConfirmationPopupViewModelTransportTests: XCTestCase {

  private var sut: ConfirmationPopupViewModel!
  private var retries = 0
  private var dismissals = 0
  private let rateLimitedFor30Seconds = TransportFailure(
    kind: .rateLimited,
    source: .walletBackend,
    statusCode: 429,
    retryAfter: 30
  )

  override func setUp() {
    super.setUp()
    sut = ConfirmationPopupViewModel()
    retries = 0
    dismissals = 0
  }

  override func tearDown() {
    sut = nil
    super.tearDown()
  }

  func testConfigure_WhenTimedOut_ThenSlowInternetCopyWithRetry() {
    configure(.init(kind: .timeout, source: .walletBackend))

    XCTAssertTrue(sut.isVisible)
    XCTAssertEqual(sut.title, LocalizableStringKey.globalTimeoutSlowInternetErrorTitle.toString)
    XCTAssertEqual(sut.detail, LocalizableStringKey.globalTimeoutSlowInternetErrorParagraph.toString)
    XCTAssertEqual(sut.primaryButtontitle, LocalizableStringKey.globalTimeoutSlowInternetErrorPrimButton.toString)
    XCTAssertNil(sut.secondaryButtontitle)
    XCTAssertNotNil(sut.titleIcon)

    sut.onConfirm()

    XCTAssertEqual(retries, 1)
    XCTAssertEqual(dismissals, 0)
    XCTAssertFalse(sut.isVisible)
  }

  func testConfigure_WhenUnreachable_ThenSameCopyAsTimeout() {
    configure(.init(kind: .unreachable, source: .walletBackend, statusCode: 504))

    XCTAssertEqual(sut.title, LocalizableStringKey.globalTimeoutSlowInternetErrorTitle.toString)
    XCTAssertEqual(sut.primaryButtontitle, LocalizableStringKey.globalTimeoutSlowInternetErrorPrimButton.toString)
  }

  func testConfigure_WhenRateLimited_ThenGotItOnlyDismisses() {
    configure(.init(kind: .rateLimited, source: .walletBackend, statusCode: 429, retryAfter: 600))

    XCTAssertEqual(sut.title, LocalizableStringKey.globalTimeoutTooManyRequestsTitle.toString)
    XCTAssertEqual(sut.primaryButtontitle, LocalizableStringKey.globalNoInternetErrorPrimButton.toString)
    XCTAssertNil(sut.secondaryButtontitle)
    XCTAssertEqual(sut.detail, LocalizableStringKey.globalTimeoutTooManyRequestsParagraph(["10:00"]).toString)

    sut.onConfirm()

    XCTAssertEqual(dismissals, 1)
    XCTAssertEqual(retries, 0)
  }

  func testRetryClock_ThenUsesMinutesAndPaddedSecondsRoundedUp() {
    XCTAssertEqual(ConfirmationPopupViewModel.retryClock(30.2), "0:31")
    XCTAssertEqual(ConfirmationPopupViewModel.retryClock(241), "4:01")
    XCTAssertEqual(ConfirmationPopupViewModel.retryClock(-3), "0:00")
  }

  func testRateLimitParagraph_WhenRetryAfter_ThenTryAgainInTheWait() {
    XCTAssertEqual(
      ConfirmationPopupViewModel.rateLimitParagraph(retryAfter: 90),
      .globalTimeoutTooManyRequestsParagraph(["1:30"])
    )
  }

  func testRateLimitParagraph_WhenNoUsableRetryAfter_ThenTryAgainLater() {
    let fallback = LocalizableStringKey.globalTimeoutTooManyRequestsParagraphFallback
    XCTAssertEqual(ConfirmationPopupViewModel.rateLimitParagraph(retryAfter: nil), fallback)
    XCTAssertEqual(ConfirmationPopupViewModel.rateLimitParagraph(retryAfter: 0), fallback)
  }

  // MARK: - Retry-After countdown (opt-in)

  func testConfigure_WhenRateLimitedWithCountdown_ThenRetryUnlocksAfterRetryAfter() {
    let now = Date()
    configureWithCountdown(rateLimitedFor30Seconds, now: now)

    XCTAssertEqual(sut.title, LocalizableStringKey.globalTimeoutTooManyRequestsTitle.toString)
    XCTAssertEqual(sut.primaryButtontitle, LocalizableStringKey.globalTryAgainButton.toString)
    XCTAssertEqual(sut.primaryButtonAvailableAt, now.addingTimeInterval(30))

    sut.onConfirm()

    XCTAssertEqual(retries, 1)
    XCTAssertEqual(dismissals, 0)
  }

  func testConfigure_WhenRateLimitedWithCountdown_ThenGotItLeavesWhileTheRetryIsLocked() {
    configureWithCountdown(rateLimitedFor30Seconds, now: Date())

    XCTAssertEqual(sut.secondaryButtontitle, LocalizableStringKey.globalCloseButton.toString)

    sut.onCancel()

    XCTAssertEqual(dismissals, 1)
    XCTAssertEqual(retries, 0)
    XCTAssertFalse(sut.isVisible)
  }

  func testConfigure_WhenRateLimitedWithCountdownAndClose_ThenGotItOnlyCloses() {
    var closes = 0
    sut.configure(
      transportFailure: rateLimitedFor30Seconds,
      retry: { [weak self] in self?.retries += 1 },
      dismiss: { [weak self] in self?.dismissals += 1 },
      close: { closes += 1 },
      retryAfterCountdown: true
    )

    sut.onCancel()

    XCTAssertEqual(closes, 1)
    XCTAssertEqual(dismissals, 0)
    XCTAssertEqual(retries, 0)
  }

  func testConfigure_WhenRateLimitedWithoutCountdown_ThenNoSecondaryButton() {
    configure(rateLimitedFor30Seconds)

    XCTAssertNil(sut.secondaryButtontitle)
    XCTAssertNil(sut.secondaryAction)
  }

  func testConfigure_WhenRateLimitedWithCountdownButNoRetryAfter_ThenRetryIsAvailableAtOnce() {
    configureWithCountdown(.init(kind: .rateLimited, source: .walletBackend, statusCode: 429), now: Date())

    XCTAssertNil(sut.primaryButtonAvailableAt)
    XCTAssertEqual(sut.detail, LocalizableStringKey.globalTimeoutTooManyRequestsParagraphFallback.toString)

    sut.onConfirm()

    XCTAssertEqual(retries, 1)
  }

  func testConfigure_WhenRateLimitedWithCountdownButNoRetryAction_ThenGotItIsNeverLocked() {
    sut.configure(
      transportFailure: rateLimitedFor30Seconds,
      dismiss: { [weak self] in self?.dismissals += 1 },
      retryAfterCountdown: true
    )

    XCTAssertNil(sut.primaryButtonAvailableAt)
    // The only button already leaves, so no second exit is added.
    XCTAssertNil(sut.secondaryButtontitle)

    sut.onConfirm()

    XCTAssertEqual(dismissals, 1)
  }

  func testConfigure_WhenTimedOutWithCountdown_ThenNothingIsLocked() {
    configureWithCountdown(.init(kind: .timeout, source: .walletBackend, retryAfter: 30), now: Date())

    XCTAssertNil(sut.primaryButtonAvailableAt)
  }

  func testConfigure_WhenReconfiguredWithoutCountdown_ThenTheLockIsCleared() {
    configureWithCountdown(rateLimitedFor30Seconds, now: Date())

    configure(rateLimitedFor30Seconds)

    XCTAssertNil(sut.primaryButtonAvailableAt)
  }

  func testConfigureBackendError_ThenTitleIconComesFromTheContentModel() {
    sut.configure(backendError: .unknown) {}

    XCTAssertEqual(BackendError.unknown.errorContent.icon, .error)
    XCTAssertNotNil(sut.titleIcon)
    XCTAssertEqual(sut.title, LocalizableStringKey.globalErrorTitle.toString)
  }

  func testConfigure_WhenTimedOutWithoutRetry_ThenGotItOnlyDismisses() {
    sut.configure(transportFailure: .init(kind: .timeout, source: .openID4VCI)) { [weak self] in self?.dismissals += 1 }

    XCTAssertEqual(sut.title, LocalizableStringKey.globalTimeoutSlowInternetErrorTitle.toString)
    XCTAssertEqual(sut.primaryButtontitle, LocalizableStringKey.globalNoInternetErrorPrimButton.toString)
    XCTAssertNil(sut.secondaryButtontitle)

    sut.onConfirm()

    XCTAssertEqual(dismissals, 1)
    XCTAssertEqual(retries, 0)
  }

  func testConfigure_WhenRateLimitedWithoutRetry_ThenGotItStillDismisses() {
    let failure = TransportFailure(kind: .rateLimited, source: .openID4VCI, statusCode: 429)
    sut.configure(transportFailure: failure) { [weak self] in self?.dismissals += 1 }

    XCTAssertEqual(sut.primaryButtontitle, LocalizableStringKey.globalNoInternetErrorPrimButton.toString)

    sut.onConfirm()

    XCTAssertEqual(dismissals, 1)
  }

  func testConfigure_WhenRateLimitedWithClose_ThenGotItOnlyCloses() {
    var closes = 0
    sut.configure(
      transportFailure: .init(kind: .rateLimited, source: .openID4VCI, statusCode: 429),
      retry: { [weak self] in self?.retries += 1 },
      dismiss: { [weak self] in self?.dismissals += 1 },
      close: { closes += 1 }
    )

    sut.onConfirm()

    XCTAssertEqual(closes, 1)
    XCTAssertEqual(dismissals, 0)
    XCTAssertEqual(retries, 0)
  }

  func testConfigure_WhenTimedOutWithClose_ThenGotItStillDismisses() {
    var closes = 0
    sut.configure(
      transportFailure: .init(kind: .timeout, source: .openID4VCI),
      dismiss: { [weak self] in self?.dismissals += 1 },
      close: { closes += 1 }
    )

    sut.onConfirm()

    XCTAssertEqual(dismissals, 1)
    XCTAssertEqual(closes, 0)
  }

  // MARK: - Releasing the actions once answered

  func testOnConfirm_ThenReleasesBothActionsAndTheCountdown() {
    configureWithCountdown(rateLimitedFor30Seconds, now: Date())

    sut.onConfirm()
    sut.onConfirm()

    XCTAssertEqual(retries, 1, "a second tap must not retry again")
    XCTAssertNil(sut.primaryAction)
    XCTAssertNil(sut.secondaryAction)
    XCTAssertNil(sut.primaryButtonAvailableAt)
  }

  func testOnCancel_ThenReleasesWhatTheRetryCaptured() {
    weak var capturedByRetry: CapturedSecret?
    do {
      let secret = CapturedSecret()
      capturedByRetry = secret
      sut.configure(
        transportFailure: rateLimitedFor30Seconds,
        retry: { _ = secret },
        dismiss: { [weak self] in self?.dismissals += 1 },
        retryAfterCountdown: true
      )
    }
    XCTAssertNotNil(capturedByRetry, "the retry keeps it while the dialog can still retry")

    sut.onCancel()

    XCTAssertEqual(dismissals, 1)
    XCTAssertNil(capturedByRetry)
    XCTAssertNil(sut.primaryAction)
    XCTAssertNil(sut.secondaryAction)
  }

  func testOnConfirm_WhenTheActionPresentsTheNextDialog_ThenTheNextDialogStays() {
    sut.configure(
      transportFailure: .init(kind: .timeout, source: .walletBackend),
      retry: { [weak self] in self?.configure(.init(kind: .unreachable, source: .walletBackend)) },
      dismiss: {}
    )

    sut.onConfirm()

    XCTAssertTrue(sut.isVisible)
    XCTAssertNotNil(sut.primaryAction)
  }

  private func configure(_ failure: TransportFailure) {
    sut.configure(
      transportFailure: failure,
      retry: { [weak self] in self?.retries += 1 },
      dismiss: { [weak self] in self?.dismissals += 1 }
    )
  }

  private func configureWithCountdown(_ failure: TransportFailure, now: Date) {
    sut.configure(
      transportFailure: failure,
      retry: { [weak self] in self?.retries += 1 },
      dismiss: { [weak self] in self?.dismissals += 1 },
      retryAfterCountdown: true,
      now: now
    )
  }
}

/// Stands in for a value (e.g. an entered PIN) that a retry closure captures.
private final class CapturedSecret {}
