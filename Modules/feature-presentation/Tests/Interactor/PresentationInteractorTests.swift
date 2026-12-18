//
//  PresentationInteractorTests.swift
//  PresentationInteractorTests
//
//  Created by Tamas Dancsi  on 05.05.26.
//

import XCTest
import Cuckoo
import feature_common
import feature_issuance
@testable import logic_core
import logic_ui
import JOSESwift
import Security
import MdocDataModel18013
import EudiWalletKit
@testable import feature_presentation
@testable import feature_test

final class PresentationInteractorTests: XCTestCase {

  private var walletKitController: MockWalletKitController!
  private var walletPoPController: MockWalletPoPController!
  private var secureEnclaveController: MockSecureEnclaveController!
  private var sessionCoordinatorHolder: MockSessionCoordinatorHolder!
  private var coordinator: MockRemoteSessionCoordinator!
  private var presentationOriginStore: MockPresentationOriginStore!
  private var sut: PresentationInteractorImpl!

  override func setUp() {
    super.setUp()

    walletKitController = MockWalletKitController()
    walletPoPController = MockWalletPoPController()
    secureEnclaveController = MockSecureEnclaveController()
    sessionCoordinatorHolder = MockSessionCoordinatorHolder()
    coordinator = MockRemoteSessionCoordinator(session: Constants.mockPresentationSession)
    presentationOriginStore = MockPresentationOriginStore()
    stub(presentationOriginStore) { mock in
      when(mock.setServiceProviderURL(any())).thenDoNothing()
      when(mock.getServiceProviderURL()).thenReturn(nil)
    }

    stub(sessionCoordinatorHolder) { mock in
      when(mock.setActiveRemoteCoordinator(any())).thenDoNothing()
      when(mock.getActiveRemoteCoordinator()).thenReturn(coordinator)
    }

    sut = PresentationInteractorImpl(
      with: coordinator,
      and: walletKitController,
      and: walletPoPController,
      and: secureEnclaveController,
      and: CredentialsInteractorImpl(
        walletKitController: walletKitController,
        walletPoPController: walletPoPController,
        secureEnclaveController: secureEnclaveController
      ),
      also: sessionCoordinatorHolder,
      presentationOriginStore: presentationOriginStore
    )
  }

  override func tearDown() {
    sut = nil
    presentationOriginStore = nil
    coordinator = nil
    sessionCoordinatorHolder = nil
    secureEnclaveController = nil
    walletPoPController = nil
    walletKitController = nil

    super.tearDown()
  }

  func testOnRequestReceived_WhenRequestCarriesServiceProviderURL_ThenStoresIt() async {
    let serviceProvider = URL(string: "https://verifier.example/info")!
    let request = PresentationRequest(
      itemSets: [],
      relyingParty: "Relying Party",
      dataRequestInfo: "",
      isTrusted: true,
      policyViolations: [],
      supervisoryAuthorityURI: nil,
      hasRegistrationPolicy: true,
      serviceProviderURL: serviceProvider
    )
    stub(coordinator) { mock in
      when(mock.requestReceived()).thenReturn(request)
    }

    let result = await sut.onRequestReceived()

    guard case .success = result else {
      return XCTFail("expected success, got \(result)")
    }
    verify(presentationOriginStore).setServiceProviderURL(equal(to: serviceProvider))
  }

  func testOnRequestReceived_WhenRequestHasNoServiceProviderURL_ThenStoreIsCleared() async {
    let request = PresentationRequest(
      itemSets: [],
      relyingParty: "Relying Party",
      dataRequestInfo: "",
      isTrusted: true,
      policyViolations: [],
      supervisoryAuthorityURI: nil,
      hasRegistrationPolicy: false
    )
    stub(coordinator) { mock in
      when(mock.requestReceived()).thenReturn(request)
    }

    _ = await sut.onRequestReceived()

    verify(presentationOriginStore).setServiceProviderURL(isNil())
  }

  func testOnResponsePrepare_WhenRequestItemsAreEmpty_ThenReturnsConversionFailure() async {
    let result = await sut.onResponsePrepare(requestItems: [])

    guard case .failure(let error as PresentationSessionError) = result else {
      XCTFail("Expected PresentationSessionError.conversionToRequestItemModel")
      return
    }
    guard case .conversionToRequestItemModel = error else {
      XCTFail("Expected PresentationSessionError.conversionToRequestItemModel")
      return
    }
  }

  func testOnResponsePrepare_WhenRequestItemsAreValid_ThenSetsResponseToSendState() async {
    let requestItem = makeSelectedRequestDataUIModel()
    stub(coordinator) { mock in
      when(mock.setState(presentationState: any())).thenDoNothing()
    }

    let result = await sut.onResponsePrepare(requestItems: [requestItem])

    guard case .success(let response) = result else {
      XCTFail("Expected response prepare success")
      return
    }
    XCTAssertFalse(response.asRequestItems().isEmpty)
    verify(coordinator).setState(presentationState: any())
  }

  // MARK: - Credential queries without claims (OpenID4VP 1.0 section 6.4.1)

  func testOnRequestReceived_WhenQueryHasNoClaims_ThenConsentIsShownRatherThanNoDocuments() async {
    let claimless = DocElements.sdJwt(SdJwtElements(docId: "sd-pid", vct: "urn:eudi:pid:1", displayName: "PID", sdJwtElements: []))
    let request = PresentationRequest(
      itemSets: [[claimless]],
      relyingParty: "Relying Party",
      dataRequestInfo: "",
      isTrusted: true,
      policyViolations: [],
      supervisoryAuthorityURI: nil,
      hasRegistrationPolicy: true
    )
    stub(coordinator) { mock in
      when(mock.requestReceived()).thenReturn(request)
    }

    let result = await sut.onRequestReceived()

    guard case .success(let model) = result else {
      return XCTFail("expected success, got \(result)")
    }
    XCTAssertEqual(model.requestDataCells.map(\.section.id), ["sd-pid"])
    XCTAssertEqual(model.requestDataCells.first?.isClaimless, true)
  }

  func testOnResponsePrepare_WhenDocumentIsClaimless_ThenKeepsItInTheRequestToSend() async {
    stub(coordinator) { mock in
      when(mock.setState(presentationState: any())).thenDoNothing()
    }
    let claimless = RequestDataUiModel(section: .init(id: "sd-pid", title: "PID", listItems: []), claimlessFormat: .sdjwt)

    let result = await sut.onResponsePrepare(requestItems: [claimless])

    guard case .success(let response) = result else {
      return XCTFail("expected success, got \(result)")
    }
    XCTAssertEqual(Array(response.asRequestItems().keys), ["sd-pid"])
    verify(coordinator).setState(presentationState: any())
  }

  func testOnResponsePrepare_WhenRequestIsMixed_ThenKeepsBothDocuments() async {
    stub(coordinator) { mock in
      when(mock.setState(presentationState: any())).thenDoNothing()
    }
    let claimless = RequestDataUiModel(section: .init(id: "mdoc-pid", title: "PID", listItems: []), claimlessFormat: .mdoc)

    let result = await sut.onResponsePrepare(requestItems: [makeSelectedRequestDataUIModel(), claimless])

    guard case .success(let response) = result else {
      return XCTFail("expected success, got \(result)")
    }
    XCTAssertEqual(Set(response.asRequestItems().keys), ["document-id", "mdoc-pid"])
  }

  func testOnSendResponse_WhenStateIsNotResponseToSend_ThenReturnsInvalidStateFailure() async {
    stub(coordinator) { mock in
      when(mock.getState()).thenReturn(.loading)
    }

    let result = await sut.onSendResponse()

    guard case .failure(let error as PresentationSessionError) = result else {
      XCTFail("Expected PresentationSessionError.invalidState")
      return
    }
    guard case .invalidState = error else {
      XCTFail("Expected PresentationSessionError.invalidState")
      return
    }
  }

  func testOnSendResponse_WhenCoordinatorSucceeds_ThenReturnsSent() async {
    let response = RequestItemsWrapper()
    stub(coordinator) { mock in
      when(mock.getState()).thenReturn(.responseToSend(response))
      when(mock.sendResponse(response: any())).thenDoNothing()
    }
    stub(walletKitController) { mock in
      when(mock.fetchIssuedDocuments()).thenReturn([])
      when(mock.batchRefreshThreshold.get).thenReturn(2)
    }

    let result = await sut.onSendResponse()

    guard case .sent = result else {
      XCTFail("Expected RemoteSentResponsePartialState.sent")
      return
    }
    verify(coordinator).sendResponse(response: any())
    verify(walletKitController).fetchIssuedDocuments()
  }

  func testOnSendResponse_WhenRemainingAtOrBelowThreshold_ThenTriggersRefresh() async throws {
    let response = RequestItemsWrapper()
    let privateKey = Self.makePrivateKey()
    let jwk = try Self.makeJWK(from: privateKey)
    stub(coordinator) { mock in
      when(mock.getState()).thenReturn(.responseToSend(response))
      when(mock.sendResponse(response: any())).thenDoNothing()
    }
    stub(walletKitController) { mock in
      when(mock.fetchIssuedDocuments()).thenReturn([makeLowCredentialDocument(remaining: 2)])
      when(mock.batchRefreshThreshold.get).thenReturn(2)
      when(mock.getCredentialsWithRefreshToken(credentialTypes: any(), issuerDPopConstructorParam: any())).thenReturn([])
    }
    stub(secureEnclaveController) { mock in
      when(mock.retrievePrivateKey(with: any())).thenReturn(privateKey)
    }
    stub(walletPoPController) { mock in
      when(mock.getPublicKeyJWK(algo: any(), privateKey: any(), kid: any())).thenReturn(jwk)
    }

    let result = await sut.onSendResponse()

    guard case .sent = result else {
      XCTFail("Expected RemoteSentResponsePartialState.sent")
      return
    }
    verify(walletKitController).getCredentialsWithRefreshToken(credentialTypes: any(), issuerDPopConstructorParam: any())
  }

  func testOnSendResponse_WhenRemainingAboveThreshold_ThenDoesNotRefresh() async {
    let response = RequestItemsWrapper()
    stub(coordinator) { mock in
      when(mock.getState()).thenReturn(.responseToSend(response))
      when(mock.sendResponse(response: any())).thenDoNothing()
    }
    stub(walletKitController) { mock in
      when(mock.fetchIssuedDocuments()).thenReturn([makeLowCredentialDocument(remaining: 9)])
      when(mock.batchRefreshThreshold.get).thenReturn(2)
    }

    let result = await sut.onSendResponse()

    guard case .sent = result else {
      XCTFail("Expected RemoteSentResponsePartialState.sent")
      return
    }
    verify(walletKitController, never()).getCredentialsWithRefreshToken(credentialTypes: any(), issuerDPopConstructorParam: any())
  }

  func testOnSendResponse_WhenMultipleCredentialsBelowThreshold_ThenRefreshesAllInOneCall() async throws {
    let response = RequestItemsWrapper()
    let privateKey = Self.makePrivateKey()
    let jwk = try Self.makeJWK(from: privateKey)
    stub(coordinator) { mock in
      when(mock.getState()).thenReturn(.responseToSend(response))
      when(mock.sendResponse(response: any())).thenDoNothing()
    }
    stub(walletKitController) { mock in
      when(mock.fetchIssuedDocuments()).thenReturn([
        makeLowCredentialDocument(remaining: 1, identifier: "pid-mso-mdoc"),
        makeLowCredentialDocument(remaining: 2, identifier: "mdl-mso-mdoc"),
        // Above threshold — must be excluded from the refresh batch.
        makeLowCredentialDocument(remaining: 9, identifier: "ehic-sd-jwt")
      ])
      when(mock.batchRefreshThreshold.get).thenReturn(2)
      when(mock.getCredentialsWithRefreshToken(credentialTypes: any(), issuerDPopConstructorParam: any())).thenReturn([])
    }
    stub(secureEnclaveController) { mock in
      when(mock.retrievePrivateKey(with: any())).thenReturn(privateKey)
    }
    stub(walletPoPController) { mock in
      when(mock.getPublicKeyJWK(algo: any(), privateKey: any(), kid: any())).thenReturn(jwk)
    }

    let result = await sut.onSendResponse()

    guard case .sent = result else {
      XCTFail("Expected RemoteSentResponsePartialState.sent")
      return
    }
    // Both low credentials must be refreshed together in a SINGLE batched call (no early break),
    // and the above-threshold credential must be excluded.
    let captor = ArgumentCaptor<[CredentialType]>()
    verify(walletKitController).getCredentialsWithRefreshToken(credentialTypes: captor.capture(), issuerDPopConstructorParam: any())
    XCTAssertEqual(captor.value?.count, 2)
  }

  func testStoreDynamicIssuancePendingURL_WhenCalled_ThenDelegatesToWalletKitController() throws {
    let url = try XCTUnwrap(URL(string: "https://issuer.example/pending"))
    stub(walletKitController) { mock in
      when(mock.storeDynamicIssuancePendingUrl(with: any())).thenDoNothing()
    }

    sut.storeDynamicIssuancePendingUrl(with: url)

    verify(walletKitController).storeDynamicIssuancePendingUrl(with: any())
  }

  func testIsPIDPresentation_WhenFetchedDocumentsContainPID_ThenReturnsTrue() {
    stub(walletKitController) { mock in
      when(mock.fetchDocuments(with: any())).thenReturn([Constants.euPidModel])
    }

    XCTAssertTrue(sut.isPIDPresentation(documentIDs: [Constants.euPidModelId]))
    verify(walletKitController).fetchDocuments(with: equal(to: [Constants.euPidModelId]))
  }

  func testGetCredentialSummary_WhenPIDDocumentExists_ThenReturnsIssuerAndSelectivelyDisclosableClaimCount() async {
    var document = Constants.euPidModel
    document.display = [DisplayMetadata(name: "PID", logo: LogoMetadata(urlString: "https://issuer.example/logo.png"))]
    stub(walletKitController) { mock in
      when(mock.fetchDocument(with: equal(to: Constants.euPidModelId))).thenReturn(document)
      when(mock.selectivelyDisclosableClaimCount(for: any())).thenReturn(20)
      when(mock.claimDisplayNames(documentId: any())).thenReturn(.empty)
    }

    let summary = await sut.getCredentialSummary(documentID: Constants.euPidModelId)

    XCTAssertEqual(summary?.claimCount, 20)
    XCTAssertEqual(summary?.issuerName, Constants.euPidModel.issuerName)
    XCTAssertEqual(summary?.isPID, true)
    XCTAssertEqual(summary?.display?.first?.logo?.urlString, "https://issuer.example/logo.png")
    verify(walletKitController).fetchDocument(with: equal(to: Constants.euPidModelId))
  }

  func testGetCredentialSummary_WhenDocumentMissing_ThenReturnsNil() async {
    stub(walletKitController) { mock in
      when(mock.fetchDocument(with: any())).thenReturn(nil)
    }

    let summary = await sut.getCredentialSummary(documentID: "missing")

    XCTAssertNil(summary)
  }

  func testOnRejectRequest_ThenSendsRejectionThroughCoordinator() async {
    stub(coordinator) { mock in
      when(mock.declineResponse()).thenReturn(nil)
    }

    _ = await sut.onRejectRequest()

    verify(coordinator).declineResponse()
  }

  func testOnRejectRequest_WhenVerifierReturnsRedirectURI_ThenReturnsIt() async throws {
    let redirectURL = try XCTUnwrap(URL(string: "https://verifier.example/cancelled"))
    stub(coordinator) { mock in
      when(mock.declineResponse()).thenReturn(redirectURL)
    }

    let result = await sut.onRejectRequest()

    XCTAssertEqual(result, redirectURL)
  }

  func testOnRejectRequest_WhenVerifierReturnsNoRedirectURI_ThenReturnsNil() async {
    stub(coordinator) { mock in
      when(mock.declineResponse()).thenReturn(nil)
    }

    let result = await sut.onRejectRequest()

    XCTAssertNil(result)
  }

  func testOnRejectRequest_WhenCoordinatorThrows_ThenDoesNotPropagateAndReturnsNil() async {
    stub(coordinator) { mock in
      when(mock.declineResponse()).thenThrow(TestNSError.generic)
    }

    let result = await sut.onRejectRequest()

    XCTAssertNil(result)
    verify(coordinator).declineResponse()
  }

  func testDeclinePresentation_WhenVerifierReturnsRedirectURI_ThenStillDeclinesThroughCoordinator() async throws {
    let redirectURL = try XCTUnwrap(URL(string: "https://verifier.example/cancelled"))
    stub(coordinator) { mock in
      when(mock.declineResponse()).thenReturn(redirectURL)
    }

    await sut.declinePresentation()

    verify(coordinator).declineResponse()
  }

  private func makeSelectedRequestDataUIModel() -> RequestDataUiModel {
    let documentID = "document-id"
    let namespace = "namespace"
    let claim = DocumentElementClaim.primitive(
      id: "claim-given-name",
      title: "Given Name",
      documentId: documentID,
      nameSpace: namespace,
      path: [namespace, "given_name"],
      type: .mdoc,
      value: .string("Jane"),
      status: .available(isRequired: false)
    )
    let listItem: ExpandableListItem<DocumentElementClaim> = .single(
      .init(
        collapsed: ListItemData(
          mainText: .custom("Jane"),
          overlineText: .custom("Given Name"),
          trailingContent: .checkbox(true, true, { _ in })
        ),
        domainModel: claim
      )
    )

    return RequestDataUiModel(
      section: .init(
        id: documentID,
        title: "PID",
        listItems: [listItem]
      )
    )
  }

  private func makeLowCredentialDocument(remaining: Int, identifier: String = "pid-mso-mdoc") -> DeferrredDocument {
    var document = Constants.euPidModel
    document.configurationIdentifier = identifier
    document.docDataFormat = .cbor
    document.credentialsUsageCounts = try? CredentialsUsageCounts(total: 10, remaining: remaining)
    return document
  }

  private static func makePrivateKey() -> SecKey {
    let attributes: [String: Any] = [
      kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
      kSecAttrKeySizeInBits as String: 256
    ]
    var error: Unmanaged<CFError>?
    guard let key = SecKeyCreateRandomKey(attributes as CFDictionary, &error) else {
      fatalError("Failed to create key: \(String(describing: error))")
    }
    return key
  }

  private static func makeJWK(from privateKey: SecKey) throws -> JWK {
    guard let publicKey = SecKeyCopyPublicKey(privateKey) else {
      throw NSError(domain: "TestHelpers", code: -1)
    }
    return try ECPublicKey(publicKey: publicKey, additionalParameters: ["alg": "ES256", "use": "sig", "kid": "test-kid"])
  }
}

private enum TestNSError {
  static let generic = NSError(domain: "PresentationInteractorTests", code: 1)
}
