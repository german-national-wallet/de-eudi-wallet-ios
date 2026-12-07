//
//  ErrorDiagnosticsViews.swift
//  feature-common
//

import SwiftUI
import logic_ui
import logic_core
import logic_resources

public struct TechnicalErrorDetailsView: View {
  let errorCode: String
  let traceId: String

  @State private var isExpanded = false
  @State private var isCopied = false

  public init(errorCode: String, traceId: String) {
    self.errorCode = errorCode
    self.traceId = traceId
  }

  public var body: some View {
    if !errorCode.isEmpty || !traceId.isEmpty {
      VStack(alignment: .leading, spacing: DSStyle.Spacers.SPACING_SMALL) {
        Button {
          withAnimation { isExpanded.toggle() }
        } label: {
          HStack {
            Text(.globalErrorDropdownTitle)
              .font(DSTypography.Label.large)
              .foregroundStyle(DSColor.onSurface)
            Spacer()
            (isExpanded ? Theme.shared.image.chevronUp : Theme.shared.image.chevronDown)
              .foregroundStyle(DSColor.onSurfaceVariant)
          }
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("errorTechnicalDetailsToggle")

        if isExpanded {
          if !errorCode.isEmpty {
            detailRow(label: .globalErrorCodeTitle, value: errorCode)
          }
          if !traceId.isEmpty {
            detailRow(label: .globalTraceIdTitle, value: traceId)
          }
          Button(action: copy) {
            HStack(spacing: DSStyle.Spacers.SPACING_SMALL) {
              Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
              Text(.globalCopyCodeIdButtonTitle)
            }
            .font(DSTypography.Label.large)
            .foregroundStyle(DSColor.onSurface)
            .frame(maxWidth: .infinity)
            .padding(.vertical, DSStyle.Spacers.SPACING_SMALL)
          }
          .buttonStyle(.plain)
          .accessibilityIdentifier("errorCopyCodeAndIdButton")
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  private func detailRow(label: LocalizableStringKey, value: String) -> some View {
    VStack(alignment: .leading, spacing: DSStyle.Spacers.SPACING_EXTRA_SMALL) {
      Text(verbatim: "\(label.toString):")
      Text(value)
        .textSelection(.enabled)
    }
    .font(DSTypography.Body.medium)
    .foregroundStyle(DSColor.onSurfaceVariant)
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityElement(children: .combine)
  }

  private func copy() {
    UIPasteboard.general.string = [
      errorCode.isEmpty ? nil : "\(LocalizableStringKey.globalErrorCodeTitle.toString): \(errorCode)",
      traceId.isEmpty ? nil : "\(LocalizableStringKey.globalTraceIdTitle.toString): \(traceId)"
    ]
      .compactMap { $0 }
      .joined(separator: "\n")
    isCopied = true
    UIAccessibility.post(
      notification: .announcement,
      argument: LocalizableStringKey.settingsRevocationKeyCopiedButton.toString
    )
    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
      isCopied = false
    }
  }
}

public struct ErrorSupportButtons: View {
  let traceId: String
  let onSendReport: ((String) -> Void)?

  @State private var isSupportFormPresented = false
  @State private var sentTraceId: String?

  public init(traceId: String, onSendReport: ((String) -> Void)?) {
    self.traceId = traceId
    self.onSendReport = onSendReport
  }

  public var body: some View {
    if !traceId.isEmpty {
      if let supportFormLink = AppEnvironment.supportFormLink(traceId: traceId) {
        DSSecondaryButton(title: LocalizableStringKey.globalErrorSecondaryButtonTitle.toString) {
          isSupportFormPresented = true
        }
        .accessibilityIdentifier("errorGetHelpButton")
        .sheet(isPresented: $isSupportFormPresented) {
          SafariView(url: supportFormLink).ignoresSafeArea()
        }
      }

      if let onSendReport {
        if sentTraceId == traceId {
          HStack(spacing: DSStyle.Spacers.SPACING_SMALL) {
            Image(systemName: "checkmark")
              .foregroundStyle(DSColor.primary)
            Text(.globalErrorTertiaryButtonSuccessTitle)
              .foregroundStyle(DSColor.onSurface)
          }
          .font(DSTypography.Label.large)
          .frame(maxWidth: .infinity)
          .padding(.vertical, DSStyle.Spacers.SPACING_MEDIUM_SMALL)
          .accessibilityElement(children: .combine)
          .accessibilityIdentifier("errorDiagnosticReportSent")
        } else {
          DSSecondaryButton(title: LocalizableStringKey.globalErrorTertiaryButtonTitle.toString) {
            onSendReport(traceId)
            sentTraceId = traceId
          }
          .accessibilityIdentifier("errorSendDiagnosticReportButton")
        }
      }
    }
  }
}
