/*
 * Copyright (c) 2023 European Commission
 *
 * Licensed under the EUPL, Version 1.2 or - as soon they will be approved by the European
 * Commission - subsequent versions of the EUPL (the "Licence"); You may not use this work
 * except in compliance with the Licence.
 *
 * You may obtain a copy of the Licence at:
 * https://joinup.ec.europa.eu/software/page/eupl
 *
 * Unless required by applicable law or agreed to in writing, software distributed under
 * the Licence is distributed on an "AS IS" basis, WITHOUT WARRANTIES OR CONDITIONS OF
 * ANY KIND, either express or implied. See the Licence for the specific language
 * governing permissions and limitations under the Licence.
 */
import SwiftUI
import logic_ui
import logic_resources
import feature_common

struct PresentationLoadingView<Router: RouterHost, RequestItem: Sendable>: View {
  @ObservedObject private var viewModel: PresentationLoadingViewModel<Router, RequestItem>

  init(with viewModel: PresentationLoadingViewModel<Router, RequestItem>) {
    self.viewModel = viewModel
  }

  var body: some View {
    BaseLoadingView(with: viewModel.router, viewModel: viewModel)
      .sheet(isPresented: $viewModel.showWebView) {
        if let url = viewModel.url {
          NavigationView {
            VStack {
              Text("Loading: \(url.absoluteString)")
                .font(.caption)
                .foregroundColor(.gray)
                .padding()
              
              WebViewContainer(url: url)
              .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .navigationTitle("Trigger presentation")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
              ToolbarItem(placement: .navigationBarTrailing) {
                Button("Done") {
                  viewModel.showWebView.toggle()
                }
                .accessibilityIdentifier("closeWebViewButton")
              }
            }
          }
        }
      }
      .overlay {
          if let dialog = viewModel.errorDialog {
              PresentationErrorDialogView(config: dialog, onAction: viewModel.onErrorDialogAction, onLogConsent: viewModel.sendRecentLogs)
          }
      }
      .noInternetDialog(
        isPresented: $viewModel.isNoInternetDialogPresented,
        onRetry: viewModel.onNoInternetRetry,
        onCancel: viewModel.onNoInternetCancel
      )
      .sheet(isPresented: $viewModel.showPIDResetConfirmationPopup) {
        ConfirmationPopupView(viewModel: viewModel.confirmationPopupViewModel)
          .transition(.opacity)
          .zIndex(1)
      }
  }
}
