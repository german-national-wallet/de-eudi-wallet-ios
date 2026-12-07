//
//  AppIntroViewModel.swift
//  feature-startup
//

import Foundation
import logic_ui
import logic_resources

final class AppIntroViewModel<Router: RouterHost>: ViewModel<Router, AppIntroState> {

  private let pausableAnimationMinimumDuration: TimeInterval = 5
  private let interactor: StartupInteractor
  private let continueRoute: AppRoute
  private let animationDurationLoader: (VideoAsset) async -> TimeInterval?

  init(
    router: Router,
    config: any UIConfigType,
    interactor: StartupInteractor,
    animationDurationLoader: @escaping (VideoAsset) async -> TimeInterval? = { await $0.duration() }
  ) {
    guard let config = config as? AppIntroUiConfig else {
      fatalError("Config error :: config must be of type AppIntroUiConfig")
    }
    self.interactor = interactor
    self.continueRoute = config.continueRoute
    self.animationDurationLoader = animationDurationLoader
    super.init(
      router: router,
      initialState: AppIntroState(
        page: config.page,
        isAnimationPaused: false,
        isAnimationToggleVisible: false
      )
    )
  }

  func loadAnimationDuration() async {
    let duration = await animationDurationLoader(viewState.page.videoAsset) ?? 0
    let isVisible = duration >= pausableAnimationMinimumDuration
    setState { $0.copy(isAnimationToggleVisible: isVisible) }
  }

  func onPrimaryTapped() {
    if let next = viewState.page.next {
      showPage(next)
    } else {
      completeIntro()
    }
  }

  func onSwipedToNextPage() {
    guard let next = viewState.page.next else { return }
    showPage(next)
  }

  func onSwipedToPreviousPage() {
    guard viewState.page.showsBackButton else { return }
    router.pop()
  }

  func onSkipTapped() {
    completeIntro()
  }

  func onBackTapped() {
    router.pop()
  }

  func toggleAnimation() {
    setState { $0.copy(isAnimationPaused: !$0.isAnimationPaused) }
  }

  func pauseAnimation() {
    guard !viewState.isAnimationPaused else { return }
    setState { $0.copy(isAnimationPaused: true) }
  }

  private func showPage(_ page: AppIntroPage) {
    router.push(
      with: .featureStartupModule(
        .appIntro(config: AppIntroUiConfig(page: page, continueRoute: continueRoute))
      )
    )
  }

  private func completeIntro() {
    interactor.markAppIntroSeen()
    router.push(with: continueRoute)
  }
}
