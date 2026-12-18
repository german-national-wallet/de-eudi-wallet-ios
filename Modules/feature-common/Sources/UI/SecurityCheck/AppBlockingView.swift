//
//  AppBlockingView.swift
//  feature-common
//

import SwiftUI
import logic_ui
import logic_resources

public struct AppBlockingView: View {

  public enum ActionStyle: Sendable {
    case primary
    case secondary
  }

  private let title: String
  private let description: String
  private let buttonTitle: String
  private let buttonTrailingIcon: Image?
  private let actionStyle: ActionStyle
  private let illustration: Image
  private let errorCode: String
  private let traceId: String
  private let accessibilityIdPrefix: String
  private let action: () -> Void

  public init(
    title: String,
    description: String,
    buttonTitle: String,
    buttonTrailingIcon: Image? = nil,
    actionStyle: ActionStyle = .primary,
    illustration: Image = Theme.shared.image.presentationAccessDenied,
    errorCode: String = "",
    traceId: String = "",
    accessibilityIdPrefix: String,
    action: @escaping () -> Void
  ) {
    self.title = title
    self.description = description
    self.buttonTitle = buttonTitle
    self.buttonTrailingIcon = buttonTrailingIcon
    self.actionStyle = actionStyle
    self.illustration = illustration
    self.errorCode = errorCode
    self.traceId = traceId
    self.accessibilityIdPrefix = accessibilityIdPrefix
    self.action = action
  }

  @AccessibilityFocusState private var isTitleFocused: Bool

  public var body: some View {
    ContentScreenView(padding: 0, background: DSColor.background, backgroundIgnoresSafeArea: true) {
      VStack(spacing: 0) {
        ScrollView(showsIndicators: false) {
          VStack(alignment: .leading, spacing: 0) {
            illustrationView

            VStack(alignment: .leading, spacing: DSStyle.Spacers.SPACING_MEDIUM) {
              DSTitleLabel(title)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, DSStyle.Spacers.SPACING_SMALL)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($isTitleFocused)
                .accessibilityIdentifier("\(accessibilityIdPrefix)Title")

              DSBodyLabel(description, color: DSColor.onBackgroundVariant)
                .fixedSize(horizontal: false, vertical: true)

              errorDetailsView
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, DSStyle.Spacers.SPACING_MEDIUM)
            .padding(.top, DSStyle.Spacers.SPACING_LARGE_MEDIUM)
            .padding(.bottom, DSStyle.Spacers.SPACING_MEDIUM)
          }
        }
        .ignoresSafeArea(edges: .top)

        actionButton
          .accessibilityIdentifier("\(accessibilityIdPrefix)Button")
          .padding(.horizontal, DSStyle.Spacers.SPACING_MEDIUM)
          .padding(.top, DSStyle.Spacers.SPACING_SMALL)
          .padding(.bottom, DSStyle.Spacers.SPACING_SMALL)
      }
    }
    .onAppear { isTitleFocused = true }
  }

  @ViewBuilder private var actionButton: some View {
    switch actionStyle {
    case .primary:
      DSPrimaryButton(title: buttonTitle, trailingIcon: buttonTrailingIcon, action: action)
    case .secondary:
      DSSecondaryButton(title: buttonTitle, trailingIcon: buttonTrailingIcon, action: action)
    }
  }

  @ViewBuilder private var illustrationView: some View {
    illustration
      .resizable()
      .scaledToFill()
      .frame(maxWidth: .infinity)
      .aspectRatio(1, contentMode: .fit)
      .clipped()
      .accessibilityHidden(true)
  }

  @ViewBuilder private var errorDetailsView: some View {
    if !errorCode.isEmpty {
      detailRow(label: .globalErrorCodeTitle, value: errorCode)
    }
    if !traceId.isEmpty {
      detailRow(label: .globalTraceIdTitle, value: traceId)
    }
  }

  private func detailRow(label: LocalizableStringKey, value: String) -> some View {
    VStack(alignment: .leading, spacing: DSStyle.Spacers.SPACING_EXTRA_SMALL) {
      Text(verbatim: "\(label.toString):")
      Text(verbatim: value)
        .textSelection(.enabled)
    }
    .font(DSTypography.Body.medium)
    .foregroundStyle(DSColor.onBackgroundVariant)
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityElement(children: .combine)
  }
}
