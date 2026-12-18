//
//  RequestDataUIModelClaimlessTests.swift
//  feature-common
//
//  Created by Pankaj Sachdeva on 30.11.26.
//

import XCTest
import Cuckoo
import EudiWalletKit
import logic_core
import logic_ui
@testable import feature_common

final class RequestDataUIModelClaimlessTests: XCTestCase {

  private let walletKitController = MockWalletKitController()

  // MARK: - toUiModels

  func testToUiModels_WhenSdJwtQueryHasNoClaims_ThenKeepsTheDocumentWithoutRows() throws {
    let element = DocElements.sdJwt(SdJwtElements(docId: "sd-pid", vct: "urn:eudi:pid:1", displayName: "PID", sdJwtElements: []))

    let models = [element].toUiModels(with: walletKitController, allowsClaimlessQueries: true)

    let model = try XCTUnwrap(models.first)
    XCTAssertEqual(models.count, 1)
    XCTAssertEqual(model.section.id, "sd-pid")
    XCTAssertEqual(model.section.title, "PID")
    XCTAssertTrue(model.section.listItems.isEmpty)
    XCTAssertEqual(model.claimlessFormat, .sdjwt)
  }

  func testToUiModels_WhenMdocQueryHasNoElements_ThenKeepsTheDocumentWithoutRows() throws {
    let element = DocElements.msoMdoc(MsoMdocElements(docId: "mdoc-pid", docType: "eu.europa.ec.eudi.pid.1", displayName: "PID", nameSpacedElements: []))

    let models = [element].toUiModels(with: walletKitController, allowsClaimlessQueries: true)

    let model = try XCTUnwrap(models.first)
    XCTAssertTrue(model.section.listItems.isEmpty)
    XCTAssertEqual(model.claimlessFormat, .mdoc)
  }

  func testToUiModels_WhenRequestedClaimsAreMissingFromTheCredential_ThenDropsTheDocument() {
    let missing = MsoMdocElement(elementIdentifier: "family_name", isOptional: false, stringValue: nil, docClaim: nil, isValid: false)
    let element = DocElements.msoMdoc(MsoMdocElements(
      docId: "mdl",
      docType: "org.iso.18013.5.1.mDL",
      nameSpacedElements: [NameSpacedElements(nameSpace: "org.iso.18013.5.1", elements: [missing])]
    ))

    XCTAssertTrue([element].toUiModels(with: walletKitController, allowsClaimlessQueries: true).isEmpty)
  }

  func testToUiModels_WhenClaimlessQueriesAreNotAllowed_ThenDropsADocumentWithNoElements() {
    let sdJwt = DocElements.sdJwt(SdJwtElements(docId: "sd-pid", vct: "urn:eudi:pid:1", sdJwtElements: []))
    let mdoc = DocElements.msoMdoc(MsoMdocElements(docId: "mdl", docType: "org.iso.18013.5.1.mDL", nameSpacedElements: []))

    XCTAssertTrue([sdJwt, mdoc].toUiModels(with: walletKitController).isEmpty)
  }

  // MARK: - prepareRequest

  func testPrepareRequest_WhenSdJwtDocumentIsClaimless_ThenSendsItWithAnEmptyItemList() {
    let request = [claimless("sd-pid", .sdjwt)].prepareRequest().asRequestItems()

    XCTAssertEqual(Array(request.keys), ["sd-pid"])
    XCTAssertEqual(request["sd-pid"]?.keys.sorted(), [""])
    XCTAssertEqual(request["sd-pid"]?[""]?.isEmpty, true)
  }

  func testPrepareRequest_WhenMdocDocumentIsClaimless_ThenSendsItWithNoNamespaces() {
    let request = [claimless("mdoc-pid", .mdoc)].prepareRequest().asRequestItems()

    XCTAssertEqual(Array(request.keys), ["mdoc-pid"])
    XCTAssertEqual(request["mdoc-pid"]?.isEmpty, true)
  }

  func testPrepareRequest_WhenRequestIsMixed_ThenSendsBothDocuments() {
    let request = [withRow("mdl", isSelected: true), claimless("sd-pid", .sdjwt)].prepareRequest().asRequestItems()

    XCTAssertEqual(Set(request.keys), ["mdl", "sd-pid"])
    XCTAssertEqual(request["mdl"]?["org.iso.18013.5.1"]?.map(\.elementIdentifier), ["family_name"])
    XCTAssertEqual(request["sd-pid"]?[""]?.isEmpty, true)
  }

  func testPrepareRequest_WhenOfferedRowsAreAllUnticked_ThenDropsOnlyThatDocument() {
    let request = [withRow("mdl", isSelected: false), claimless("sd-pid", .sdjwt)].prepareRequest().asRequestItems()

    XCTAssertEqual(Array(request.keys), ["sd-pid"])
  }

  // MARK: - canShare

  func testCanShare_WhenOnlyClaimlessDocuments_ThenIsEnabled() {
    XCTAssertTrue([claimless("sd-pid", .sdjwt), claimless("mdoc-pid", .mdoc)].canShare())
  }

  func testCanShare_WhenAllOfferedRowsAreUnticked_ThenIsDisabled() {
    XCTAssertFalse([withRow("mdl", isSelected: false)].canShare())
  }

  func testCanShare_WhenRowsAreUntickedButAClaimlessDocumentRemains_ThenIsEnabled() {
    XCTAssertTrue([withRow("mdl", isSelected: false), claimless("sd-pid", .sdjwt)].canShare())
  }

  func testCanShare_WhenARowIsTicked_ThenIsEnabled() {
    XCTAssertTrue([withRow("mdl", isSelected: true)].canShare())
  }

  // MARK: - filterSelectedRows

  func testFilterSelectedRows_WhenDocumentIsClaimless_ThenKeepsItsSectionForTheSharedSummary() {
    let sections = [withRow("mdl", isSelected: false), claimless("sd-pid", .sdjwt)].filterSelectedRows()

    XCTAssertEqual(sections.map(\.id), ["sd-pid"])
    XCTAssertTrue(sections.first?.listItems.isEmpty == true)
  }

  // MARK: - Helpers

  private func claimless(_ documentId: String, _ format: DocumentElementType) -> RequestDataUiModel {
    RequestDataUiModel(section: .init(id: documentId, title: documentId, listItems: []), claimlessFormat: format)
  }

  private func withRow(_ documentId: String, isSelected: Bool) -> RequestDataUiModel {
    let namespace = "org.iso.18013.5.1"
    let claim = DocumentElementClaim.primitive(
      id: "\(documentId)-family-name",
      title: "Family Name",
      documentId: documentId,
      nameSpace: namespace,
      path: [namespace, "family_name"],
      type: .mdoc,
      value: .string("Doe"),
      status: .available(isRequired: false)
    )
    let row: ExpandableListItem<DocumentElementClaim> = .single(
      .init(
        collapsed: ListItemData(
          mainText: .custom("Doe"),
          overlineText: .custom("Family Name"),
          trailingContent: .checkbox(true, isSelected, { _ in })
        ),
        domainModel: claim
      )
    )
    return RequestDataUiModel(section: .init(id: documentId, title: documentId, listItems: [row]))
  }
}
