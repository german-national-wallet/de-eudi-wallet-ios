//
//  IssuanceConsentViewModel.swift
//  feature-issuance
//

import Foundation
import logic_ui
import logic_core
import feature_common
import logic_resources

struct IssuerDetails {
  let tradeName: String
  let legalName: String
  let identifier: String
  let country: String
  let supportURI: String
  let logo: Image
  let logoURL: String?
  // Valid HTTPS DPA page from the registration; the report button is shown only when present
  let reportURL: URL?
}

extension IssuerDetails {
  init(
    registration: WrpRegistrationPolicy?,
    fallbackTradeName: String = "",
    logo: Image,
    logoURL: String? = nil
  ) {
    self.init(
      tradeName: registration?.name ?? fallbackTradeName,
      legalName: registration?.subLn ?? "",
      identifier: registration?.sub ?? "",
      country: registration?.country ?? "",
      supportURI: registration?.supportURI ?? "",
      logo: logo,
      logoURL: logoURL,
      reportURL: registration?.supervisoryAuthority?.uri.flatMap { URL(string: $0) }
    )
  }
}

@Copyable
public struct IssuerDetailsViewState: ViewState {
  let config: UIConfig.IssuerDetailsViewConfig
}

public extension UIConfig {
  struct IssuerDetailsViewConfig: UIConfigType {
    let issuerDetails: IssuerDetails
    let certificate: EIDCertificateInfo?
    
    public var log: String {
      return "IssuerDetailsView"
    }
    
    init (
      issuerDetails: IssuerDetails
    ) {
      self.issuerDetails = issuerDetails
      self.certificate = nil
    }

    init(certificate: EIDCertificateInfo) {
      self.issuerDetails = IssuerDetails(registration: nil, logo: Theme.shared.image.buildingBlocks)
      self.certificate = certificate
    }
  }
}

final class IssuerDetailsViewModel<Router: RouterHost>: ViewModel<Router, IssuerDetailsViewState> {

  private let registrationLoader: (() async -> WrpRegistrationPolicy?)?
  private let openURL: @MainActor (URL) -> Void

  init(
    router: Router,
    config: any UIConfigType,
    registrationLoader: (() async -> WrpRegistrationPolicy?)? = nil,
    openURL: @escaping @MainActor (URL) -> Void = { UIApplication.shared.open($0) }
  ) {
    guard let config = config as? UIConfig.IssuerDetailsViewConfig else {
      fatalError("Config error :: config must be of type UIConfig.IssuerDetailsViewState")
    }
    self.registrationLoader = registrationLoader
    self.openURL = openURL
    super.init(
      router: router,
      initialState: .init(
        config: config
      )
    )
  }

  func doWork() {
  }

  func loadIssuerRegistration() async {
    guard viewState.config.certificate == nil,
          let registrationLoader,
          let registration = await registrationLoader()
    else { return }
    let current = viewState.config.issuerDetails
    setState {
      $0.copy(
        config: .init(
          issuerDetails: .init(
            registration: registration,
            fallbackTradeName: current.tradeName,
            logo: current.logo,
            logoURL: current.logoURL
          )
        )
      )
    }
  }

  func certificateValidity(_ certificate: EIDCertificateInfo) -> String {
    let formatter = DateFormatter()
    formatter.dateStyle = .long
    formatter.timeStyle = .none
    return "\(formatter.string(from: certificate.validFrom)) – \(formatter.string(from: certificate.validUntil))"
  }
  
  func reportProblem() {
    guard let url = viewState.config.issuerDetails.reportURL else { return }
    openURL(url)
  }
  
}
