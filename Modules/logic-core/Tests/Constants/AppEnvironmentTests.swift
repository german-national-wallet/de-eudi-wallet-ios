//
//  AppEnvironmentTests.swift
//  logic-core
//
//  Created by Ameen Qadri on 02.11.26.
//

import XCTest
@testable import logic_core

final class AppEnvironmentTests: XCTestCase {

  func testCredentialCatalogueLink_ThenPointsToEudiHubWithoutNavigation() throws {
    let url = try XCTUnwrap(AppEnvironment.credentialCatalogueLink)
    let components = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false))

    XCTAssertEqual(components.scheme, "https")
    XCTAssertEqual(components.host, "eudi-hub.gov.de")
    XCTAssertEqual(components.queryItems, [URLQueryItem(name: "showNavigation", value: "false")])
  }

  func testCredentialCatalogueLink_ThenMatchesDeviceLanguage() throws {
    let url = try XCTUnwrap(AppEnvironment.credentialCatalogueLink)
    let expectedPath = Locale.current.language.languageCode?.identifier == "de"
      ? "/de/credentials/nachweisuebersicht"
      : "/en/credentials/credential-overview"

    XCTAssertEqual(url.path, expectedPath)
  }

  // MARK: - supportFormLink

  func testSupportFormLink_WhenLinkIsValid_ThenAppendsTraceId() throws {
    let url = try XCTUnwrap(AppEnvironment.supportFormLink(from: "https://example.com/form", traceId: "abc123"))
    XCTAssertEqual(url.absoluteString, "https://example.com/form?trace_id=abc123")
  }

  func testSupportFormLink_WhenLinkHasQuery_ThenKeepsItAndAppendsTraceId() throws {
    let url = try XCTUnwrap(AppEnvironment.supportFormLink(from: "https://example.com/form?lang=de", traceId: "abc123"))
    XCTAssertEqual(url.absoluteString, "https://example.com/form?lang=de&trace_id=abc123")
  }

  func testSupportFormLink_WhenSchemeIsNotHTTP_ThenReturnsNil() {
    XCTAssertNil(AppEnvironment.supportFormLink(from: "javascript:alert(1)", traceId: "abc123"))
  }

  func testSupportFormLink_WhenLinkIsMissing_ThenReturnsNil() {
    XCTAssertNil(AppEnvironment.supportFormLink(from: nil, traceId: "abc123"))
  }
}
