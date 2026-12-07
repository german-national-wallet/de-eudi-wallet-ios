/*
 * Copyright (c) 2023 European Commission
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */
import Foundation
import SwiftUI
import logic_ui
import logic_resources
import logic_core
import CodeScanner

public struct ScannerView<Router: RouterHost>: View {

  @ObservedObject private var viewModel: ScannerViewModel<Router>
  @Environment(\.scenePhase) private var scenePhase

  public init(with viewModel: ScannerViewModel<Router>) {
    self.viewModel = viewModel
  }

  public var body: some View {
    ContentScreenView(
      padding: SPACING_NONE,
      background: DSColor.onBackground,
      backgroundIgnoresSafeArea: true
    ) {
      content(
        viewState: viewModel.viewState,
        onError: viewModel.onError,
        onEnableCamera: viewModel.onErrorClick,
        onClose: viewModel.pop
      ) { scanResult in
        viewModel.onResult(scanResult: scanResult)
      }
    }
    .onChange(of: scenePhase) { _, phase in
      if phase == .active {
        viewModel.onSceneActive()
      }
    }
  }
}

private enum ScannerLayout {
  static let scrimOpacity: Double = 0.75
  static let cameraIconSize: CGFloat = 40
}

private struct CutoutAnchorKey: PreferenceKey {
  static var defaultValue: Anchor<CGRect>? { nil }

  static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
    value = value ?? nextValue()
  }
}

@MainActor
@ViewBuilder
private func content(
  viewState: ScannerState,
  onError: @escaping () -> Void,
  onEnableCamera: @escaping () -> Void,
  onClose: @escaping () -> Void,
  onResult: @escaping (_ scanResult: String) -> Void
) -> some View {
  if viewState.error != nil {
    cameraAccessDenied(
      onEnableCamera: onEnableCamera,
      onClose: onClose
    )
  } else {
    ZStack {
      CodeScannerView(
        codeTypes: [.qr],
        scanMode: .continuous,
        scanInterval: 1.0,
        showViewfinder: false,
        shouldVibrateOnSuccess: false
      ) { response in
        switch response {
        case .success(let result):
          onResult(result.string)
        case .failure:
          onError()
        }
      }
      .ignoresSafeArea()

      scannerOverlay(viewState: viewState, onClose: onClose)
    }
  }
}

@MainActor
@ViewBuilder
private func scannerOverlay(
  viewState: ScannerState,
  onClose: @escaping () -> Void
) -> some View {
  VStack(spacing: SPACING_NONE) {
    VStack(spacing: SPACING_EXTRA_SMALL) {
      Text(viewState.title)
        .font(DSTypography.Title.large)
        .foregroundStyle(Theme.shared.color.white)
        .accessibilityAddTraits(.isHeader)

      Text(viewState.caption)
        .font(DSTypography.Body.large)
        .foregroundStyle(Theme.shared.color.white)
        .fixedSize(horizontal: false, vertical: true)
    }
    .multilineTextAlignment(.center)
    .padding(.horizontal, SPACING_LARGE)
    .padding(.top, SPACING_EXTRA_LARGE)

    Color.clear
      .aspectRatio(1, contentMode: .fit)
      .anchorPreference(key: CutoutAnchorKey.self, value: .bounds) { $0 }
      .padding(.horizontal, SPACING_LARGE)
      .padding(.top, SPACING_LARGE)
      .accessibilityHidden(true)

    if viewState.showInformativeText {
      DSBannerView(style: .warning, message: viewState.informativeTest)
        .padding(.horizontal, SPACING_LARGE_MEDIUM)
        .padding(.top, SPACING_MEDIUM)
        .transition(.opacity)
    }

    Spacer(minLength: SPACING_MEDIUM)

    DSSecondaryButton(
      title: LocalizableStringKey.globalCloseButton.toString,
      backgroundColor: DSColor.tertiaryContainer,
      action: onClose
    )
    .padding(.horizontal, SPACING_LARGE_MEDIUM)
    .padding(.bottom, SPACING_MEDIUM)
  }
  .frame(maxWidth: .infinity, maxHeight: .infinity)
  .backgroundPreferenceValue(CutoutAnchorKey.self) { anchor in
    GeometryReader { proxy in
      scrim(
        size: proxy.size,
        cutout: anchor.map { proxy[$0] }
      )
    }
    .ignoresSafeArea()
  }
  .animation(.easeInOut, value: viewState.showInformativeText)
}

@MainActor
private func scrim(size: CGSize, cutout: CGRect?) -> some View {
  Path { path in
    path.addRect(CGRect(origin: .zero, size: size))
    if let cutout {
      path.addRoundedRect(
        in: cutout,
        cornerSize: CGSize(
          width: DSStyle.Sizes.CornerRadius.medium,
          height: DSStyle.Sizes.CornerRadius.medium
        )
      )
    }
  }
  .fill(DSColor.scrim.opacity(ScannerLayout.scrimOpacity), style: FillStyle(eoFill: true))
  .accessibilityHidden(true)
}

@MainActor
@ViewBuilder
private func cameraAccessDenied(
  onEnableCamera: @escaping () -> Void,
  onClose: @escaping () -> Void
) -> some View {
  VStack(spacing: SPACING_NONE) {
    Spacer()

    VStack(spacing: SPACING_MEDIUM_LARGE) {
      VStack(spacing: SPACING_SMALL) {
        Theme.shared.image.camera
          .resizable()
          .scaledToFit()
          .frame(width: ScannerLayout.cameraIconSize, height: ScannerLayout.cameraIconSize)
          .foregroundStyle(Theme.shared.color.white)
          .accessibilityHidden(true)

        Text(LocalizableStringKey.cameraError)
          .font(DSTypography.Headline.medium)
          .foregroundStyle(Theme.shared.color.white)
          .accessibilityAddTraits(.isHeader)
      }

      Text(LocalizableStringKey.noCameraAccessParagraph)
        .font(DSTypography.Body.large)
        .foregroundStyle(Theme.shared.color.white)
    }
    .multilineTextAlignment(.center)
    .fixedSize(horizontal: false, vertical: true)
    .padding(.horizontal, SPACING_MEDIUM)

    Spacer()

    VStack(spacing: SPACING_SMALL) {
      DSPrimaryButton(
        title: LocalizableStringKey.noCameraAccessPrimaryButton.toString,
        trailingIcon: Theme.shared.image.externalLink,
        action: onEnableCamera
      )

      DSSecondaryButton(
        title: LocalizableStringKey.globalCloseButton.toString,
        backgroundColor: Theme.shared.color.white,
        action: onClose
      )
    }
    .padding(.horizontal, SPACING_MEDIUM)
    .padding(.top, SPACING_SMALL)
    .padding(.bottom, SPACING_MEDIUM)
  }
  .frame(maxWidth: .infinity, maxHeight: .infinity)
  .background(DSColor.onBackground.ignoresSafeArea())
}

#Preview("Scanner") {
  let config = ScannerUiConfig(
    flow: .issuing(
      IssuanceFlowUiConfig(flow: .extraDocument)
    )
  )
  let viewState = ScannerState(
    config: config,
    error: nil,
    showInformativeText: true,
    informativeTest: config.flow.informativeText,
    allowScanning: true
  )

  ContentScreenView(padding: SPACING_NONE, background: DSColor.onBackground) {
    content(
      viewState: viewState,
      onError: {},
      onEnableCamera: {},
      onClose: {},
      onResult: { _ in }
    )
  }
}

#Preview("Camera access denied") {
  let config = ScannerUiConfig(flow: .presentation)
  let viewState = ScannerState(
    config: config,
    error: .cameraError,
    showInformativeText: false,
    informativeTest: config.flow.informativeText,
    allowScanning: true
  )

  ContentScreenView(padding: SPACING_NONE, background: DSColor.onBackground) {
    content(
      viewState: viewState,
      onError: {},
      onEnableCamera: {},
      onClose: {},
      onResult: { _ in }
    )
  }
}
