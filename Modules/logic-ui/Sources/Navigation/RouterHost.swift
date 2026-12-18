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

public protocol RouterHost {
  @MainActor func push(with route: AppRoute)
  @MainActor func popTo(with route: AppRoute, inclusive: Bool, animated: Bool)
  @MainActor func pop(animated: Bool)
  @MainActor func pop()
  @MainActor func popTo(with route: AppRoute, inclusive: Bool)
  @MainActor func popTo(with route: AppRoute)
  @MainActor func resetNavigation(to route: AppRoute)
  @MainActor func composeApplication() -> AnyView
  @MainActor func getCurrentScreen() -> AppRoute?
  @MainActor func getToolbarConfig() -> UIConfig.ToolBar
  @MainActor func userIsLoggedInWithDocuments() -> Bool
  @MainActor func userIsLoggedInWithNoDocuments() -> Bool
  @MainActor func isScreenForeground(with route: AppRoute) -> Bool
  @MainActor func isScreenOnBackStack(with route: AppRoute) -> Bool
}

public extension RouterHost {

  /// Unwinds the current flow back to whichever screen the wallet starts on.
  ///
  /// A wallet that still holds no documents starts on the add-document screen
  /// rather than the overview (see `StartupInteractor`), so the overview is not
  /// on the back stack and a bare `popTo(.dashboard)` is a no-op there — which
  /// silently leaves cancel buttons doing nothing. Both branches pop: pushing
  /// the overview instead would strand the abandoned flow underneath it.
  @MainActor func cancelToStart() {
    let dashboard = AppRoute.featureDashboardModule(.dashboard)

    if isScreenOnBackStack(with: dashboard) {
      popTo(with: dashboard)
    } else {
      popTo(with: .featureIssuanceModule(.issuanceAddDocument(config: NoConfig())))
    }
  }

  @MainActor func cancelToDashboard() {
    let dashboard = AppRoute.featureDashboardModule(.dashboard)

    if isScreenOnBackStack(with: dashboard) {
      popTo(with: dashboard)
    } else {
      push(with: dashboard)
    }
  }

  @MainActor func continueIssuanceAfterPinChange(
    issuanceVerificationInteractor: IssuanceVerificationInteractor?
  ) {
    let overview = AppRoute.featureIssuanceModule(
      .issuanceProcessOverviewView(issuanceVerificationInteractor: issuanceVerificationInteractor)
    )
    let pinKnowledge = AppRoute.featureIssuanceModule(
      .issuanceOnboardingInstructionView(issuanceVerificationInteractor: nil)
    )

    if isScreenOnBackStack(with: overview) {
      popTo(with: overview)
    } else {
      if isScreenOnBackStack(with: pinKnowledge) {
        popTo(with: pinKnowledge)
      }
      push(with: overview)
    }
  }

  /// Unwinds a failed PID issuance back to where the user starts adding the ID again.
  ///
  /// Both ways into PID issuance push the onboarding card (from add-document on first use,
  /// straight from the overview when the PID is re-added), so the card is the common restart
  /// point. Add-document is the fallback for a flow that skipped the card, and `cancelToStart()`
  /// covers anything else, so the button never ends up doing nothing.
  ///
  /// No server-side cleanup here: every way back into PID issuance goes through
  /// `PARInteractor.fetchPushAuthorisationRequest()`, which removes all pending documents
  /// before requesting a fresh PAR.
  @MainActor func restartIssuance() {
    let onboardingCard = AppRoute.featureIssuanceModule(.issuanceOnboardingCardView)
    let addDocument = AppRoute.featureIssuanceModule(.issuanceAddDocument(config: NoConfig()))

    if isScreenOnBackStack(with: onboardingCard) {
      popTo(with: onboardingCard)
    } else if isScreenOnBackStack(with: addDocument) {
      popTo(with: addDocument)
    } else {
      cancelToStart()
    }
  }
}

public final class PreviewRouter: RouterHost {

  public init() {}

  public func push(with route: AppRoute) {}

  public func popTo(with route: AppRoute, inclusive: Bool, animated: Bool) {}

  public func popTo(with route: AppRoute, inclusive: Bool) {}

  public func popTo(with route: AppRoute) {}

  public func resetNavigation(to route: AppRoute) {}

  public func pop(animated: Bool) {}

  public func pop() {}

  public func composeApplication() -> AnyView { EmptyView().eraseToAnyView() }

  public func getCurrentScreen() -> AppRoute? { .none }

  public func getToolbarConfig() -> UIConfig.ToolBar { .init(.clear) }

  public func userIsLoggedInWithDocuments() -> Bool {
    false
  }

  public func userIsLoggedInWithNoDocuments() -> Bool {
    true
  }

  public func isScreenForeground(with route: AppRoute) -> Bool {
    false
  }

  public func isScreenOnBackStack(with route: AppRoute) -> Bool {
    true
  }
}

public extension RouterHost {
  @MainActor func resetNavigation(to route: AppRoute) {}
}
