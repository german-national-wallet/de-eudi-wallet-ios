//
//  SetupSuccessView.swift
//  feature-startup
//

import SwiftUI
import logic_ui
import logic_resources
import feature_common

struct SetupSuccessView<Router: RouterHost>: View {
  @ObservedObject private var viewModel: SetupSuccessViewModel<Router>
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  private let reducedMotionDisplayDuration: Duration = .seconds(1.5)

  init(with viewModel: SetupSuccessViewModel<Router>) {
    self.viewModel = viewModel
  }

  var body: some View {
    Group {
      if reduceMotion {
        reducedMotionContent
      } else {
        ContentSuccessView(
          successText: successText,
          onFinished: viewModel.onAnimationFinished
        )
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(DSColor.background)
    .navigationBarHidden(true)
    .navigationBarBackButtonHidden()
    .background(DisableSwipeBackGesture())
    .onAppear {
      UIAccessibility.post(notification: .screenChanged, argument: successText)
    }
    .task(id: reduceMotion) {
      guard reduceMotion else { return }
      do {
        try await Task.sleep(for: reducedMotionDisplayDuration)
      } catch {
        return
      }
      viewModel.onAnimationFinished()
    }
  }

  private var successText: String {
    LocalizableStringKey.appOnboardingSetupSuccessTitle.toString
  }

  private var reducedMotionContent: some View {
    VStack {
      Spacer()
      VideoAnimationView(asset: .successInline, size: 260, isPaused: true)
        .frame(width: 50, height: 50)
      DSTitleLabel(successText, alignment: .center)
        .padding(.top, DSStyle.Spacers.SPACING_LARGE_MEDIUM)
        .padding(.horizontal, DSStyle.Spacers.SPACING_MEDIUM)
        .frame(maxWidth: .infinity)
      Spacer()
    }
    .frame(maxWidth: .infinity)
  }
}
