//
//  WebAuthenticationFlowHandlerTests.swift
//  logic-core
//

import XCTest
import AuthenticationServices
import EudiWalletKit
@testable import logic_core

@MainActor
final class WebAuthenticationFlowHandlerTests: XCTestCase {

  private let authURL = URL(string: "https://eaa.example.com/authorize?request_uri=urn:x")!

  func testMakeSession_WhenRedirectIsHttps_ThenSessionIsNotEphemeral() throws {
    let session = try WebAuthenticationFlowHandler.makeSession(
      authorizationURL: authURL,
      redirectURI: URL(string: "https://dev.d-you.gov.de/authorization")!,
      completionHandler: { _, _ in }
    )

    XCTAssertFalse(session.prefersEphemeralWebBrowserSession)
  }

  func testMakeSession_WhenRedirectIsCustomScheme_ThenSessionIsNotEphemeral() throws {
    let session = try WebAuthenticationFlowHandler.makeSession(
      authorizationURL: authURL,
      redirectURI: URL(string: "eudi-openid4ci://authorize")!,
      completionHandler: { _, _ in }
    )

    XCTAssertFalse(session.prefersEphemeralWebBrowserSession)
  }

  func testMakeSession_WhenHttpsRedirectHasNoHost_ThenThrowsAuthorizationFailed() {
    XCTAssertThrowsError(
      try WebAuthenticationFlowHandler.makeSession(
        authorizationURL: authURL,
        redirectURI: URL(string: "https:///authorization")!,
        completionHandler: { _, _ in }
      )
    ) { error in
      XCTAssertEqual((error as? WalletError)?.code, .authorizationFailed)
    }
  }

  func testResult_WhenCallbackHasCode_ThenReturnsURLUnchanged() throws {
    let url = URL(
      string: "https://dev.d-you.gov.de/authorization?code=abc&state=xyz&iss=https%3A%2F%2Feaa.example.com"
    )!

    XCTAssertEqual(try WebAuthenticationFlowHandler.result(callbackURL: url, error: nil).get(), url)
  }

  func testResult_WhenCallbackIsPresentationRequest_ThenReturnsItUnchanged() throws {
    let url = URL(
      string: "https://dev.d-you.gov.de/authorization?client_id=x509_san_dns%3Averifier.example.com&request_uri=https%3A%2F%2Fverifier.example.com%2Fr"
    )!

    XCTAssertEqual(try WebAuthenticationFlowHandler.result(callbackURL: url, error: nil).get(), url)
  }

  func testResult_WhenUserCancels_ThenFailsWithUserCancelledLogin() {
    let result = WebAuthenticationFlowHandler.result(
      callbackURL: nil,
      error: ASWebAuthenticationSessionError(.canceledLogin)
    )

    XCTAssertThrowsError(try result.get()) { error in
      XCTAssertEqual((error as? WalletError)?.code, .userCancelledLogin)
    }
  }

  func testResult_WhenNoURLAndNoError_ThenFailsWithAuthorizationFailed() {
    let result = WebAuthenticationFlowHandler.result(callbackURL: nil, error: nil)

    XCTAssertThrowsError(try result.get()) { error in
      XCTAssertEqual((error as? WalletError)?.code, .authorizationFailed)
    }
  }
}
