//
//  RPDetailsViewModel.swift
//  feature-presentation
//

import Foundation
import logic_ui
import logic_core
import logic_resources

struct RPDetailsConfig: UIConfigType, Equatable {
  let title: String
  let name: String?
  let country: String?
  let identifier: String?
  let reportURL: URL?

  var log: String { "RPDetailsView" }

  init(relyingParty: String, registration: RelyingPartyRegistration, reportURL: URL?) {
    self.title = relyingParty
    self.name = registration.legalName
    self.country = registration.country.map { Locale.current.localizedString(forRegionCode: $0) ?? $0 }
    self.identifier = registration.identifier
    self.reportURL = reportURL
  }
}

@Copyable
struct RPDetailsViewState: ViewState {
  let config: RPDetailsConfig
}

final class RPDetailsViewModel<Router: RouterHost>: ViewModel<Router, RPDetailsViewState> {

  private let openURL: @MainActor (URL) -> Void

  init(
    router: Router,
    config: any UIConfigType,
    openURL: @escaping @MainActor (URL) -> Void = { UIApplication.shared.open($0) }
  ) {
    guard let config = config as? RPDetailsConfig else {
      fatalError("Config error :: config must be of type RPDetailsConfig")
    }
    self.openURL = openURL
    super.init(router: router, initialState: .init(config: config))
  }

  func onReport() {
    guard let url = viewState.config.reportURL else { return }
    openURL(url)
  }
}
