//
//  IssuedCredentialTrustFailureTests.swift
//  logic-core-tests
//
//  Created by Pankaj Sachdeva on 01.12.26.
//

import XCTest
import EudiWalletKit
import MdocSecurity18013
import OpenID4VCI
@testable import logic_core

final class IssuedCredentialTrustFailureTests: XCTestCase {

  func testIsIssuedCredentialTrustFailure_WhenSdJwtChainIsNotTrusted_ThenIsTrue() {
    let error = WalletError(description: "Issued SD-JWT issuer certificate chain is not trusted: no anchor", code: .trustError)

    XCTAssertTrue(error.isIssuedCredentialTrustFailure)
  }

  func testIsIssuedCredentialTrustFailure_WhenMdocIssuerTrustFails_ThenIsTrue() {
    XCTAssertTrue(MsoValidationError.issuerTrustFailed("no anchor").isIssuedCredentialTrustFailure)
  }

  func testIsIssuedCredentialTrustFailure_WhenMdocTrustFailureIsOneOfSeveral_ThenIsTrue() {
    let error = MsoValidationError.multipleErrors([.validityInfo("expired"), .issuerTrustFailed("no anchor")])

    XCTAssertTrue(error.isIssuedCredentialTrustFailure)
  }

  func testIsIssuedCredentialTrustFailure_WhenWrappedInAWalletError_ThenIsTrue() {
    let error = WalletError(description: "Issuance failed", code: .issuanceRequestFailed, innerError: MsoValidationError.issuerTrustFailed("no anchor"))

    XCTAssertTrue(error.isIssuedCredentialTrustFailure)
  }

  func testIsIssuedCredentialTrustFailure_WhenRegistrationCertificateIsRejected_ThenIsFalse() {
    XCTAssertFalse(WRPRCError.policyNotMet(PolicyViolation("untrusted registration certificate")).isIssuedCredentialTrustFailure)
  }

  func testIsIssuedCredentialTrustFailure_WhenNotATrustFailure_ThenIsFalse() {
    XCTAssertFalse(MsoValidationError.validityInfo("expired").isIssuedCredentialTrustFailure)
    XCTAssertFalse(WalletError(description: "Issuance failed", code: .issuanceRequestFailed).isIssuedCredentialTrustFailure)
    XCTAssertFalse(WalletCoreError.unableToIssueAndStore.isIssuedCredentialTrustFailure)
  }
}
