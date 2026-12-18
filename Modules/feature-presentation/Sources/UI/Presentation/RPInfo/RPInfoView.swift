//
//  RPInfoView.swift
//  feature-presentation
//

import SwiftUI
import logic_ui
import logic_resources
import feature_common

struct RPInfoView<Router: RouterHost>: View {
  @ObservedObject var viewModel: RPInfoViewModel<Router>
  @State private var isCancelDialogPresented = false

  public init(
    viewModel: RPInfoViewModel<Router>
  ) {
    self.viewModel = viewModel
  }

  var body: some View {
    ContentScreenView {
      ZStack {
        if viewModel.viewState.isLoading {
          ContentLoaderView(loadingText: LocalizableStringKey.presentationPreparingVerification.toString)
        } else {
          RPInfoViewContent(
            viewState: viewModel.viewState,
            purpose: viewModel.purpose,
            continueAction: viewModel.onContinue,
            declineAction: viewModel.onDecline
          )
        }

        if let dialog = viewModel.errorDialog {
          PresentationErrorDialogView(config: dialog, onAction: viewModel.onErrorDialogAction, onLogConsent: viewModel.sendRecentLogs)
            .transition(.opacity)
            .zIndex(1)
        }
      }
      .ignoresSafeArea(edges: .bottom)
      .animation(.spring, value: viewModel.errorDialog)
      .task {
        if !viewModel.viewState.initialized {
          await viewModel.doWork()
        }
      }
    }
    .cancelConfirmationDialog(
      isPresented: $isCancelDialogPresented,
      config: .pidPresentation,
      onConfirm: viewModel.confirmDecline
    )
    .centerDialog(
      isPresented: $viewModel.isConfirmationPopupVisible,
      icon: Theme.shared.image.infoCircleImage,
      title: .confirmItendificationRefusal,
      subtitle: .confirmItendificationRefusalMessage,
      buttons: declineButtons
    )
    .noInternetDialog(
      isPresented: $viewModel.isNoInternetDialogPresented,
      onRetry: viewModel.onNoInternetRetry,
      onCancel: viewModel.onNoInternetCancel
    )
    .navigationBarBackButtonHidden()
    .background(EnableSwipeBackGesture())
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
      .init(title: .pidPresentationDialogRpRejectionSecButton2, role: .secondary) {}
    ]
  }

  @MainActor
  @ViewBuilder
  private func RPInfoViewContent(
    viewState: RequestViewState,
    purpose: String?,
    continueAction: @escaping () -> Void,
    declineAction: @escaping () -> Void
  ) -> some View {

    VStack {
      HeaderContentView(onClose: {
        isCancelDialogPresented = true
      })

      VStack(alignment: .leading, spacing: DSStyle.Spacers.SPACING_MEDIUM) {
        VStack(alignment: .leading, spacing: DSStyle.Spacers.SPACING_LARGE_MEDIUM) {
          DSTitleLabel(.presentationConfirmationTitle([viewState.relyingParty.toString]))
            .lineLimit(nil)
            .multilineTextAlignment(.leading)
            .padding(.bottom, DSStyle.Spacers.SPACING_SMALL)

          relyingPartyRow(viewState.relyingParty.toString)

          if let purpose {
            DSBannerView(style: .info, headline: .activitiesLogDetailPurpose, message: .custom(purpose), messageLineLimit: 4)
          }
        }
        Spacer()

        if purpose == nil {
          DSBannerView(
            style: .info,
            headline: .presentationConfirmationDescription1([""]),
            message: .presentationConfirmationDescription2([""])
          )
        }

        HStack {
          DSSecondaryButton(title: LocalizableStringKey.reject.toString, action: declineAction)
          DSPrimaryButton(
            title: LocalizableStringKey.next.toString,
            trailingIcon: Theme.shared.image.arrowForward,
            action: continueAction
          )
          .accessibilityIdentifier("rpInfoNextButton")
        }

        DSStyle.Spacers.VSpacer.medium()

      }
      .padding(.horizontal, DSStyle.Spacers.SPACING_MEDIUM)
      .padding(.vertical)
    }
  }

  private func relyingPartyRow(_ name: String) -> some View {
    HStack(spacing: DSStyle.Spacers.SPACING_MEDIUM) {
      Theme.shared.image.arrowsHorizontal
        .resizable()
        .scaledToFit()
        .frame(width: DSStyle.Sizes.Icons.medium, height: DSStyle.Sizes.Icons.medium)
        .foregroundColor(DSColor.onSurface)
        .frame(width: DSStyle.Sizes.Icons.xxLarge, height: DSStyle.Sizes.Icons.xxLarge)
        .background(DSColor.surfaceContainerLow)
        .clipShape(Circle())
        .accessibilityHidden(true)

      Text(name)
        .font(DSTypography.Title.large)
        .foregroundColor(DSColor.onSurface)
        .frame(maxWidth: .infinity, alignment: .leading)

      if viewModel.registration != nil {
        Button(action: viewModel.onInfo) {
          Theme.shared.image.infoCircleImage
            .resizable()
            .scaledToFit()
            .frame(width: DSStyle.Sizes.Icons.medium, height: DSStyle.Sizes.Icons.medium)
            .foregroundColor(DSColor.onSurface)
            // 44pt minimum touch target (accessibility checklist §9)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(LocalizableStringKey.globalInfoButton.toString)
        .accessibilityIdentifier("rpInfoDetailsButton")
      }
    }
    .frame(minHeight: DSStyle.Sizes.Icons.xxLarge)
  }
}
