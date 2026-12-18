//
//  IssuerDetailsViewModelTests.swift
//  feature-issuance
//
//  Created by Ameen Qadri on 05.11.26.
//

import XCTest
import Cuckoo
import SwiftUI
import logic_core
import logic_ui
@testable import feature_issuance

@MainActor
final class IssuerDetailsViewModelTests: XCTestCase {

  private var router: MockRouterHost!
  private var openedURLs: [URL] = []

  override func setUp() {
    super.setUp()
    router = MockRouterHost()
    openedURLs = []
  }

  override func tearDown() {
    router = nil
    super.tearDown()
  }

  func testLoadIssuerRegistration_WhenRegistrationResolves_ThenShowsRegistrationFields() async {
    let registration = WrpRegistrationPolicy(
      sub: "DP:DE-du-f553fd5845a0ee9c936c1ac60af8cad8479627a3",
      country: "DE",
      credentials: [],
      supportURI: "https://www.bundesdruckerei.de/de/support",
      name: "Bundesdruckerei GmbH",
      subLn: "Bundesdruckerei GmbH"
    )
    let sut = makeSUT(registrationLoader: { registration })

    await sut.loadIssuerRegistration()

    let details = sut.viewState.config.issuerDetails
    XCTAssertEqual(details.tradeName, "Bundesdruckerei GmbH")
    XCTAssertEqual(details.legalName, "Bundesdruckerei GmbH")
    XCTAssertEqual(details.identifier, "DP:DE-du-f553fd5845a0ee9c936c1ac60af8cad8479627a3")
    XCTAssertEqual(details.country, "DE")
    XCTAssertEqual(details.supportURI, "https://www.bundesdruckerei.de/de/support")
  }

  func testLoadIssuerRegistration_WhenRegistrationHasNoName_ThenKeepsProvidedNameAndLogo() async {
    let registration = WrpRegistrationPolicy(sub: "LEIXG-123456789", country: "EU", credentials: [])
    let sut = makeSUT(
      registrationLoader: { registration },
      tradeName: "Example Issuer",
      logoURL: "https://issuer.example/logo.png"
    )

    await sut.loadIssuerRegistration()

    let details = sut.viewState.config.issuerDetails
    XCTAssertEqual(details.tradeName, "Example Issuer")
    XCTAssertEqual(details.identifier, "LEIXG-123456789")
    XCTAssertEqual(details.logoURL, "https://issuer.example/logo.png")
  }

  func testLoadIssuerRegistration_WhenRegistrationIsUnavailable_ThenKeepsProvidedDetails() async {
    var loaderCalls = 0
    let sut = makeSUT(
      registrationLoader: {
        loaderCalls += 1
        return nil
      },
      tradeName: "Example Issuer",
      logoURL: "https://issuer.example/logo.png"
    )

    await sut.loadIssuerRegistration()

    let details = sut.viewState.config.issuerDetails
    XCTAssertEqual(loaderCalls, 1)
    XCTAssertEqual(details.tradeName, "Example Issuer")
    XCTAssertEqual(details.identifier, "")
    XCTAssertEqual(details.logoURL, "https://issuer.example/logo.png")
  }

  func testLoadIssuerRegistration_WhenNoLoader_ThenKeepsProvidedDetails() async {
    let sut = makeSUT(registrationLoader: nil, tradeName: "Example Issuer")

    await sut.loadIssuerRegistration()

    XCTAssertEqual(sut.viewState.config.issuerDetails.tradeName, "Example Issuer")
  }

  func testLoadIssuerRegistration_WhenShowingCertificate_ThenKeepsCertificateWithoutLoadingRegistration() async {
    let certificate = EIDCertificateInfo(
      subjectName: "Test Provider",
      subjectURL: "https://provider.example",
      issuerName: "Test Issuer",
      issuerURL: "https://issuer.example",
      termsOfUsage: "Data protection authority",
      validFrom: Date(timeIntervalSince1970: 0),
      validUntil: Date(timeIntervalSince1970: 86_400)
    )
    var loaderCalls = 0
    let sut = IssuerDetailsViewModel(
      router: router,
      config: UIConfig.IssuerDetailsViewConfig(certificate: certificate),
      registrationLoader: {
        loaderCalls += 1
        return nil
      }
    )

    await sut.loadIssuerRegistration()

    XCTAssertEqual(sut.viewState.config.certificate, certificate)
    XCTAssertEqual(loaderCalls, 0)
  }

  func testCertificateValidity_WhenFormatted_ThenContainsBothDates() {
    let certificate = EIDCertificateInfo(
      subjectName: "Test Provider",
      subjectURL: "https://provider.example",
      issuerName: "Test Issuer",
      issuerURL: "https://issuer.example",
      termsOfUsage: "Data protection authority",
      validFrom: Date(timeIntervalSince1970: 0),
      validUntil: Date(timeIntervalSince1970: 86_400)
    )
    let sut = makeSUT(registrationLoader: nil)
    let formatter = DateFormatter()
    formatter.dateStyle = .long
    formatter.timeStyle = .none

    let validity = sut.certificateValidity(certificate)

    XCTAssertEqual(
      validity,
      "\(formatter.string(from: certificate.validFrom)) – \(formatter.string(from: certificate.validUntil))"
    )
  }

  func testLoadIssuerRegistration_WhenSupervisoryAuthorityURIIsPresent_ThenSetsReportURL() async {
    let registration = makeRegistration(supervisoryAuthorityURI: "https://www.bfdi.bund.de")
    let sut = makeSUT(registrationLoader: { registration })

    await sut.loadIssuerRegistration()

    XCTAssertEqual(sut.viewState.config.issuerDetails.reportURL, URL(string: "https://www.bfdi.bund.de"))
  }

  func testLoadIssuerRegistration_WhenSupervisoryAuthorityURIIsHTTP_ThenSetsReportURL() async {
    let registration = makeRegistration(supervisoryAuthorityURI: "http://www.bfdi.bund.de")
    let sut = makeSUT(registrationLoader: { registration })

    await sut.loadIssuerRegistration()

    XCTAssertEqual(sut.viewState.config.issuerDetails.reportURL, URL(string: "http://www.bfdi.bund.de"))
  }

  func testLoadIssuerRegistration_WhenSupervisoryAuthorityURIIsEmpty_ThenReportURLIsNil() async {
    let registration = makeRegistration(supervisoryAuthorityURI: "")
    let sut = makeSUT(registrationLoader: { registration })

    await sut.loadIssuerRegistration()

    XCTAssertNil(sut.viewState.config.issuerDetails.reportURL)
  }

  func testLoadIssuerRegistration_WhenSupervisoryAuthorityIsMissing_ThenReportURLIsNil() async {
    let registration = makeRegistration(supervisoryAuthorityURI: nil)
    let sut = makeSUT(registrationLoader: { registration })

    await sut.loadIssuerRegistration()

    XCTAssertNil(sut.viewState.config.issuerDetails.reportURL)
  }

  func testReportProblem_WhenReportURLIsSet_ThenOpensReportURL() async {
    let registration = makeRegistration(supervisoryAuthorityURI: "https://www.bfdi.bund.de")
    let sut = makeSUT(registrationLoader: { registration })
    await sut.loadIssuerRegistration()

    sut.reportProblem()

    XCTAssertEqual(openedURLs, [URL(string: "https://www.bfdi.bund.de")!])
  }

  func testReportProblem_WhenReportURLIsMissing_ThenOpensNothing() {
    let sut = makeSUT(registrationLoader: nil)

    sut.reportProblem()

    XCTAssertTrue(openedURLs.isEmpty)
  }

  private func makeRegistration(supervisoryAuthorityURI: String?) -> WrpRegistrationPolicy {
    WrpRegistrationPolicy(
      sub: "DP:DE-du-f553fd5845a0ee9c936c1ac60af8cad8479627a3",
      credentials: [],
      supervisoryAuthority: supervisoryAuthorityURI.map { SupervisoryAuthority(uri: $0) }
    )
  }

  private func makeSUT(
    registrationLoader: (() async -> WrpRegistrationPolicy?)?,
    tradeName: String = "",
    logoURL: String? = nil
  ) -> IssuerDetailsViewModel<MockRouterHost> {
    IssuerDetailsViewModel(
      router: router,
      config: UIConfig.IssuerDetailsViewConfig(
        issuerDetails: IssuerDetails(
          tradeName: tradeName,
          legalName: "",
          identifier: "",
          country: "",
          supportURI: "",
          logo: Image(systemName: "building"),
          logoURL: logoURL,
          reportURL: nil
        )
      ),
      registrationLoader: registrationLoader,
      openURL: { [weak self] url in self?.openedURLs.append(url) }
    )
  }
}
