//
//  ConfirmationPopupViewModel.swift
//  feature-common
//

import SwiftUI
import Combine
import logic_ui
import logic_api
import logic_core
import logic_resources

public final class ConfirmationPopupViewModel: ObservableObject {
  @Published public var isVisible: Bool = false
  @Published public var title: String = ""
  @Published public var detail: String = ""
  public var errorCode: String = ""
  public var traceId: String = ""
  public var onLogConsent: ((String) -> Void)?

  var confirmButtonBackgroundColor: Color = DSColor.primary
  var infoIcon: Image?
  var titleIcon: Image?
  public var primaryButtontitle: String?
  public var primaryButtonTrailingIcon: Image?
  public var secondaryButtontitle: String?
  public var primaryAction: (() -> Void)?
  public var secondaryAction: (() -> Void)?

  public init() {}

  public func configure(
    title: String,
    detail: String,
    errorCode: String = "",
    traceId: String = "",
    onLogConsent: ((String) -> Void)? = nil,
    infoIcon: Image? = nil,
    titleIcon: Image? = nil,
    confirmButtonBackgroundColor: Color = DSColor.primary,
    primaryButtontitle: String? = nil,
    primaryButtonTrailingIcon: Image? = nil,
    secondaryButtontitle: String? = nil,
    primaryAction: (() -> Void)?,
    secondaryAction: (() -> Void)?
  ) {
    self.title = title
    self.detail = detail
    self.errorCode = errorCode
    self.traceId = traceId
    self.onLogConsent = onLogConsent
    self.infoIcon = infoIcon
    self.titleIcon = titleIcon
    self.confirmButtonBackgroundColor = confirmButtonBackgroundColor
    self.primaryAction = primaryAction
    self.secondaryAction = secondaryAction
    self.isVisible = true
    self.primaryButtontitle = primaryButtontitle
    self.primaryButtonTrailingIcon = primaryButtonTrailingIcon
    self.secondaryButtontitle = secondaryButtontitle
  }

  var displayedDetail: String {
    let showsDiagnosticReport = !traceId.isEmpty && onLogConsent != nil
    return showsDiagnosticReport && detail == LocalizableStringKey.globalErrorParagraph.toString
      ? LocalizableStringKey.globalErrorParagraphLogs.toString
      : detail
  }

  public func onConfirm() {
    primaryAction?()
    isVisible = false
  }

  public func onCancel() {
    secondaryAction?()
    isVisible = false
  }
  
  /// The single way to present a WPB / MDVM / RWSCA failure.
  public func configure(
    backendError: BackendError,
    analyticsTraceId: String = "",
    onLogConsent: ((String) -> Void)? = nil,
    primaryAction: @escaping () -> Void
  ) {
    let content = backendError.errorContent
    configure(
      title: content.title.toString,
      detail: content.paragraph.toString,
      errorCode: backendError.errorCode,
      traceId: backendError.traceId.isEmpty ? analyticsTraceId : backendError.traceId,
      onLogConsent: onLogConsent,
      titleIcon: content.icon.image,
      primaryButtontitle: content.primaryButtonTitle?.toString
        ?? LocalizableStringKey.globalErrorPrimaryButtonTitle.toString,
      primaryAction: primaryAction,
      secondaryAction: nil
    )
  }

  public func configureDefaultError(traceId: String = "", primaryAction: @escaping () -> Void ) {
    configure(
      title: LocalizableStringKey.globalErrorTitle.toString,
      detail: LocalizableStringKey.globalErrorParagraph.toString,
      errorCode: "",
      traceId: traceId,
      titleIcon: Theme.shared.image.errorIndicator,
      primaryButtontitle: LocalizableStringKey.globalErrorPrimaryButtonTitle.toString,
      primaryAction: primaryAction,
      secondaryAction: nil
    )
  }
}
