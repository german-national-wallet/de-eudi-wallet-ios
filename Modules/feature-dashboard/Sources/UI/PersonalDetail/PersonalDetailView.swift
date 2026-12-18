//
//  PersonalDetailView.swift
//  feature-dashboard
//

import SwiftUI
import logic_ui
import logic_resources
import logic_core

struct PersonalDetailView<Router: RouterHost>: View {
  @ObservedObject private var viewModel: PersonalDetailViewModel<Router>

  public init(with viewModel: PersonalDetailViewModel<Router>) {
    self.viewModel = viewModel
  }

  var body: some View {
    ContentScreenView(padding: 0, background: DSColor.background) {
      HeaderContentView(onBack: viewModel.backButtonTapped)

      ScrollView {
        VStack(alignment: .leading, spacing: DSStyle.Spacers.SPACING_SMALL) {
          DSTitleLabel(viewModel.title)
            .padding(.horizontal, DSStyle.Spacers.SPACING_MEDIUM)

          DSBannerView(style: .info, message: viewModel.banner)
            .padding(.horizontal, DSStyle.Spacers.SPACING_MEDIUM)
            .padding(.vertical, DSStyle.Spacers.SPACING_SMALL)

          VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(viewModel.credentialDetailItems.enumerated()), id: \.offset) { _, item in
              if item.isSectionHeader {
                SectionHeaderView(title: item.title)
              } else {
                PersonalDetailItemView(title: item.title, detail: item.detail)
              }
            }
          }
        }
        .padding(.bottom, DSStyle.Spacers.SPACING_MEDIUM)
      }
    }
    .task { await viewModel.loadClaimLabels() }
  }

  private struct SectionHeaderView: View {
    let title: String

    var body: some View {
      Text(title)
        .font(DSTypography.Title.medium)
        .foregroundColor(DSColor.onBackground)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, DSStyle.Spacers.SPACING_MEDIUM)
        .padding(.top, DSStyle.Spacers.SPACING_MEDIUM)
        .padding(.bottom, DSStyle.Spacers.SPACING_EXTRA_SMALL)
        .accessibilityAddTraits(.isHeader)
    }
  }

  private struct PersonalDetailItemView: View {
    let title: String
    let detail: String

    var body: some View {
      VStack(alignment: .leading, spacing: 0) {
        Text(title)
          .font(DSTypography.Label.large)
          .foregroundColor(DSColor.onBackgroundVariant)
        Text(detail)
          .font(DSTypography.Body.large)
          .foregroundColor(DSColor.onBackground)
      }
      .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
      .padding(.horizontal, DSStyle.Spacers.SPACING_MEDIUM)
      .accessibilityElement(children: .combine)
    }
  }
}
