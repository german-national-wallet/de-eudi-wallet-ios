//
//  TransportPinInfoSheetView.swift
//  feature-common
//

import SwiftUI
import logic_ui
import logic_resources
import logic_core

public struct TransportPinInfoSheetView: View {
  private let onClose: () -> Void

  public init(onClose: @escaping () -> Void) {
    self.onClose = onClose
  }

  public var body: some View {
    VStack(spacing: DSStyle.Spacers.SPACING_SMALL) {
      VStack(spacing: DSStyle.Spacers.SPACING_MEDIUM) {
        Theme.shared.image.help
          .resizable()
          .scaledToFit()
          .frame(
            width: DSStyle.Sizes.Icons.large,
            height: DSStyle.Sizes.Icons.large
          )
          .foregroundColor(DSColor.onBackground)
          .accessibilityHidden(true)

        Text(.eidSetupSheetOneTimePinTitle)
          .font(DSTypography.Title.large)
          .foregroundColor(DSColor.onBackground)
          .multilineTextAlignment(.center)
          .fixedSize(horizontal: false, vertical: true)
          .accessibilityAddTraits(.isHeader)

        Text(.eidSetupSheetOneTimePinParagraph)
          .font(DSTypography.Body.large)
          .foregroundColor(DSColor.onSurface)
          .frame(maxWidth: .infinity, alignment: .leading)
          .fixedSize(horizontal: false, vertical: true)
      }
      .padding(.top, DSStyle.Spacers.SPACING_LARGE)
      .padding(.bottom, DSStyle.Spacers.SPACING_MEDIUM)

      DSPrimaryButton(
        title: LocalizableStringKey.globalOfficeButton.toString,
        trailingIcon: Theme.shared.image.externalLink,
        action: openCitizenOffice
      )

      DSSecondaryButton(
        title: LocalizableStringKey.globalCloseHintButton.toString,
        action: onClose
      )
    }
    .padding(.horizontal, DSStyle.Spacers.SPACING_MEDIUM)
    .padding(.bottom, DSStyle.Spacers.SPACING_LARGE)
    .background(DSColor.background)
  }

  private func openCitizenOffice() {
    guard let link = AppEnvironment.burgeramtServiceLink,
          var components = URLComponents(url: link, resolvingAgainstBaseURL: false) else { return }
    components.fragment = Bundle.assetsBundle.preferredLocalizations.first?.components(separatedBy: "-").first
    if let url = components.url {
      UIApplication.shared.open(url)
    }
  }
}
