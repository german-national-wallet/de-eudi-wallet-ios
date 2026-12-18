//
//  IllustratedNoticeUiConfig.swift
//  feature-common
//

import SwiftUI
import logic_ui
import logic_resources

public struct IllustratedNoticeUiConfig: UIConfigType {

  public enum PrimaryAction: Equatable, Sendable {
    case findBurgeramt
    case openAusweisApp
    case dismiss
  }

  public let title: LocalizableStringKey
  public let message: LocalizableStringKey
  public let illustration: Image?
  public let banner: LocalizableStringKey?
  public let primaryButtonTitle: LocalizableStringKey
  public let primaryAction: PrimaryAction
  public let secondaryButtonTitle: LocalizableStringKey?
  public let onSecondary: (@MainActor @Sendable () -> Void)?
  public let onClose: (@MainActor @Sendable () -> Void)?

  public var log: String {
    "title: \(title.toString), primaryAction: \(primaryAction)"
  }

  public init(
    title: LocalizableStringKey,
    message: LocalizableStringKey,
    illustration: Image? = nil,
    banner: LocalizableStringKey? = nil,
    primaryButtonTitle: LocalizableStringKey,
    primaryAction: PrimaryAction,
    secondaryButtonTitle: LocalizableStringKey? = nil,
    onSecondary: (@MainActor @Sendable () -> Void)? = nil,
    onClose: (@MainActor @Sendable () -> Void)? = nil
  ) {
    self.title = title
    self.message = message
    self.illustration = illustration
    self.banner = banner
    self.primaryButtonTitle = primaryButtonTitle
    self.primaryAction = primaryAction
    self.secondaryButtonTitle = secondaryButtonTitle
    self.onSecondary = onSecondary
    self.onClose = onClose
  }
}
