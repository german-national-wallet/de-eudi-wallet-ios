//
//  ClaimDisplayNamesTests.swift
//  logic-core-tests
//

import XCTest
import EudiWalletKit
@testable import logic_core

final class ClaimDisplayNamesTests: XCTestCase {

  private let namespace = "org.iso.18013.5.1"

  func testName_WhenPathMatchesExactly_ThenReturnsLabel() {
    let names = makeNames([([namespace, "issue_date"], "Issue date")])

    XCTAssertEqual(names.name(for: [namespace, "issue_date"]), "Issue date")
  }

  func testName_WhenMetadataUsesStarWildcard_ThenMatchesMdocArrayElement() {
    let names = makeNames([([namespace, "driving_privileges", "*", "codes", "*", "code"], "Code")])

    XCTAssertEqual(names.name(for: [namespace, "driving_privileges", "", "codes", "", "code"]), "Code")
  }

  func testName_WhenMetadataUsesNullWildcard_ThenMatchesSdJwtArrayIndex() {
    let names = makeNames([(["nationalities", "null"], "Nationality")])

    XCTAssertEqual(names.name(for: ["nationalities", "1"]), "Nationality")
  }

  func testName_WhenNestedClaimSharesTopLevelName_ThenUsesNestedLabel() {
    let names = makeNames([
      ([namespace, "issue_date"], "Issue date"),
      ([namespace, "driving_privileges", "*", "issue_date"], "Category issue date")
    ])

    XCTAssertEqual(names.name(for: [namespace, "driving_privileges", "", "issue_date"]), "Category issue date")
  }

  func testName_WhenWildcardMeetsNamedKey_ThenDoesNotMatch() {
    let names = makeNames([(["address", "null"], "Element")])

    XCTAssertNil(names.name(for: ["address", "street_address"]))
  }

  func testName_WhenLocaleMatches_ThenPicksThatTranslation() {
    let metadata = makeMetadata([
      DocClaimMetadata(
        display: [
          DisplayMetadata(name: "Vehicle category", localeIdentifier: "en"),
          DisplayMetadata(name: "Fahrzeugklasse", localeIdentifier: "de")
        ],
        isMandatory: true,
        claimPath: [namespace, "driving_privileges", "*", "vehicle_category_code"],
        valueType: nil
      )
    ])

    let names = ClaimDisplayNames(metadata: metadata, uiCulture: "de")

    XCTAssertEqual(names.name(for: [namespace, "driving_privileges", "", "vehicle_category_code"]), "Fahrzeugklasse")
  }

  func testName_WhenMetadataIsMissing_ThenReturnsNil() {
    XCTAssertNil(ClaimDisplayNames(metadata: nil, uiCulture: "en").name(for: [namespace, "issue_date"]))
  }

  private func makeNames(_ labels: [([String], String)]) -> ClaimDisplayNames {
    let claims = labels.map { path, name in
      DocClaimMetadata(display: [DisplayMetadata(name: name, localeIdentifier: "en")], isMandatory: true, claimPath: path, valueType: nil)
    }
    return ClaimDisplayNames(metadata: makeMetadata(claims), uiCulture: "en")
  }

  private func makeMetadata(_ claims: [DocClaimMetadata]) -> DocMetadata {
    DocMetadata(
      credentialIssuerIdentifier: "https://issuer.example",
      configurationIdentifier: "mdl",
      docType: "org.iso.18013.5.1.mDL",
      display: nil,
      issuerDisplay: nil,
      claims: claims,
      authorizedRequestData: nil,
      keyOptions: nil,
      credentialOptions: nil
    )
  }
}
