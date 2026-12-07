//
//  ConfirmationPopupView.swift
//  feature-common
//

import SwiftUI
import logic_ui

public struct ConfirmationPopupView: View {
    @ObservedObject var viewModel: ConfirmationPopupViewModel

    public init(viewModel: ConfirmationPopupViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
      ZStack {
        Color.black.opacity(0.4)
          .edgesIgnoringSafeArea(.all)
        VStack(spacing: 16) {
          if let titleIcon = viewModel.titleIcon {
            titleIcon
              .resizable()
              .frame(width: 30, height: 30)
              .foregroundStyle(DSColor.error)
          }

          HStack {
            if let infoIcon = viewModel.infoIcon {
              infoIcon
                .resizable()
                .foregroundStyle(DSColor.primary)
                .frame(width: 30, height: 30)
            }

            Text(viewModel.title)
              .font(DSTypography.Title.large)
              .fontWeight(DSStyle.FontWeight.medium_500)
              .foregroundStyle(DSColor.onSurface)
              .multilineTextAlignment(.center)
          }
            VStack(alignment: .leading, spacing: DSStyle.Spacers.SPACING_SMALL) {
              HStack {
                Text(viewModel.displayedDetail)
                  .font(DSTypography.Body.medium)
                  .fontWeight(DSStyle.FontWeight.regular_400)
                  .foregroundStyle(DSColor.onSurface)
                  .multilineTextAlignment(.center)
                  .frame(maxWidth: .infinity)
                Spacer()
              }
          
              TechnicalErrorDetailsView(errorCode: viewModel.errorCode, traceId: viewModel.traceId)
            
          }
          .frame(maxWidth: .infinity)
          
          VStack {
            if let primaryTitle = viewModel.primaryButtontitle {
              DSPrimaryButton(title: primaryTitle, trailingIcon: viewModel.primaryButtonTrailingIcon) {
                viewModel.onConfirm()
              }
            }
            if let secondaryTitle = viewModel.secondaryButtontitle {
              DSSecondaryButton(
                title: secondaryTitle,
                action: viewModel.onCancel
              )
            }
            ErrorSupportButtons(traceId: viewModel.traceId, onSendReport: viewModel.onLogConsent)
          }
        }
        .padding(24)
        .background(DSColor.background)
        .cornerRadius(16)
        .shadow(radius: 8)
        .padding(32)
      }
    }
}
