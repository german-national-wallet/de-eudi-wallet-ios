//
//  IssuerDetailsView.swift
//  feature-issuance
//

import SwiftUI
import feature_common
import logic_ui

struct IssuerDetailsView<Router: RouterHost>: View {
  
  @ObservedObject private var viewModel: IssuerDetailsViewModel<Router>
  @State private var showInfoSheet: Bool
  
  let columns = [
    GridItem(.flexible(), alignment: .leading),
    GridItem(.flexible(), alignment: .leading)
  ]
  
  init(with viewModel: IssuerDetailsViewModel<Router>) {
    self.viewModel = viewModel
    self.showInfoSheet = false
  }
  
  var body: some View {
    GeometryReader { _ in
      ContentScreenView {
        VStack {
          HeaderContentView(onBack: viewModel.backButtonTapped)
          
          ScrollView {
            VStack(alignment: .leading, spacing: 24) {
              DSTitleLabel(.eaaIssuerInfoTitle)

              if let logoURL = viewModel.viewState.config.issuerDetails.logoURL {
                RemoteImageView(urlString: logoURL)
                  .frame(width: 70, height: 70)
                  .clipped()
              } else {
                viewModel.viewState.config.issuerDetails.logo
                  .resizable()
                  .frame(width: 70, height: 70)
              }

              if let certificate = viewModel.viewState.config.certificate {
                certificateDetails(certificate)
              } else {
                registrationDetails(viewModel.viewState.config.issuerDetails)
              }
            }
          }
          .padding()
          
          if viewModel.viewState.config.issuerDetails.reportURL != nil {
            DSSecondaryButton(
              title: LocalizableStringKey.reportProblem.toString,
              trailingIcon: Theme.shared.image.externalLink,
              action: viewModel.reportProblem
            )
            .padding()
          }
        }
        .scrollIndicators(.hidden)
        .sheet(isPresented: $showInfoSheet) {
          BottomSheetView(
            title: LocalizableStringKey.whyIsThisDataNeededTitle.toString,
            message: LocalizableStringKey.whyIsThisDataNeededDescription.toString
          )
        }
        .background(DSColor.background)
      }
    }
  
    .task {
      await viewModel.loadIssuerRegistration()
    }
    .background(EnableSwipeBackGesture())
  }

  @ViewBuilder
  private func registrationDetails(_ details: IssuerDetails) -> some View {
    PidIssuerDetailsCell(
      title: .issuerTradeName,
      value: details.tradeName,
      imageIcon: Theme.shared.image.storefront
    )
    PidIssuerDetailsCell(
      title: .issuerLegalName,
      value: details.legalName,
      imageIcon: Theme.shared.image.balance
    )
    PidIssuerDetailsCell(
      title: .issuerIdentifier,
      value: details.identifier,
      imageIcon: Theme.shared.image.idCard
    )
    PidIssuerDetailsCell(
      title: .issuerCountry,
      value: details.country,
      imageIcon: Theme.shared.image.language
    )
    PidIssuerDetailsCell(
      title: .issuerSupport,
      value: details.supportURI,
      imageIcon: Theme.shared.image.help
    )
  }

  @ViewBuilder
  private func certificateDetails(_ certificate: EIDCertificateInfo) -> some View {
    sectionTitle(.pidIssuanceDataConsentIssuerTitle)
    PidIssuerDetailsCell(
      title: .name,
      value: certificate.subjectName,
      imageIcon: Theme.shared.image.storefront
    )
    if let subjectURL = certificate.subjectURL {
      PidIssuerDetailsCell(
        title: .pidIssuanceDataConsentIssuerWebsite,
        value: subjectURL,
        imageIcon: Theme.shared.image.language
      )
    }
    PidIssuerDetailsCell(
      title: .certificateValidUntil,
      value: viewModel.certificateValidity(certificate),
      imageIcon: Theme.shared.image.event
    )

    sectionTitle(.pidIssuanceDataConsentIssuerCertificateIssuerTitle)
    PidIssuerDetailsCell(
      title: .name,
      value: certificate.issuerName,
      imageIcon: Theme.shared.image.balance
    )
    if let issuerURL = certificate.issuerURL {
      PidIssuerDetailsCell(
        title: .pidIssuanceDataConsentIssuerWebsite,
        value: issuerURL,
        imageIcon: Theme.shared.image.language
      )
    }

    if !certificate.termsOfUsage.isEmpty {
      sectionTitle(.pidIssuanceDataConsentIssuerProviderInformationTitle)
      Text(verbatim: certificate.termsOfUsage)
        .foregroundStyle(DSColor.onBackground)
        .font(DSTypography.Body.large)
        .kerning(DSStyle.FontKerning.regular)
        .fixedSize(horizontal: false, vertical: true)
    }
  }

  private func sectionTitle(_ title: LocalizableStringKey) -> some View {
    DSTitleLabel(title, font: DSTypography.Label.large, color: DSColor.onBackgroundVariant)
  }
  
  private struct PidIssuerDetailsCell: View {
    let title: LocalizableStringKey
    let value: String
    let imageIcon: Image
    
    var body: some View {
      HStack {
        imageIcon
          .resizable()
          .scaledToFit()
          .frame(width: DSStyle.Sizes.Icons.large, height: DSStyle.Sizes.Icons.large)

        VStack(alignment: .leading) {
          Text(title)
            .foregroundStyle(DSColor.onBackground)
            .font(DSTypography.Body.large)
            .fontWeight(DSStyle.FontWeight.regular_400)
            .kerning(DSStyle.FontKerning.regular)
          
          Text(value.isEmpty ? " " : value)
            .foregroundStyle(DSColor.onBackground)
            .font(DSTypography.Body.large)
            .kerning(DSStyle.FontKerning.regular)
        }
        Spacer()
      }
    }
  }
}
