//
//  LastTryPinView.swift
//  feature-common
//

import SwiftUI
import logic_ui
import logic_resources

public struct LastTryPinView: View {
  private let config: LastTryPinUiConfig

  @State private var isInfoSheetPresented = false
  @State private var isCancelDialogPresented = false

  public init(config: any UIConfigType) {
    guard let config = config as? LastTryPinUiConfig else {
      fatalError("LastTryPinView:: Invalid configuraton")
    }
    self.config = config
  }

  public var body: some View {
    IllustratedIntroView(
      config: IntroConfig(
        style: .illustrated,
        title: config.title.toString,
        titleAccessibilityId: "lastTryPinTitle",
        body: config.paragraph.toString,
        illustration: config.illustration,
        illustrationAccessibilityLabel: config.illustrationAccessibilityLabel?.toString,
        illustrationLayout: config.illustrationLayout,
        primaryAction: IntroConfig.Action(
          title: config.primaryButtonTitle.toString,
          accessibilityId: "lastTryPinPrimaryButton",
          handler: config.onPrimary
        ),
        secondaryAction: IntroConfig.Action(
          title: config.secondaryButtonTitle.toString,
          accessibilityId: "lastTryPinSecondaryButton",
          icon: Theme.shared.image.help,
          handler: { isInfoSheetPresented = true }
        ),
        onClose: { isCancelDialogPresented = true }
      )
    )
    .sheet(isPresented: $isInfoSheetPresented) {
      infoSheet
    }
    .cancelConfirmationDialog(
      isPresented: $isCancelDialogPresented,
      onConfirm: config.onClose
    )
    .background(DisableSwipeBackGesture())
  }

  @ViewBuilder private var infoSheet: some View {
    switch config.infoSheet {
    case .cardPin(let onSetCardPin):
      CardPinLetterInfoSheetView(
        onSetCardPin: {
          isInfoSheetPresented = false
          onSetCardPin()
        },
        onClose: { isInfoSheetPresented = false }
      )
      .presentationDetents([.fraction(0.9)])
    case .transportPin:
      TransportPinInfoSheetView(onClose: { isInfoSheetPresented = false })
        .dsSheet()
    }
  }
}
