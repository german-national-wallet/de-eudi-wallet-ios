//
//  TransactionEntryClaimlessQueriesTests.swift
//  logic-core-tests
//
//  Created by Pankaj Sachdeva on 01.12.26.
//

import XCTest
import EudiWalletKit
import MdocDataModel18013
@testable import logic_core

final class TransactionEntryClaimlessQueriesTests: XCTestCase {

  private let pidPath = ClaimPath([.claim(name: "eu.europa.ec.eudi.pid.1"), .claim(name: "family_name")])

  func testWithNoClaims_WhenCredentialIsClaimless_ThenEmptiesOnlyItsRequestedClaims() throws {
    let entry = try makePresentation(requested: [
      ClaimInfo(credentialIdentifier: "eu.europa.ec.eudi.pid.1", claims: [pidPath]),
      ClaimInfo(credentialIdentifier: "urn:eudi:pid:1", claims: [ClaimPath([.claim(name: "given_name")])])
    ])

    let corrected = try XCTUnwrap(entry.withNoClaims(for: ["urn:eudi:pid:1"]))

    guard case .presentation(let presentation) = corrected else { return XCTFail("expected a presentation") }
    XCTAssertEqual(presentation.listOfClaimsRequested, [
      ClaimInfo(credentialIdentifier: "eu.europa.ec.eudi.pid.1", claims: [pidPath]),
      ClaimInfo(credentialIdentifier: "urn:eudi:pid:1", claims: [])
    ])
  }

  func testWithNoClaims_WhenAClaimlessSdJwtWasSent_ThenDropsTheClaimsThatAreAlwaysSent() throws {
    let alwaysSent = ["iss", "exp", "vct"].map { ClaimPath([.claim(name: $0)]) }
    let entry = try makePresentation(
      requested: [],
      presented: [
        ClaimInfo(credentialIdentifier: "eu.europa.ec.eudi.pid.1", claims: [pidPath]),
        ClaimInfo(credentialIdentifier: "urn:eudi:pid:1", claims: alwaysSent)
      ]
    )

    let corrected = try XCTUnwrap(entry.withNoClaims(for: ["urn:eudi:pid:1"]))

    guard case .presentation(let presentation) = corrected else { return XCTFail("expected a presentation") }
    XCTAssertEqual(presentation.listOfClaimsPresented, [
      ClaimInfo(credentialIdentifier: "eu.europa.ec.eudi.pid.1", claims: [pidPath]),
      ClaimInfo(credentialIdentifier: "urn:eudi:pid:1", claims: [])
    ])
  }

  func testWithNoClaims_ThenKeepsEveryOtherField() throws {
    let entry = try makePresentation(
      requested: [ClaimInfo(credentialIdentifier: "urn:eudi:pid:1", claims: [pidPath])],
      presented: [ClaimInfo(credentialIdentifier: "urn:eudi:pid:1", claims: [ClaimPath([.claim(name: "iss")])])]
    )

    let corrected = try XCTUnwrap(entry.withNoClaims(for: ["urn:eudi:pid:1"]))

    var original = try jsonObject(entry)
    var rewritten = try jsonObject(corrected)
    for key in ["listOfClaimsRequested", "listOfClaimsPresented"] {
      original[key] = nil
      rewritten[key] = nil
    }
    XCTAssertEqual(original as NSDictionary, rewritten as NSDictionary)
  }

  // Fails when wallet-kit adds a field to the presentation entry: copy it in withNoClaims, then update the count.
  func testPresentationEntry_HasTheFieldsThatWithNoClaimsCopies() throws {
    guard case .presentation(let presentation) = try makePresentation(requested: []) else {
      return XCTFail("expected a presentation")
    }
    XCTAssertEqual(Mirror(reflecting: presentation).children.count, 21)
  }

  func testWithNoClaims_WhenNothingChanges_ThenReturnsNil() throws {
    let entry = try makePresentation(requested: [ClaimInfo(credentialIdentifier: "urn:eudi:pid:1", claims: [])])

    XCTAssertNil(entry.withNoClaims(for: ["urn:eudi:pid:1"]))
    XCTAssertNil(entry.withNoClaims(for: []))
    XCTAssertNil(try makePresentation(requested: [ClaimInfo(credentialIdentifier: "eu.europa.ec.eudi.pid.1", claims: [pidPath])])
      .withNoClaims(for: ["urn:eudi:pid:1"]))
  }

  func testClaimlessCredentialIdentifiers_ThenListsTypesQueriedOnlyWithoutClaims() {
    let claimlessMdoc = DocElements.msoMdoc(MsoMdocElements(docId: "mdoc", docType: "eu.europa.ec.eudi.pid.1", nameSpacedElements: []))
    let claimlessSdJwt = DocElements.sdJwt(SdJwtElements(docId: "sd", vct: "urn:eudi:pid:1", sdJwtElements: []))
    let mdlWithClaims = DocElements.msoMdoc(MsoMdocElements(
      docId: "mdl",
      docType: "org.iso.18013.5.1.mDL",
      nameSpacedElements: [NameSpacedElements(nameSpace: "org.iso.18013.5.1", elements: [requestedElement()])]
    ))

    XCTAssertEqual([[claimlessMdoc, claimlessSdJwt, mdlWithClaims]].claimlessCredentialIdentifiers, [
      "eu.europa.ec.eudi.pid.1",
      "urn:eudi:pid:1"
    ])
  }

  func testClaimlessCredentialIdentifiers_WhenATypeIsAlsoQueriedWithClaims_ThenLeavesItOut() {
    let claimless = DocElements.msoMdoc(MsoMdocElements(docId: "mdl-1", docType: "org.iso.18013.5.1.mDL", nameSpacedElements: []))
    let withClaims = DocElements.msoMdoc(MsoMdocElements(
      docId: "mdl-2",
      docType: "org.iso.18013.5.1.mDL",
      nameSpacedElements: [NameSpacedElements(nameSpace: "org.iso.18013.5.1", elements: [requestedElement()])]
    ))

    XCTAssertTrue([[claimless], [withClaims]].claimlessCredentialIdentifiers.isEmpty)
  }

  private func requestedElement() -> MsoMdocElement {
    MsoMdocElement(elementIdentifier: "family_name", isOptional: false, stringValue: nil, docClaim: nil, isValid: true)
  }

  private func makePresentation(
    requested: [ClaimInfo],
    presented: [ClaimInfo] = [ClaimInfo(credentialIdentifier: "urn:eudi:pid:1", claims: [])]
  ) throws -> TransactionEntry {
    .presentation(
      .init(
        transactionIdentifier: "presentation-1",
        time: Date(timeIntervalSince1970: 1_790_000_000),
        transactionResult: .completed,
        reasonOfNoncompletion: "reason",
        listOfClaimsRequested: requested,
        listOfClaimsPresented: presented,
        interactingPartyType: "ServiceProvider",
        interactingPartyName: MultiLangString(lang: "en", content: "Verifier"),
        interactingPartyIdentifier: QualifiedIdentifier(type: QualifiedIdentifier.lei, value: "123"),
        interactingPartyContact: ["https://verifier.example"],
        isIntermediary: true,
        intermediaryIdentifier: QualifiedIdentifier(type: QualifiedIdentifier.lei, value: "456"),
        intermediaryName: MultiLangString(lang: "en", content: "Intermediary"),
        intermediaryContact: ["https://intermediary.example"],
        registrarURL: "https://registrar.example",
        purpose: [MultiLangString(lang: "en", content: "Age check")],
        privacyPolicy: [Policy(type: Policy.privacyPolicy, policyURI: "https://verifier.example/privacy")],
        dpaName: MultiLangString(lang: "en", content: "DPA"),
        dpaCountry: MultiLangString(lang: "en", content: "DE"),
        dpaContact: ["https://dpa.example"],
        transactionalData: try JSONDecoder().decode(TransactionalData.self, from: Data(#"[{"type":"payment"}]"#.utf8))
      )
    )
  }

  private func jsonObject(_ entry: TransactionEntry) throws -> [String: Any] {
    try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(entry)) as? [String: Any])
  }
}
