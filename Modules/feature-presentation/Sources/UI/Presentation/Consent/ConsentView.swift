//
//  ConsentView.swift
//  feature-presentation
//

import SwiftUI
import feature_common
import logic_ui

struct ConsentView<Router: RouterHost>: View {

  @ObservedObject private var viewModel: ConsentViewModel<Router>
  @State private var detailsGroup: ConsentItemGroup?
  @State private var isCancelDialogPresented = false

  init(with viewModel: ConsentViewModel<Router>) {
    self.viewModel = viewModel
  }

  var body: some View {
    ContentScreenView {
      ZStack {
        VStack(spacing: 0) {
          HeaderContentView(
            onBack: viewModel.backButtonTapped,
            onClose: { isCancelDialogPresented = true }
          )

          ScrollView {
            VStack(alignment: .leading, spacing: DSStyle.Spacers.SPACING_MEDIUM_LARGE) {
              DSTitleLabel(.rpConsentTitle)

              ForEach(viewModel.consentItemGroups) { group in
                ConsentCredentialCardView(group: group) {
                  detailsGroup = group
                }
              }
            }
            .padding(DSStyle.Spacers.SPACING_MEDIUM)
          }

          HStack(spacing: DSStyle.Spacers.SPACING_SMALL) {
            DSSecondaryButton(
              title: LocalizableStringKey.reject.toString,
              action: viewModel.onDecline
            )
            DSPrimaryButton(
              title: primaryButtonTitle,
              trailingIcon: viewModel.isPIDRequest ? Theme.shared.image.arrowForward : nil,
              action: viewModel.onShare
            )
            .disabled(!viewModel.viewState.allowShare)
            .accessibilityIdentifier("rpConsentNextButton")
          }
          .padding(DSStyle.Spacers.SPACING_MEDIUM)
        }

        if let dialog = viewModel.errorDialog {
          PresentationErrorDialogView(config: dialog, onAction: viewModel.onErrorDialogAction, onLogConsent: viewModel.sendRecentLogs)
            .transition(.opacity)
            .zIndex(1)
        }
      }
      .shimmer(isLoading: viewModel.viewState.isLoading)
      .scrollIndicators(.hidden)
      .task {
        if !viewModel.viewState.initialized {
          await viewModel.doWork()
        }
      }
      .sheet(item: $detailsGroup) { group in
        CredentialClaimsSheetView(
          title: group.credentialTitle,
          issuer: group.issuerName,
          issuerImageUrl: group.isPID ? "" : (group.logoURL ?? ""),
          logo: group.isPID ? Theme.shared.image.pidCardEagleImage : nil,
          claimItems: group.items.map { .init(name: $0.title, value: $0.description) },
          onClose: { detailsGroup = nil }
        )
      }
      .background(DSColor.background)
    }
    .cancelConfirmationDialog(
      isPresented: $isCancelDialogPresented,
      config: .pidPresentation,
      onConfirm: viewModel.confirmDecline
    )
    .centerDialog(
      isPresented: $viewModel.isConfirmationPopupVisible,
      icon: Theme.shared.image.infoCircleImage,
      title: .pidPresentationDialogRpRejectionTitle,
      subtitle: .pidPresentationDialogRpRejectionParagraph,
      buttons: declineButtons
    )
    .noInternetDialog(
      isPresented: $viewModel.isNoInternetDialogPresented,
      onRetry: viewModel.onNoInternetRetry,
      onCancel: viewModel.onNoInternetCancel
    )
   }

  private var declineButtons: [CustomAlertDialogConfig] {
      [
        .init(title: .pidPresentationDialogRpRejectionPrimButton, role: .destructive) { viewModel.confirmDecline() },
        .init(
            title: .pidPresentationDialogRpRejectionSecButton,
            role: .secondary,
            trailingIcon: Theme.shared.image.externalLink
        ) {
            viewModel.reportSuspicion()
        },
        .init(title: .pidPresentationDialogRpRejectionSecButton2, role: .secondary) {
          viewModel.onErrorDialogAction(.dismiss)
        }
      ]
  }

  private var primaryButtonTitle: String {
    (viewModel.isPIDRequest ? LocalizableStringKey.next : LocalizableStringKey.eaaDataConsentShareButton).toString
  }
}
