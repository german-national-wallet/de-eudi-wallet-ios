//
//  AddDocumentInteractorPartialPidTests.swift
//  feature-issuance
//

import XCTest
import Cuckoo
import feature_common
@testable import logic_core
@testable import feature_issuance
@testable import feature_test
@testable import EudiWalletKit

final class AddDocumentInteractorPartialPidTests: XCTestCase {
  private var sut: AddDocumentInteractorImpl!
  private var walletController: MockWalletKitController!

  override func setUp() {
    super.setUp()
    walletController = MockWalletKitController()
    sut = AddDocumentInteractorImpl(
      walletController: walletController,
      secureEnclaveController: MockSecureEnclaveController()
    )
  }

  override func tearDown() {
    sut = nil
    walletController = nil
    super.tearDown()
  }

  func testGetCredentials_WhenOneFormatFailsAfterTheOtherIsStored_ThenDeletesTheStoredOneAndKeepsTheError() async {
    let rateLimited = TransportFailure(kind: .rateLimited, source: .walletBackend, statusCode: 429, retryAfter: 30)
    stubIssuance(before: [], after: [pid("new-sd-jwt")], throwing: rateLimited)

    do {
      _ = try await getCredentials()
      XCTFail("Expected the rate limit to be thrown")
    } catch {
      XCTAssertEqual(TransportFailure.find(in: error)?.retryAfter, 30)
    }

    verify(walletController).deleteDocument(with: equal(to: "new-sd-jwt"), status: equal(to: .issued))
  }

  func testGetCredentials_WhenAPidWasStoredBefore_ThenOnlyTheNewFormatIsDeleted() async {
    let rateLimited = TransportFailure(kind: .rateLimited, source: .walletBackend, statusCode: 429)
    stubIssuance(before: [pid("old-mdoc")], after: [pid("old-mdoc"), pid("new-sd-jwt")], throwing: rateLimited)

    _ = try? await getCredentials()

    verify(walletController).deleteDocument(with: equal(to: "new-sd-jwt"), status: equal(to: .issued))
    verify(walletController, never()).deleteDocument(with: equal(to: "old-mdoc"), status: any())
  }

  func testGetCredentials_WhenIssued_ThenDeletesNothing() async throws {
    stubIssuance(before: [], after: [pid("new-mdoc"), pid("new-sd-jwt")], throwing: nil)

    let issued = try await getCredentials()

    XCTAssertTrue(issued)
    verify(walletController, never()).deleteDocument(with: any(), status: any())
  }
}

private extension AddDocumentInteractorPartialPidTests {

  func getCredentials() async throws -> Bool {
    try await sut.getCredentials(
      docTypeIdentifier: [.mDocPid, .sdJwtPid],
      FinishAuthorizationResponse(nonce: "nonce", code: "code", state: nil, location: "https://issuer.example"),
      privateKey: SecKeyMock.generateFakePrivateKey()
    )
  }

  func stubIssuance(before: [DeferrredDocument], after: [DeferrredDocument], throwing error: Error?) {
    stub(walletController) { mock in
      when(mock.fetchIssuedDocuments(with: any())).thenReturn(before, after)
      when(mock.deleteDocument(with: any(), status: any())).thenDoNothing()
      let issue = when(
        mock.issuePendingDocument(documentTypeIdentifiers: any(), authorizationCode: any(), iss: any(), nonce: any())
      )
      if let error {
        issue.thenThrow(error)
      } else {
        issue.thenReturn(walletDocument(id: "new-mdoc"))
      }
    }
  }

  func pid(_ id: String) -> DeferrredDocument {
    DeferrredDocument(
      id: id, statusList: nil, createdAt: Date(), modifiedAt: nil, displayName: id,
      docType: DocumentTypeIdentifier.mDocPid.rawValue, docClaims: [], docDataFormat: .cbor, ageOverXX: [:],
      display: nil, issuerDisplay: nil, credentialIssuerIdentifier: nil, configurationIdentifier: nil,
      validFrom: nil, validUntil: nil, secureAreaName: nil, credentialsUsageCounts: nil, credentialPolicy: .oneTimeUse
    )
  }

  func walletDocument(id: String) -> WalletStorage.Document {
    WalletStorage.Document(
      id: id, docType: DocumentTypeIdentifier.mDocPid.rawValue, docDataFormat: .cbor, data: Data(),
      docKeyInfo: nil, createdAt: nil, metadata: nil, displayName: id, status: .issued
    )
  }
}
