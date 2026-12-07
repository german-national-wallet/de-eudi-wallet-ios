//
//  RelyingPartyNameTests.swift
//  logic-core
//
//  Created by Pankaj Sachdeva on 19.11.26.
//

import XCTest
import EudiWalletKit
import logic_resources
@testable import logic_core

final class RelyingPartyNameTests: XCTestCase {

  func testRelyingPartyName_WhenRegistrationCertificateHasName_ThenUsesIt() {
    let name = PresentationSession.relyingPartyName(
      registrationCertificateName: "Vineyard Select",
      legalName: "Vineyard Select GmbH",
      certificateIssuer: "Unverified - Playground"
    )

    XCTAssertEqual(name, "Vineyard Select")
  }

  func testRelyingPartyName_WhenNoRegistrationCertificateName_ThenUsesLegalName() {
    let name = PresentationSession.relyingPartyName(
      registrationCertificateName: "  ",
      legalName: "Vineyard Select GmbH",
      certificateIssuer: "Unverified - Playground"
    )

    XCTAssertEqual(name, "Vineyard Select GmbH")
  }

  func testRelyingPartyName_WhenOnlyCertificateIssuerKnown_ThenUsesIssuer() {
    let name = PresentationSession.relyingPartyName(
      registrationCertificateName: nil,
      legalName: nil,
      certificateIssuer: "Unverified - Playground"
    )

    XCTAssertEqual(name, "Unverified - Playground")
  }

  func testRelyingPartyName_WhenNothingKnown_ThenUsesUnknownVerifier() {
    let name = PresentationSession.relyingPartyName(
      registrationCertificateName: nil,
      legalName: nil,
      certificateIssuer: nil
    )

    XCTAssertEqual(name, LocalizableStringKey.unknownVerifier.toString)
  }
}
