//
//  RPDetailsView.swift
//  feature-presentation
//

import SwiftUI
import logic_ui
import logic_resources
import feature_common

struct RPDetailsView<Router: RouterHost>: View {
  @ObservedObject var viewModel: RPDetailsViewModel<Router>
  @State private var isRedirectDialogPresented = false

  var body: some View {
    let config = viewModel.viewState.config
    ContentScreenView {
      VStack(alignment: .leading, spacing: 0) {
        HeaderContentView(onBack: viewModel.backButtonTapped)

        ScrollView {
          VStack(alignment: .leading, spacing: 0) {
            DSTitleLabel(config.title)
              .lineLimit(nil)
              .accessibilityAddTraits(.isHeader)
              .padding(.top, DSStyle.Spacers.SPACING_MEDIUM_LARGE)
              .padding(.bottom, DSStyle.Spacers.SPACING_LARGE_MEDIUM)

            DetailRow(
              title: .pidPresentationRpServiceDetailsLabelName,
              value: config.name,
              icon: Theme.shared.image.building
            )
            DetailRow(
              title: .pidPresentationRpServiceDetailsLabelCountry,
              value: config.country,
              icon: Theme.shared.image.flag
            )
            DetailRow(
              title: .pidPresentationRpServiceDetailsLabelId,
              value: config.identifier,
              icon: Theme.shared.image.number123
            )
          }
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.horizontal, DSStyle.Spacers.SPACING_MEDIUM)
        }
        .scrollIndicators(.hidden)

        if config.reportURL != nil {
          DSSecondaryButton(
            title: LocalizableStringKey.pidPresentationRpServiceDetailsSecButton.toString,
            trailingIcon: Theme.shared.image.externalLink,
            action: { isRedirectDialogPresented = true }
          )
          .accessibilityAddTraits(.isLink)
          .accessibilityIdentifier("rpDetailsReportButton")
          .padding(DSStyle.Spacers.SPACING_MEDIUM)
        }
      }
    }
    .navigationBarBackButtonHidden()
    .background(EnableSwipeBackGesture())
    .redirectConfirmationDialog(
      isPresented: $isRedirectDialogPresented,
      url: viewModel.viewState.config.reportURL
    ) { _ in
      viewModel.onReport()
    }
  }
}

private struct DetailRow: View {
  let title: LocalizableStringKey
  let value: String?
  let icon: Image

  var body: some View {
    if let value, !value.isEmpty {
      HStack(alignment: .center, spacing: DSStyle.Spacers.SPACING_MEDIUM) {
        icon
          .resizable()
          .scaledToFit()
          .frame(width: DSStyle.Sizes.Icons.medium, height: DSStyle.Sizes.Icons.medium)
          .foregroundColor(DSColor.onSurface)
          .frame(width: DSStyle.Sizes.Icons.xxLarge, height: DSStyle.Sizes.Icons.xxLarge)
          .background(DSColor.surfaceContainerLow)
          .clipShape(Circle())
          .accessibilityHidden(true)

        VStack(alignment: .leading, spacing: 0) {
          Text(title)
            .font(DSTypography.Body.large)
            .foregroundColor(DSColor.onBackgroundVariant)
          Text(verbatim: value)
            .font(DSTypography.Body.large)
            .foregroundColor(DSColor.onBackground)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
      .padding(.vertical, DSStyle.Spacers.SPACING_EXTRA_SMALL)
      .frame(minHeight: 64)
      .accessibilityElement(children: .combine)
    }
  }
}
