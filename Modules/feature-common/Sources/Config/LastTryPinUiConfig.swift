//
//  LastTryPinUiConfig.swift
//  feature-common
//

import SwiftUI
import logic_ui
import logic_resources

public struct LastTryPinUiConfig: UIConfigType {

  public enum InfoSheet: Sendable {
    case cardPin(onSetCardPin: @MainActor @Sendable () -> Void)
    case transportPin
  }

  public let title: LocalizableStringKey
  public let paragraph: LocalizableStringKey
  public let illustration: Image
  public let illustrationAccessibilityLabel: LocalizableStringKey?
  public let illustrationLayout: IntroConfig.IllustrationLayout
  public let primaryButtonTitle: LocalizableStringKey
  public let secondaryButtonTitle: LocalizableStringKey
  public let infoSheet: InfoSheet
  public let onPrimary: @MainActor @Sendable () -> Void
  public let onClose: @MainActor @Sendable () -> Void

  public var log: String {
    "title: \(title.toString)"
  }

  public init(
    title: LocalizableStringKey,
    paragraph: LocalizableStringKey,
    illustration: Image,
    illustrationAccessibilityLabel: LocalizableStringKey? = nil,
    illustrationLayout: IntroConfig.IllustrationLayout,
    primaryButtonTitle: LocalizableStringKey,
    secondaryButtonTitle: LocalizableStringKey,
    infoSheet: InfoSheet,
    onPrimary: @escaping @MainActor @Sendable () -> Void,
    onClose: @escaping @MainActor @Sendable () -> Void
  ) {
    self.title = title
    self.paragraph = paragraph
    self.illustration = illustration
    self.illustrationAccessibilityLabel = illustrationAccessibilityLabel
    self.illustrationLayout = illustrationLayout
    self.primaryButtonTitle = primaryButtonTitle
    self.secondaryButtonTitle = secondaryButtonTitle
    self.infoSheet = infoSheet
    self.onPrimary = onPrimary
    self.onClose = onClose
  }

  public static func cardPin(
    onPrimary: @escaping @MainActor @Sendable () -> Void,
    onSetCardPin: @escaping @MainActor @Sendable () -> Void,
    onClose: @escaping @MainActor @Sendable () -> Void
  ) -> LastTryPinUiConfig {
    LastTryPinUiConfig(
      title: .pidCardPinLastRetryIntroTitle,
      paragraph: .pidCardPinLastRetryIntroParagraph,
      illustration: Theme.shared.image.pinCodeAsset,
      illustrationLayout: .fixed(width: 214, height: 154),
      primaryButtonTitle: .pidCardPinLastRetryIntroPrimButton,
      secondaryButtonTitle: .pidCardPinLastRetryIntroSecButton,
      infoSheet: .cardPin(onSetCardPin: onSetCardPin),
      onPrimary: onPrimary,
      onClose: onClose
    )
  }

  public static func transportPin(
    onPrimary: @escaping @MainActor @Sendable () -> Void,
    onClose: @escaping @MainActor @Sendable () -> Void
  ) -> LastTryPinUiConfig {
    LastTryPinUiConfig(
      title: .eidSetupOneTimeLastRetryIntroTitle,
      paragraph: .eidSetupOneTimeLastRetryIntroParagraph,
      illustration: Theme.shared.image.transportPinLastTry,
      illustrationAccessibilityLabel: .eidSetupOneTimeLastRetryIntroImageA11y,
      illustrationLayout: .fill,
      primaryButtonTitle: .eidSetupOneTimeLastRetryIntroPrimButton,
      secondaryButtonTitle: .eidSetupOneTimeLastRetryIntroSecButton,
      infoSheet: .transportPin,
      onPrimary: onPrimary,
      onClose: onClose
    )
  }
}
