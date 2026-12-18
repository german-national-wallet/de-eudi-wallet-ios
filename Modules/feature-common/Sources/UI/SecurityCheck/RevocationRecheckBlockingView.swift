//
//  RevocationRecheckBlockingView.swift
//  feature-common
//

import SwiftUI
import logic_ui
import logic_resources

public struct RevocationRecheckBlockingView: View {

  private let title: String
  private let description: String
  private let buttonTitle: String
  private let isLoading: Bool
  private let action: () -> Void

  public init(
    title: String,
    description: String,
    buttonTitle: String,
    isLoading: Bool,
    action: @escaping () -> Void
  ) {
    self.title = title
    self.description = description
    self.buttonTitle = buttonTitle
    self.isLoading = isLoading
    self.action = action
  }

  @AccessibilityFocusState private var isTitleFocused: Bool

  public var body: some View {
    ZStack {
      SplashBackgroundView()
        .ignoresSafeArea()

      card
        .padding(.horizontal, DSStyle.Spacers.SPACING_LARGE)
    }
    .onAppear { isTitleFocused = true }
  }

  private var card: some View {
    VStack(spacing: DSStyle.Spacers.SPACING_MEDIUM) {
      Theme.shared.image.exclamationmarkCircle
        .resizable()
        .scaledToFit()
        .frame(width: 28, height: 28)
        .foregroundColor(Theme.shared.color.red)
        .accessibilityHidden(true)

      DSTitleLabel(title, font: DSTypography.Title.medium, alignment: .center)
        .frame(maxWidth: .infinity)
        .accessibilityAddTraits(.isHeader)
        .accessibilityFocused($isTitleFocused)
        .accessibilityIdentifier("revocationRecheckTitle")

      Text(description)
        .font(DSTypography.Body.large)
        .foregroundColor(DSColor.onBackgroundVariant)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)

      DSPrimaryButton(title: buttonTitle, action: action)
        .disabled(isLoading)
        .opacity(isLoading ? 0 : 1)
        .accessibilityHidden(isLoading)
        .overlay {
          if isLoading {
            ProgressView()
              .accessibilityIdentifier("revocationRecheckProgress")
          }
        }
        .accessibilityIdentifier("revocationRecheckButton")
        .padding(.top, DSStyle.Spacers.SPACING_SMALL)
    }
    .padding(DSStyle.Spacers.SPACING_LARGE_MEDIUM)
    .background(DSColor.surface)
    .clipShape(RoundedRectangle(cornerRadius: DSStyle.Sizes.CornerRadius.large))
    .dsShadow(DSShadow.card)
  }
}
