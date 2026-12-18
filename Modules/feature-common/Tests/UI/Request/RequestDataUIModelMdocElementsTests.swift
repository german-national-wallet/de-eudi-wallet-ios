//
//  RequestDataUIModelMdocElementsTests.swift
//  feature-common
//
//  Created by Pankaj Sachdeva on 08.12.26.
//

import XCTest
import Cuckoo
import EudiWalletKit
import logic_core
@testable import feature_common

final class RequestDataUIModelMdocElementsTests: XCTestCase {

  private let walletKitController = MockWalletKitController()
  private let namespace = "org.iso.18013.5.1"

  override func setUp() {
    super.setUp()
    stub(walletKitController) { mock in
      when(mock.parseDocClaim(docId: any(), groupId: any(), docClaim: any(), type: any(), parser: any()))
        .then { docId, _, docClaim, type, _ in
          [
            .primitive(
              id: UUID().uuidString,
              title: docClaim.name,
              documentId: docId,
              nameSpace: docClaim.namespace,
              path: docClaim.path,
              type: type,
              value: .string(docClaim.stringValue),
              status: .available(isRequired: false)
            )
          ]
        }
    }
  }

  func testToUiModels_WhenMdocElementsAreRequested_ThenKeepsTheirTopLevelClaims() throws {
    let familyName = claim("family_name", "Mustermann")
    let givenName = claim("given_name", "Erika")
    let element = DocElements.msoMdoc(MsoMdocElements(
      docId: "mdl",
      docType: "org.iso.18013.5.1.mDL",
      nameSpacedElements: [NameSpacedElements(nameSpace: namespace, elements: [
        requested(familyName),
        requested(givenName)
      ])]
    ))

    let model = try XCTUnwrap([element].toUiModels(with: walletKitController).first)

    XCTAssertEqual(model.mdocElements.map(\.path), [familyName.path, givenName.path])
  }

  func testToUiModels_WhenSdJwtClaimsAreRequested_ThenHasNoMdocElements() throws {
    let element = DocElements.sdJwt(SdJwtElements(
      docId: "sd-pid",
      vct: "urn:eudi:pid:1",
      sdJwtElements: [SdJwtElement(
        elementPath: ["family_name"],
        isOptional: false,
        stringValue: "Mustermann",
        docClaim: DocClaim(name: "family_name", path: ["family_name"], dataValue: .string("Mustermann"), stringValue: "Mustermann"),
        isValid: true
      )]
    ))

    let model = try XCTUnwrap([element].toUiModels(with: walletKitController).first)

    XCTAssertTrue(model.mdocElements.isEmpty)
  }

  private func claim(_ name: String, _ value: String) -> DocClaim {
    DocClaim(name: name, path: [namespace, name], dataValue: .string(value), stringValue: value, namespace: namespace)
  }

  private func requested(_ claim: DocClaim) -> MsoMdocElement {
    MsoMdocElement(elementIdentifier: claim.name, isOptional: false, stringValue: claim.stringValue, docClaim: claim, isValid: true)
  }
}
