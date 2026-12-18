//
//  SelectiveDisclosureCounterTests.swift
//  logic-core-tests
//

import XCTest
import MdocDataModel18013
@testable import logic_core

final class SelectiveDisclosureCounterTests: XCTestCase {

  private let issuerJwt = "eyJhbGciOiJFUzI1NiJ9.eyJpYXQiOjEsImV4cCI6Mn0.c2ln"

  func testCount_WhenDocumentIsMdocWithNestedElements_ThenCountsTopLevelElementsWithoutLoadingSdJwt() async {
    let document = makeDocument(format: .cbor, claims: [
      makeClaim("family_name"),
      makeClaim("driving_privileges", children: [makeClaim("A"), makeClaim("B"), makeClaim("C")])
    ])
    var loaderCalled = false

    let count = await SelectiveDisclosureCounter.count(for: document) {
      loaderCalled = true
      return nil
    }

    XCTAssertEqual(count, 2)
    XCTAssertFalse(loaderCalled)
  }

  func testCount_WhenDocumentIsSdJwt_ThenCountsTheStoredDisclosures() async throws {
    let document = makeDocument(format: .sdjwt, claims: [makeClaim("family_name"), makeClaim("exp"), makeClaim("nbf")])
    let serialized = try makeSdJwt([["salt1", "family_name", "MUSTERMANN"]])

    let count = await SelectiveDisclosureCounter.count(for: document) { serialized }

    XCTAssertEqual(count, 1)
  }

  func testCount_WhenSdJwtCannotBeLoaded_ThenReturnsNil() async {
    let document = makeDocument(format: .sdjwt, claims: [makeClaim("family_name")])

    let count = await SelectiveDisclosureCounter.count(for: document) { nil }

    XCTAssertNil(count)
  }

  func testSdJwtCount_WhenDisclosuresAreFlat_ThenCountsEachDisclosure() throws {
    let serialized = try makeSdJwt([
      ["salt1", "family_name", "MUSTERMANN"],
      ["salt2", "given_name", "ERIKA"],
      ["salt3", "birthdate", "1964-08-12"]
    ])

    XCTAssertEqual(SelectiveDisclosureCounter.sdJwtCount(serialized: serialized), 3)
  }

  func testSdJwtCount_WhenObjectHasNestedDisclosures_ThenCountsOnlyTheNestedLeaves() throws {
    let serialized = try makeSdJwt([
      ["salt1", "address", ["_sd": ["d1", "d2"]]],
      ["salt2", "locality", "KÖLN"],
      ["salt3", "postal_code", "51147"]
    ])

    XCTAssertEqual(SelectiveDisclosureCounter.sdJwtCount(serialized: serialized), 2)
  }

  func testSdJwtCount_WhenNestedDisclosuresAreTwoLevelsDeep_ThenCountsOnlyTheNestedLeaves() throws {
    let serialized = try makeSdJwt([
      ["salt1", "person", ["address": ["_sd": ["d1", "d2"]]]],
      ["salt2", "locality", "KÖLN"],
      ["salt3", "postal_code", "51147"]
    ])

    XCTAssertEqual(SelectiveDisclosureCounter.sdJwtCount(serialized: serialized), 2)
  }

  func testSdJwtCount_WhenArrayHasDisclosedElements_ThenCountsEachElement() throws {
    let serialized = try makeSdJwt([
      ["salt1", "nationalities", [["...": "d1"], ["...": "d2"]]],
      ["salt2", "DE"],
      ["salt3", "FR"]
    ])

    XCTAssertEqual(SelectiveDisclosureCounter.sdJwtCount(serialized: serialized), 2)
  }

  func testSdJwtCount_WhenObjectIsDisclosedAsAWhole_ThenCountsItOnce() throws {
    let serialized = try makeSdJwt([
      ["salt1", "place_of_birth", ["locality": "BERLIN"]],
      ["salt2", "nationalities", ["DE"]]
    ])

    XCTAssertEqual(SelectiveDisclosureCounter.sdJwtCount(serialized: serialized), 2)
  }

  func testSdJwtCount_WhenKeyBindingJwtIsAppended_ThenIgnoresIt() throws {
    let serialized = try makeSdJwt([["salt1", "family_name", "MUSTERMANN"]]) + "eyJhbGciOiJFUzI1NiJ9.e30.c2ln"

    XCTAssertEqual(SelectiveDisclosureCounter.sdJwtCount(serialized: serialized), 1)
  }

  func testSdJwtCount_WhenThereAreNoDisclosures_ThenReturnsZero() {
    XCTAssertEqual(SelectiveDisclosureCounter.sdJwtCount(serialized: issuerJwt + "~"), 0)
  }

  func testSdJwtCount_WhenNotAnSdJwt_ThenReturnsNil() {
    XCTAssertNil(SelectiveDisclosureCounter.sdJwtCount(serialized: issuerJwt))
  }

  func testSdJwtCount_WhenADisclosureIsMalformed_ThenReturnsNil() {
    XCTAssertNil(SelectiveDisclosureCounter.sdJwtCount(serialized: issuerJwt + "~not-json~"))
  }

  private func makeSdJwt(_ disclosures: [[Any]]) throws -> String {
    let encoded = try disclosures.map { disclosure -> String in
      let data = try JSONSerialization.data(withJSONObject: disclosure)
      return data.base64EncodedString()
        .replacingOccurrences(of: "+", with: "-")
        .replacingOccurrences(of: "/", with: "_")
        .replacingOccurrences(of: "=", with: "")
    }
    return ([issuerJwt] + encoded).joined(separator: "~") + "~"
  }

  private func makeDocument(format: DocDataFormat, claims: [DocClaim]) -> DeferrredDocument {
    DeferrredDocument(
      id: "doc-1",
      statusList: nil,
      createdAt: Date(),
      modifiedAt: nil,
      displayName: nil,
      docType: "urn:eudi:test:1",
      docClaims: claims,
      docDataFormat: format,
      ageOverXX: [:],
      display: nil,
      issuerDisplay: nil,
      credentialIssuerIdentifier: nil,
      configurationIdentifier: nil,
      validFrom: nil,
      validUntil: nil,
      secureAreaName: nil,
      credentialsUsageCounts: nil,
      credentialPolicy: .oneTimeUse
    )
  }

  private func makeClaim(_ name: String, children: [DocClaim]? = nil) -> DocClaim {
    DocClaim(
      name: name,
      displayName: name,
      dataValue: .string(name),
      stringValue: name,
      isOptional: false,
      order: 0,
      namespace: nil,
      children: children
    )
  }
}
