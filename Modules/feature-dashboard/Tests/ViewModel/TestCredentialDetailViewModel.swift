//
//  TestCredentialDetailViewModel.swift
//  feature-dashboard
//
//  Created by Ameen Qadri on 26.04.26.
//

import XCTest
import Cuckoo
import logic_core
import logic_api
import logic_ui
@testable import feature_dashboard
@testable import feature_test

@MainActor
final class TestCredentialDetailViewModel: XCTestCase {

  private var mockInteractor: MockDashboardInteractor!
  private var mockDeepLinkController: MockDeepLinkController!
  private var mockRouter: MockRouterHost!
  private var mockPidRevokeInteractor: MockPIDRevokeInteractor!
  private var connectivityMonitor: MockNetworkConnectivityMonitor!
  private var mockWalletKitController: MockWalletKitController!

  override func setUp() {
    super.setUp()
    mockInteractor = MockDashboardInteractor()
    mockRouter = MockRouterHost()
    mockDeepLinkController = MockDeepLinkController()
    mockPidRevokeInteractor = MockPIDRevokeInteractor()
    connectivityMonitor = .stubbed()
    mockWalletKitController = MockWalletKitController()

    stub(mockWalletKitController) { mock in
      when(mock.credentialDates(for: any())).thenReturn(CredentialDates(issuedAt: nil, expiresAt: nil))
    }
    stub(mockInteractor) { mock in
      when(mock.getWalletKitController()).thenReturn(mockWalletKitController)
    }

    stub(mockRouter) { mock in
      when(mock.pop()).thenDoNothing()
      when(mock.popTo(with: any())).thenDoNothing()
    }
  }

  override func tearDown() {
    mockInteractor = nil
    mockRouter = nil
    mockDeepLinkController = nil
    mockPidRevokeInteractor = nil
    connectivityMonitor = nil
    mockWalletKitController = nil
    super.tearDown()
  }

  private func makeViewModel(document: DocClaimsDecodable) -> CredentialDetailViewModel<MockRouterHost> {
    CredentialDetailViewModel(
      router: mockRouter,
      interactor: mockInteractor,
      document: document,
      deepLinkController: mockDeepLinkController,
      pidRevokeInteractor: mockPidRevokeInteractor,
      connectivityMonitor: connectivityMonitor,
      analyticsController: MockAnalyticsController()
    )
  }

  func testLoadCredentialDates_WhenBothAvailable_ThenShowsIssuanceAndExpiry() async {
    let dates = CredentialDates(
      issuedAt: Date(timeIntervalSince1970: 1_767_268_800),
      expiresAt: Date(timeIntervalSince1970: 1_798_718_400)
    )
    stub(mockWalletKitController) { mock in
      when(mock.credentialDates(for: any())).thenReturn(dates)
    }
    let viewModel = makeViewModel(document: Constants.euPidModel)

    await viewModel.loadCredentialDates()

    XCTAssertEqual(viewModel.documentIssuanceDate, "01.01.2026")
    XCTAssertEqual(viewModel.validityDate, "31.12.2026")
  }

  func testLoadCredentialDates_WhenOnlyIssuanceIsAvailable_ThenLeavesExpiryEmpty() async {
    stub(mockWalletKitController) { mock in
      when(mock.credentialDates(for: any())).thenReturn(
        CredentialDates(issuedAt: Date(timeIntervalSince1970: 1_767_268_800), expiresAt: nil)
      )
    }
    let viewModel = makeViewModel(document: Constants.isoMdlModel)

    await viewModel.loadCredentialDates()

    XCTAssertEqual(viewModel.documentIssuanceDate, "01.01.2026")
    XCTAssertEqual(viewModel.validityDate, "")
  }

  func testLoadCredentialDates_WhenNoneAvailable_ThenLeavesBothEmpty() async {
    let viewModel = makeViewModel(document: Constants.euPidModel)

    await viewModel.loadCredentialDates()

    XCTAssertEqual(viewModel.documentIssuanceDate, "")
    XCTAssertEqual(viewModel.validityDate, "")
  }

  func testViewIssuerDetailTapped_WhenCredentialIsPID_ThenPushesPIDIssuerDetails() {
    stub(mockRouter) { mock in
      when(mock.push(with: any())).thenDoNothing()
    }
    let viewModel = makeViewModel(document: Constants.euPidModel)

    viewModel.viewIssuerDetailTapped()

    let captor = ArgumentCaptor<AppRoute>()
    verify(mockRouter).push(with: captor.capture())
    guard case .featureIssuanceModule(.pidIssuerDetailsView) = captor.value else {
      return XCTFail("Expected the PID issuer details to be pushed")
    }
  }

  func testViewIssuerDetailTapped_WhenCredentialIsEAA_ThenPushesDocumentIssuerDetails() {
    stub(mockRouter) { mock in
      when(mock.push(with: any())).thenDoNothing()
    }
    var document = Constants.isoMdlModel
    document.credentialIssuerIdentifier = "https://issuer.example"
    document.configurationIdentifier = "mdl"
    let viewModel = makeViewModel(document: document)

    viewModel.viewIssuerDetailTapped()

    let captor = ArgumentCaptor<AppRoute>()
    verify(mockRouter).push(with: captor.capture())
    guard case let .featureIssuanceModule(
      .documentIssuerDetailsView(issuerURL, credentialConfigurationId, _, _)
    ) = captor.value else {
      return XCTFail("Expected the document issuer details to be pushed")
    }
    XCTAssertEqual(issuerURL, "https://issuer.example")
    XCTAssertEqual(credentialConfigurationId, "mdl")
  }

  func testViewIssuerDetailTapped_WhenEAAHasNoIssuerDisplay_ThenFallsBackToIssuerHost() {
    stub(mockRouter) { mock in
      when(mock.push(with: any())).thenDoNothing()
    }
    var document = Constants.isoMdlModel
    document.credentialIssuerIdentifier = "https://issuer.example/path"
    document.issuerDisplay = nil
    let viewModel = makeViewModel(document: document)

    viewModel.viewIssuerDetailTapped()

    let captor = ArgumentCaptor<AppRoute>()
    verify(mockRouter).push(with: captor.capture())
    guard case let .featureIssuanceModule(
      .documentIssuerDetailsView(_, _, issuerName, _)
    ) = captor.value else {
      return XCTFail("Expected the document issuer details to be pushed")
    }
    XCTAssertEqual(issuerName, "issuer.example")
  }

  func testDeleteButtonTapped_WhenCredentialIsEAA_ThenAsksForConfirmationWithoutDeleting() {
    let viewModel = makeViewModel(document: Constants.isoMdlModel)

    viewModel.deleteButtonTapped()

    XCTAssertTrue(viewModel.isDeleteConfirmationVisible)
    verify(mockInteractor, times(0)).deleteDocument(with: any())
    verify(mockPidRevokeInteractor, times(0)).deletePIDFromWallet()
  }

  func testDeleteButtonTapped_WhenCredentialIsPID_ThenAsksForConfirmationWithoutDeleting() {
    let viewModel = makeViewModel(document: Constants.euPidModel)

    viewModel.deleteButtonTapped()

    XCTAssertTrue(viewModel.isDeleteConfirmationVisible)
    verify(mockPidRevokeInteractor, times(0)).deletePIDFromWallet()
    verify(mockInteractor, times(0)).deleteDocument(with: any())
  }

  func testDeleteCredential_WhenCredentialIsPIDAndWalletBecomesEmpty_ThenRevokesPIDAndResetsToStartup() async throws {
    let document = Constants.euPidModel

    stub(mockPidRevokeInteractor) { mock in
      when(mock.deletePIDFromWallet()).thenDoNothing()
    }
    stub(mockInteractor) { mock in
      when(mock.getAdditionalDocuments()).thenReturn([])
      when(mock.getPIDDocument()).thenReturn(nil)
    }
    stub(mockDeepLinkController) { mock in
      when(mock.setDeeplinkFlowFlag(any())).thenDoNothing()
    }

    let viewModel = makeViewModel(document: document)

    try await viewModel.deleteCredential()

    verify(mockPidRevokeInteractor).deletePIDFromWallet()
    verify(mockInteractor, times(0)).deleteDocument(with: any())
    verify(mockInteractor, times(0)).clearFirstRunFlag()
    verify(mockDeepLinkController).setDeeplinkFlowFlag(equal(to: false))
    verify(mockRouter).popTo(with: equal(to: .featureStartupModule(.startup)))
    verify(mockRouter, times(0)).pop()
  }

  func testDeleteCredential_WhenCredentialIsPIDAndOtherDocumentsRemain_ThenRevokesPIDKeepsFlagAndPops() async throws {
    let document = Constants.euPidModel

    stub(mockPidRevokeInteractor) { mock in
      when(mock.deletePIDFromWallet()).thenDoNothing()
    }
    stub(mockInteractor) { mock in
      when(mock.getAdditionalDocuments()).thenReturn([Constants.isoMdlModel])
      when(mock.getPIDDocument()).thenReturn(nil)
    }

    let viewModel = makeViewModel(document: document)

    try await viewModel.deleteCredential()

    verify(mockPidRevokeInteractor).deletePIDFromWallet()
    verify(mockInteractor, times(0)).deleteDocument(with: any())
    verify(mockInteractor, times(0)).clearFirstRunFlag()
    verify(mockRouter).pop()
    verify(mockRouter, times(0)).popTo(with: any())
    verify(mockDeepLinkController, times(0)).setDeeplinkFlowFlag(any())
  }

  func testDeleteCredential_WhenCredentialIsNotPIDAndWalletStillHasDocuments_ThenPopsWithoutReset() async throws {
    let document = Constants.isoMdlModel

    stub(mockInteractor) { mock in
      when(mock.deleteDocument(with: any())).thenDoNothing()
      when(mock.getAdditionalDocuments()).thenReturn([Constants.isoMdlModel])
      when(mock.getPIDDocument()).thenReturn(nil)
    }

    let viewModel = makeViewModel(document: document)

    try await viewModel.deleteCredential()

    verify(mockInteractor).deleteDocument(with: equal(to: document.id))
    verify(mockPidRevokeInteractor, times(0)).deletePIDFromWallet()
    verify(mockInteractor, times(0)).clearFirstRunFlag()
    verify(mockRouter).pop()
    verify(mockRouter, times(0)).popTo(with: any())
    verify(mockDeepLinkController, times(0)).setDeeplinkFlowFlag(any())
  }

  func testDeleteCredential_WhenCredentialIsNotPIDAndWalletBecomesEmpty_ThenResetsToStartup() async throws {
    let document = Constants.isoMdlModel

    stub(mockInteractor) { mock in
      when(mock.deleteDocument(with: any())).thenDoNothing()
      when(mock.getAdditionalDocuments()).thenReturn([])
      when(mock.getPIDDocument()).thenReturn(nil)
    }

    stub(mockDeepLinkController) { mock in
      when(mock.setDeeplinkFlowFlag(any())).thenDoNothing()
    }

    let viewModel = makeViewModel(document: document)

    try await viewModel.deleteCredential()

    verify(mockInteractor).deleteDocument(with: equal(to: document.id))
    verify(mockPidRevokeInteractor, times(0)).deletePIDFromWallet()
    verify(mockInteractor, times(0)).clearFirstRunFlag()
    verify(mockDeepLinkController).setDeeplinkFlowFlag(equal(to: false))
    verify(mockRouter).popTo(with: equal(to: .featureStartupModule(.startup)))
    verify(mockRouter, times(0)).pop()
  }

  func testDeleteCredential_WhenDeleteDocumentThrows_ThenShowsErrorAndDoesNotNavigate() async throws {
    let document = Constants.isoMdlModel
    let expectedError = NSError(domain: "test", code: -1, userInfo: nil)

    stub(mockInteractor) { mock in
      when(mock.deleteDocument(with: any())).thenThrow(expectedError)
    }

    let viewModel = makeViewModel(document: document)

    try await viewModel.deleteCredential()

    XCTAssertTrue(viewModel.isErrorPopupVisible)

    verify(mockInteractor).deleteDocument(with: equal(to: document.id))
    verify(mockPidRevokeInteractor, times(0)).deletePIDFromWallet()
    verify(mockInteractor, times(0)).getAdditionalDocuments()
    verify(mockInteractor, times(0)).getPIDDocument()
    verify(mockInteractor, times(0)).clearFirstRunFlag()
    verify(mockRouter, times(0)).pop()
    verify(mockRouter, times(0)).popTo(with: any())
    verify(mockDeepLinkController, times(0)).setDeeplinkFlowFlag(any())
  }

  func testDeleteCredential_WhenPIDDeletionFailsOffline_ThenShowsNoInternetDialogInsteadOfErrorPopup() async throws {
    stub(mockPidRevokeInteractor) { mock in
      when(mock.deletePIDFromWallet()).thenThrow(NetworkError.noInternet)
    }
    let viewModel = makeViewModel(document: Constants.euPidModel)

    try await viewModel.deleteCredential()

    XCTAssertTrue(viewModel.noInternetDialog.isPresented)
    XCTAssertFalse(viewModel.isErrorPopupVisible)
    verify(mockInteractor, times(0)).getAdditionalDocuments()
    verifyNoMoreInteractions(mockRouter)
  }

  func testDeleteCredential_WhenPIDDeletionFailsOfflineAndRetryTapped_ThenDeletesAgain() async throws {
    let attempted = expectation(description: "PID deletion attempted twice")
    attempted.expectedFulfillmentCount = 2
    stub(mockPidRevokeInteractor) { mock in
      when(mock.deletePIDFromWallet()).then { _ in
        attempted.fulfill()
        throw NetworkError.noInternet
      }
    }
    let viewModel = makeViewModel(document: Constants.euPidModel)

    try await viewModel.deleteCredential()
    viewModel.noInternetDialog.retry()

    await fulfillment(of: [attempted], timeout: 5)
  }

  func testDeleteCredential_WhenLocalDeletionFailsWhileOffline_ThenShowsTheExistingErrorPopup() async throws {
    connectivityMonitor = .stubbed(isOffline: true)
    stub(mockInteractor) { mock in
      when(mock.deleteDocument(with: any())).thenThrow(NSError(domain: "test", code: -1, userInfo: nil))
    }
    let viewModel = makeViewModel(document: Constants.isoMdlModel)

    try await viewModel.deleteCredential()

    XCTAssertTrue(viewModel.isErrorPopupVisible)
    XCTAssertFalse(viewModel.noInternetDialog.isPresented)
  }
}
