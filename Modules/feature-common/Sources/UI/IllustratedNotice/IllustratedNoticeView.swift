//
//  IllustratedNoticeView.swift
//  feature-common
//
//

import SwiftUI
import logic_ui
import logic_resources
import logic_core

public struct IllustratedNoticeView: View {
  private let config: IllustratedNoticeUiConfig
  private let onBack: () -> Void

  @State private var isRedirectDialogPresented = false
  @State private var isCancelDialogPresented = false

  public init(config: any UIConfigType, onBack: @escaping () -> Void) {
    guard let config = config as? IllustratedNoticeUiConfig else {
      fatalError("IllustratedNoticeView:: Invalid configuraton")
    }
    self.config = config
    self.onBack = onBack
  }

  public var body: some View {
    ContentScreenView(padding: .zero, background: DSColor.background) {
      ScrollView {
        VStack(alignment: .leading, spacing: 0) {
          illustration

          VStack(alignment: .leading, spacing: DSStyle.Spacers.SPACING_MEDIUM) {
            DSTitleLabel(config.title)
              .frame(maxWidth: .infinity, alignment: .leading)
              .accessibilityAddTraits(.isHeader)

            DSBodyLabel(config.message)
              .fixedSize(horizontal: false, vertical: true)

            if let banner = config.banner {
              DSBannerView(style: .info, message: banner)
            }
          }
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.horizontal, DSStyle.Spacers.SPACING_MEDIUM)
          .padding(.top, DSStyle.Spacers.SPACING_LARGE)
        }
      }

      VStack(spacing: DSStyle.Spacers.SPACING_SMALL) {
        DSPrimaryButton(
          title: config.primaryButtonTitle.toString,
          trailingIcon: trailingIcon,
          action: performPrimaryAction
        )

        if let secondaryButtonTitle = config.secondaryButtonTitle, let onSecondary = config.onSecondary {
          DSSecondaryButton(title: secondaryButtonTitle.toString, action: onSecondary)
        }
      }
      .padding(.horizontal, DSStyle.Spacers.SPACING_MEDIUM)
      .padding(.top, DSStyle.Spacers.SPACING_SMALL)
      .padding(.bottom, DSStyle.Spacers.SPACING_LARGE)
    }
    .ignoresSafeArea(edges: .top)
    .redirectConfirmationDialog(
      isPresented: $isRedirectDialogPresented,
      url: redirectURL
    ) { url in
      UIApplication.shared.open(url)
    }
    .cancelConfirmationDialog(isPresented: $isCancelDialogPresented) {
      config.onClose?()
    }
    .background {
      if config.onClose != nil {
        DisableSwipeBackGesture()
      }
    }
  }

  @ViewBuilder private var illustration: some View {
    ZStack(alignment: config.onClose == nil ? .topLeading : .topTrailing) {
      if let image = config.illustration {
        image
          .resizable()
          .scaledToFill()
          .frame(maxWidth: .infinity)
          .aspectRatio(1, contentMode: .fit)
          .clipped()
      } else {
        DSColor.surfaceContainer
          .frame(maxWidth: .infinity)
          .aspectRatio(1, contentMode: .fit)
      }
      
      if config.onClose != nil {
        closeButton
      } else {
        backButton
      }
    }
  }

  private var backButton: some View {
    Button(action: onBack) {
      overlayIcon(Theme.shared.image.arrowBackIcon)
    }
    .padding(.horizontal, DSStyle.Spacers.SPACING_MEDIUM)
    .padding(.top, DSStyle.Spacers.SPACING_EXTRA_LARGE)
    .accessibilityLabel(Text(LocalizableStringKey.back.toLocalizedStringKey))
  }

  private var closeButton: some View {
    Button {
      isCancelDialogPresented = true
    } label: {
      overlayIcon(Theme.shared.image.xmark)
    }
    .padding(.horizontal, DSStyle.Spacers.SPACING_MEDIUM)
    .padding(.top, DSStyle.Spacers.SPACING_EXTRA_LARGE)
    .accessibilityLabel(Text(LocalizableStringKey.globalCloseButtonA11y.toLocalizedStringKey))
    .accessibilityIdentifier("headerCloseButton")
  }

  private func overlayIcon(_ icon: Image) -> some View {
    icon
      .renderingMode(.template)
      .resizable()
      .scaledToFit()
      .frame(width: DSStyle.Sizes.Icons.large, height: DSStyle.Sizes.Icons.large)
      .foregroundColor(DSColor.onBackground)
      .padding(DSStyle.Spacers.SPACING_SMALL)
      .background(DSColor.secondaryContainer, in: Circle())
      .iconButtonSlot()
  }

  private var trailingIcon: Image? {
    switch config.primaryAction {
    case .findBurgeramt, .openAusweisApp: Theme.shared.image.externalLink
    case .dismiss: nil
    }
  }

  private var redirectURL: URL? {
    switch config.primaryAction {
    case .findBurgeramt: AppEnvironment.burgeramtServiceLink
    case .openAusweisApp: AppEnvironment.ausweisAppStoreLink
    case .dismiss: nil
    }
  }

  private func performPrimaryAction() {
    switch config.primaryAction {
    case .findBurgeramt, .openAusweisApp:
      isRedirectDialogPresented = true
    case .dismiss:
      onBack()
    }
  }
}
