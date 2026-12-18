//
//  RPDetailsViewModelTests.swift
//  feature-presentation
//

import XCTest
import Cuckoo
@testable import logic_core
@testable import feature_common
@testable import feature_presentation
@testable import feature_test

@MainActor
final class RPDetailsViewModelTests: XCTestCase {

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

  func testInit_ThenMapsRegistrationIntoConfig() {
    let sut = makeSut(reportURL: nil)

    XCTAssertEqual(sut.viewState.config.title, "BVG Mobilität")
    XCTAssertEqual(sut.viewState.config.name, "BVG AöR")
    XCTAssertEqual(sut.viewState.config.identifier, "DE-123")
    XCTAssertNotNil(sut.viewState.config.country)
  }

  func testOnReport_WhenHttpsURL_ThenOpensIt() {
    let url = URL(string: "https://dpa.example")!
    let sut = makeSut(reportURL: url)

    sut.onReport()

    XCTAssertEqual(openedURLs, [url])
  }

  func testBackButtonTapped_ThenPops() {
    stub(router) { mock in
      when(mock.pop()).thenDoNothing()
    }

    makeSut(reportURL: nil).backButtonTapped()

    verify(router).pop()
  }

  private func makeSut(reportURL: URL?) -> RPDetailsViewModel<MockRouterHost> {
    RPDetailsViewModel(
      router: router,
      config: RPDetailsConfig(
        relyingParty: "BVG Mobilität",
        registration: RelyingPartyRegistration(legalName: "BVG AöR", country: "DE", identifier: "DE-123"),
        reportURL: reportURL
      ),
      openURL: { [weak self] in self?.openedURLs.append($0) }
    )
  }
}
