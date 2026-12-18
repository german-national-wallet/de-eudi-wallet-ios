//
//  PresentationErrorDialogView.swift
//  feature-presentation
//

import SwiftUI
import logic_ui
import logic_resources
import feature_common

struct PresentationErrorDialogView: View {
  let config: PresentationErrorDialogConfig
  let onAction: (PresentationErrorDialogConfig.Action) -> Void
  var onLogConsent: ((String) -> Void)?

  @AccessibilityFocusState private var isTitleFocused: Bool
  @State private var unlockedAt: Date?

  var body: some View {
    ZStack {
      Color.black.opacity(0.4)
        .ignoresSafeArea()

      VStack(spacing: DSStyle.Spacers.SPACING_MEDIUM) {
        (config.titleIcon ?? Theme.shared.image.errorIndicator)
          .resizable()
          .scaledToFit()
          .frame(width: DSStyle.Sizes.Icons.large, height: DSStyle.Sizes.Icons.large)
          .foregroundStyle(DSColor.error)
          .padding(.bottom, DSStyle.Spacers.SPACING_EXTRA_SMALL)
          .accessibilityHidden(true)

        Text(config.title.toString)
          .font(DSTypography.Headline.small)
          .foregroundStyle(DSColor.onSurface)
          .multilineTextAlignment(.center)
          .fixedSize(horizontal: false, vertical: true)
          .accessibilityAddTraits(.isHeader)
          .accessibilityFocused($isTitleFocused)

        if let message = config.message {
          Text((!config.traceId.isEmpty && onLogConsent != nil && message == .globalErrorParagraph ? .globalErrorParagraphLogs : message).toString)
            .font(DSTypography.Body.large)
            .foregroundStyle(DSColor.onSurfaceVariant)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
        }

        TechnicalErrorDetailsView(errorCode: config.errorCode ?? "", traceId: config.traceId)

        VStack(spacing: DSStyle.Spacers.SPACING_MEDIUM_SMALL) {
          let isLocked = config.primaryAvailableAt.map { unlockedAt != $0 && $0 > Date() } ?? false
          DSPrimaryButton(title: config.primary.title.toString, trailingIcon: config.primary.trailingIcon) {
            onAction(config.primary.action)
          }
          .disabled(isLocked)
          .accessibilityIdentifier("presentationErrorPrimaryButton")
          .accessibilityAddTraits(config.primary.action.opensExternalLink ? .isLink : [])
          .onChange(of: isLocked) { _, locked in
            if !locked {
              AccessibilityNotification.Announcement(config.primary.title.toString).post()
            }
          }
          .task(id: config.primaryAvailableAt) {
            guard let availableAt = config.primaryAvailableAt else { return }
            try? await Task.sleep(for: .seconds(max(0, availableAt.timeIntervalSinceNow)))
            guard !Task.isCancelled else { return }
            unlockedAt = availableAt
          }

          if let secondary = config.secondary {
            DSSecondaryButton(title: secondary.title.toString, trailingIcon: secondary.trailingIcon) {
              onAction(secondary.action)
            }
            .accessibilityIdentifier("presentationErrorSecondaryButton")
          }

          ErrorSupportButtons(traceId: config.traceId, onSendReport: onLogConsent)
        }
        .padding(.top, DSStyle.Spacers.SPACING_SMALL)
      }
      .padding(DSStyle.Spacers.SPACING_LARGE_MEDIUM)
      .frame(maxWidth: 320)
      .background(DSColor.background)
      .clipShape(RoundedRectangle(cornerRadius: DSStyle.Sizes.CornerRadius.large))
      .shadow(radius: 20)
      .padding(DSStyle.Spacers.SPACING_LARGE)
      .accessibilityAddTraits(.isModal)
    }
    .onAppear {
      isTitleFocused = true
    }
  }
}

#if DEBUG
#Preview("Generic") {
  CustomFonts().loadFonts()
  return PresentationErrorDialogView(
    config: PresentationErrorHandlerImpl.genericDialog(
      traceId: "12344ds1234ff12sd312445235fs234545d",
      originator: .featureDashboardModule(.dashboard)
    ),
    onAction: { _ in }
  )
}

#Preview("Generic no trace") {
  CustomFonts().loadFonts()
  return PresentationErrorDialogView(
    config: PresentationErrorHandlerImpl.genericDialog(
      traceId: "",
      originator: .featureDashboardModule(.dashboard)
    ),
    onAction: { _ in }
  )
}

#Preview("Generic + code") {
  CustomFonts().loadFonts()
  return PresentationErrorDialogView(
    config: PresentationErrorHandlerImpl.genericDialog(
      traceId: "12344ds1234ff12sd312445235fs234545d",
      originator: .featureDashboardModule(.dashboard),
      errorCode: "SOMETHING_ELSE"
    ),
    onAction: { _ in }
  )
}
#endif
