//
//  ConfirmationPopupViewModel+TransportFailure.swift
//  feature-common
//

import SwiftUI
import logic_api
import logic_business
import logic_core
import logic_resources
import logic_ui

public extension ErrorDialogIcon {
  var image: Image? {
    switch self {
    case .error: Theme.shared.image.errorIndicator
    case .info: Theme.shared.image.infoCircleImage.renderingMode(.template)
    case .warning: Theme.shared.image.warning
    case .none: nil
    }
  }
}

public extension ConfirmationPopupViewModel {

  func configure(
    transportFailure: TransportFailure,
    retry: (() -> Void)? = nil,
    dismiss: @escaping () -> Void,
    close: (() -> Void)? = nil,
    retryAfterCountdown: Bool = false,
    now: Date = Date()
  ) {
    let content = content(for: transportFailure)
    let isRateLimited = transportFailure.kind == .rateLimited
    let retriesAfterWait = isRateLimited && retryAfterCountdown
    let canRetry = retry != nil && (!isRateLimited || retriesAfterWait)
    let acknowledge = isRateLimited ? (close ?? dismiss) : dismiss
    let availableAt = canRetry && retriesAfterWait ? transportFailure.retryAfter.map(now.addingTimeInterval) : nil
    let offersExit = canRetry && retriesAfterWait
    configure(
      title: content.title.toString,
      detail: content.paragraph.toString,
      titleIcon: content.icon.image,
      primaryButtontitle: canRetry
        ? content.primaryButtonTitle?.toString
        : LocalizableStringKey.globalNoInternetErrorPrimButton.toString,
      secondaryButtontitle: offersExit ? LocalizableStringKey.globalCloseButton.toString : nil,
      primaryButtonAvailableAt: availableAt,
      primaryAction: canRetry ? retry : acknowledge,
      secondaryAction: offersExit ? acknowledge : nil
    )
  }

  func content(for failure: TransportFailure) -> RemoteErrorResponseStruct {
    switch failure.kind {
    case .rateLimited:
      return RemoteErrorResponseStruct(
        title: .globalTimeoutTooManyRequestsTitle,
        paragraph: Self.rateLimitParagraph(retryAfter: failure.retryAfter),
        primaryButtonTitle: .globalTryAgainButton,
        icon: .info
      )
    case .timeout, .unreachable:
      return RemoteErrorResponseStruct(
        title: .globalTimeoutSlowInternetErrorTitle,
        paragraph: .globalTimeoutSlowInternetErrorParagraph,
        primaryButtonTitle: .globalTimeoutSlowInternetErrorPrimButton,
        icon: .warning
      )
    }
  }

  static func rateLimitParagraph(retryAfter: TimeInterval?) -> LocalizableStringKey {
    guard let retryAfter, retryAfter > 0 else { return .globalTimeoutTooManyRequestsParagraphFallback }
    return .globalTimeoutTooManyRequestsParagraph([retryClock(retryAfter)])
  }

  static func retryClock(_ remaining: TimeInterval) -> String {
    let seconds = max(0, Int(remaining.rounded(.up)))
    return String(format: "%d:%02d", seconds / 60, seconds % 60)
  }
}
