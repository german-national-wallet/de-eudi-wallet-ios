//
//  CredentialDetailView.swift
//  feature-dashboard
//

import SwiftUI
import logic_ui
import logic_resources
import logic_core
import feature_common

struct CredentialDetailView<Router: RouterHost>: View {
  @ObservedObject private var viewModel: CredentialDetailViewModel<Router>

  public init(with viewModel: CredentialDetailViewModel<Router>) {
    self.viewModel = viewModel
  }
  
  var body: some View {
    GeometryReader { geometry in
      ContentScreenView(padding: 0, background: DSColor.background) {
        VStack(spacing: 0) {
          let backgroundImageURL = getBackgroundImage(document: viewModel.viewState.document)
          let credentialLogo = viewModel.viewState.document.display?.first?.logo?.urlString
          let isPID = viewModel.isCredentialPID()

          CredentialDetailsHeader(
            title: viewModel.documentName,
            issuer: isPID ? LocalizableStringKey.pidCredentialSubline.toString : viewModel.viewState.document.issuerName,
            logoURL: credentialLogo ?? "",
            backgroundColor: isPID ? nil : DSColor.getBackgroundColorForCredential(
              document: viewModel.viewState.document
            ),
            backgroundImageURL: backgroundImageURL,
            backgroundImage: isPID ? Theme.shared.image.pidCardBackgroundImage : nil,
            logo: isPID ? Theme.shared.image.pidCardEagleImage : nil,
            onBack: viewModel.backButtonTapped
          )
          .frame(width: geometry.size.width, height: geometry.size.height / 3)

          VStack(alignment: .leading, spacing: 0) {
            NavigationRow(title: LocalizableStringKey.personalData.toString, icon: Theme.shared.image.personOutline) {
              viewModel.viewProfileDetailTapped()
            }

            NavigationRow(title: LocalizableStringKey.distributor.toString, icon: Theme.shared.image.building) {
              viewModel.viewIssuerDetailTapped()
            }

            Spacer()

            if !viewModel.documentIssuanceDate.isEmpty {
              MetaInfoRow(title: LocalizableStringKey.createdOn.toString, value: viewModel.documentIssuanceDate)
            }
            if !viewModel.validityDate.isEmpty {
              MetaInfoRow(title: LocalizableStringKey.validInUntil.toString, value: viewModel.validityDate)
            }

            DeleteCredentialButton(
              title: viewModel.isCredentialPID() ? LocalizableStringKey.deletePID([viewModel.documentName]).toString : LocalizableStringKey.deleteEAA.toString,
              action: viewModel.deleteButtonTapped
            )
            .padding(DSStyle.Spacers.SPACING_MEDIUM)
            .accessibilityIdentifier("deleteButton")
          }
          .padding(.top, DSStyle.Spacers.SPACING_SMALL)
        }
      }
      .navigationBarBackButtonHidden()
      .background(EnableSwipeBackGesture())
      .centerDialog(
        isPresented: $viewModel.isDeleteConfirmationVisible,
        icon: Theme.shared.image.warningOutline,
        iconColor: DSColor.error,
        title: viewModel.isCredentialPID() ? .pidInspectionDialogDeleteTitle : .eaaInspectionDialogDeleteTitle,
        subtitle: viewModel.isCredentialPID() ? .pidInspectionDialogDeleteParagraph : .eaaInspectionDialogDeleteParagraph,
        buttons: [
          .init(
            title: viewModel.isCredentialPID() ? .pidInspectionDialogDeletePrimButton : .eaaInspectionDialogDeletePrimButton,
            role: .destructive
          ) {
            Task { try await viewModel.deleteCredential() }
          },
          .init(
            title: viewModel.isCredentialPID() ? .pidInspectionDialogDeleteSecButton : .eaaInspectionDialogDeleteSecButton,
            role: .secondary,
            isCancel: true
          ) {}
        ]
      )
      .overlay {
        if viewModel.isErrorPopupVisible {
          ConfirmationPopupView(viewModel: viewModel.errorPopupViewModel)
        }
      }
      .noInternetDialog($viewModel.noInternetDialog)
    }
  }
  
  func getBackgroundImage(document: DocClaimsDecodable) -> String {
      let currentLanguage = Locale.current.language.languageCode?.identifier
      let localisedDisplay = document.display?.first { display in
          let displayLanguage = display.localeIdentifier?.split(separator: "-").first
          return String(displayLanguage ?? "") == currentLanguage
      }
      return localisedDisplay?.backgroundImageURL ?? ""
  }
  
  private struct NavigationRow: View {
    let title: String
    let icon: Image
    let action: () -> Void

    var body: some View {
      Button(action: action) {
        HStack(spacing: DSStyle.Spacers.SPACING_MEDIUM) {
          icon
            .resizable()
            .scaledToFit()
            .frame(width: DSStyle.Sizes.Icons.large, height: DSStyle.Sizes.Icons.large)
            .accessibilityHidden(true)

          Text(title)
            .font(DSTypography.Body.large)
            .foregroundColor(DSColor.onBackground)
            .frame(maxWidth: .infinity, alignment: .leading)

          Theme.shared.image.arrowForward
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(width: DSStyle.Sizes.Icons.medium, height: DSStyle.Sizes.Icons.medium)
            .foregroundColor(DSColor.onBackground)
            .accessibilityHidden(true)
        }
        .padding(.horizontal, DSStyle.Spacers.SPACING_MEDIUM)
        .frame(minHeight: 48)
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
    }
  }

  private struct MetaInfoRow: View {
    let title: String
    let value: String

    var body: some View {
      VStack(alignment: .leading, spacing: 0) {
        Text(title)
          .font(DSTypography.Label.large)
          .foregroundColor(DSColor.onBackgroundVariant)

        Text(value)
          .font(DSTypography.Body.large)
          .foregroundColor(DSColor.onBackground)
      }
      .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
      .padding(.horizontal, DSStyle.Spacers.SPACING_MEDIUM)
      .accessibilityElement(children: .combine)
    }
  }

  private struct DeleteCredentialButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
      Button(action: action) {
        HStack(spacing: DSStyle.Spacers.SPACING_SMALL) {
          Theme.shared.image.trashCan
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(width: 16, height: 16)
            .accessibilityHidden(true)

          Text(title)
            .font(DSTypography.Label.large)
        }
        .foregroundColor(DSColor.error)
        .frame(maxWidth: .infinity, minHeight: 48)
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
    }
  }
}
