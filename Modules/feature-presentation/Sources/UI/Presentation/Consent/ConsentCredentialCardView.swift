//
//  ConsentCredentialCardView.swift
//  feature-presentation
//
//  Created by Pankaj Sachdeva on 16.11.26.
//

import SwiftUI
import logic_ui
import logic_resources

struct ConsentCredentialCardView: View {

  private enum Layout {
    static let headerMinHeight: CGFloat = 78
    static let pidLogoSize: CGFloat = 48
    static let brandPanelWidth: CGFloat = 109
    static let brandLogoWidth: CGFloat = 80
    static let brandLogoHeight: CGFloat = 60
  }

  let group: ConsentItemGroup
  let onShowDetails: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      header

      VStack(alignment: .leading, spacing: DSStyle.Spacers.SPACING_MEDIUM) {
        valuesSummary

        VStack(alignment: .leading, spacing: 0) {
          ForEach(Array(group.items.enumerated()), id: \.offset) { index, item in
            Text(item.title)
              .font(DSTypography.Body.large)
              .foregroundColor(DSColor.onSurface)
              .frame(maxWidth: .infinity, alignment: .leading)
              .padding(.vertical, DSStyle.Spacers.SPACING_SMALL)

            if index < group.items.count - 1 {
              Divider()
            }
          }
        }
        .padding(.horizontal, DSStyle.Spacers.SPACING_SMALL)

        DSSecondaryButton(
          title: LocalizableStringKey.showDetails.toString,
          icon: Theme.shared.image.eyeIcon,
          backgroundColor: DSColor.surfaceContainer,
          action: onShowDetails
        )
        .accessibilityIdentifier("consentShowDetailsButton")
      }
      .padding(DSStyle.Spacers.SPACING_MEDIUM)
    }
    .background(DSColor.surface)
    .clipShape(RoundedRectangle(cornerRadius: DSStyle.Sizes.CornerRadius.xLarge1))
    .overlay(
      RoundedRectangle(cornerRadius: DSStyle.Sizes.CornerRadius.xLarge1)
        .stroke(DSColor.outlineVariant, lineWidth: 1)
    )
  }

  private var header: some View {
    HStack(alignment: .center) {
      VStack(alignment: .leading, spacing: 2) {
        Text(group.credentialTitle)
          .font(DSTypography.Body.large)
          .foregroundColor(DSColor.onSurface)
          .accessibilityIdentifier("consentCredentialTitle")

        if !group.issuerName.isEmpty {
          Text(group.issuerName)
            .font(DSTypography.Label.large)
            .foregroundColor(DSColor.onSurfaceVariant)
        }
      }
      Spacer()

      if group.isPID {
        Theme.shared.image.pidCardEagleImage
          .resizable()
          .scaledToFit()
          .frame(width: Layout.pidLogoSize, height: Layout.pidLogoSize)
          .accessibilityHidden(true)
      }
    }
    .padding(DSStyle.Spacers.SPACING_MEDIUM)
    .padding(.trailing, hasBrandPanel ? Layout.brandPanelWidth : 0)
    .frame(maxWidth: .infinity, minHeight: Layout.headerMinHeight, alignment: .leading)
    .overlay(alignment: .trailing) {
      if hasBrandPanel {
        brandPanel
      }
    }
    .clipped()
    .overlay(alignment: .bottom) {
      Rectangle().fill(DSColor.outlineVariant).frame(height: 1)
    }
  }

  private var hasBrandPanel: Bool {
    !group.isPID
  }

  private var brandPanel: some View {
    DSColor.getBackgroundColorForCredential(display: group.display, id: group.credentialID)
      .frame(width: Layout.brandPanelWidth)
      .frame(maxHeight: .infinity)
      .overlay(alignment: .top) {
        if let logoURL = group.logoURL, !logoURL.isEmpty {
          RemoteImageView(urlString: logoURL)
            .frame(width: Layout.brandLogoWidth, height: Layout.brandLogoHeight)
            .padding(.top, DSStyle.Spacers.SPACING_SMALL)
        }
      }
      .accessibilityHidden(true)
  }

  private var valuesSummary: some View {
    Text(valuesSummaryKey)
      .font(DSTypography.Body.medium)
      .fontWeight(DSStyle.FontWeight.medium_500)
      .foregroundStyle(DSColor.onBackground)
      .padding(.horizontal, DSStyle.Spacers.SPACING_MEDIUM)
      .padding(.vertical, DSStyle.Spacers.SPACING_SMALL)
      .background(
        RoundedRectangle(cornerRadius: DSStyle.Sizes.CornerRadius.small).fill(DSColor.surfaceContainer)
      )
  }

  private var valuesSummaryKey: LocalizableStringKey {
    let shared = "\(group.items.count)"
    guard let total = group.totalClaimCount else {
      return .activitiesDetailValues([shared])
    }
    return .activitiesDetailValuesOf([shared, "\(total)"])
  }
}
