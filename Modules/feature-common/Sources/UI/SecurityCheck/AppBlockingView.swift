//
//  AppBlockingView.swift
//  feature-common
//

import SwiftUI
import logic_ui
import logic_resources

public struct AppBlockingView: View {

  private let title: String
  private let description: String
  private let buttonTitle: String
  private let action: () -> Void

  public init(
    title: String,
    description: String,
    buttonTitle: String,
    action: @escaping () -> Void
  ) {
    self.title = title
    self.description = description
    self.buttonTitle = buttonTitle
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
                .accessibilityIdentifier("walletRevokedErrorTitle")

              DSBodyLabel(description, color: DSColor.onBackgroundVariant)
                .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, DSStyle.Spacers.SPACING_MEDIUM)
            .padding(.top, DSStyle.Spacers.SPACING_LARGE_MEDIUM)
            .padding(.bottom, DSStyle.Spacers.SPACING_MEDIUM)
          }
        }
        .ignoresSafeArea(edges: .top)

        DSPrimaryButton(title: buttonTitle, action: action)
          .accessibilityIdentifier("walletRevokedErrorButton")
          .padding(.horizontal, DSStyle.Spacers.SPACING_MEDIUM)
          .padding(.top, DSStyle.Spacers.SPACING_SMALL)
          .padding(.bottom, DSStyle.Spacers.SPACING_SMALL)
      }
    }
    .onAppear { isTitleFocused = true }
  }

  @ViewBuilder private var illustrationView: some View {
    Theme.shared.image.presentationAccessDenied
      .resizable()
      .scaledToFill()
      .frame(maxWidth: .infinity)
      .aspectRatio(1, contentMode: .fit)
      .clipped()
      .accessibilityHidden(true)
  }
}
