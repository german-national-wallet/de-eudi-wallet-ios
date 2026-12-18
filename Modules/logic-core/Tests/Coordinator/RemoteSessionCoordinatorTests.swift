//
//  RemoteSessionCoordinatorTests.swift
//  logic-core
//
//  Created by Ameen Qadri on 12.10.26.
//

import XCTest
import MdocDataModel18013
import eudi_lib_sdjwt_swift
@testable import EudiWalletKit
@testable import logic_core

final class RemoteSessionCoordinatorTests: XCTestCase {

  func testDeclineResponse_WhenVerifierReturnsRedirectURI_ThenReturnsIt() async throws {
    let redirectURL = try XCTUnwrap(URL(string: "https://verifier.example/cancelled?transaction=42"))
    let service = DecliningPresentationService(redirectURL: redirectURL)
    let sut = RemoteSessionCoordinatorImpl(session: makeSession(with: service))

    let result = try await sut.declineResponse()

    XCTAssertEqual(result, redirectURL)
  }

  func testDeclineResponse_WhenVerifierReturnsNoRedirectURI_ThenReturnsNil() async throws {
    let service = DecliningPresentationService(redirectURL: nil)
    let sut = RemoteSessionCoordinatorImpl(session: makeSession(with: service))

    let result = try await sut.declineResponse()

    XCTAssertNil(result)
  }

  func testDeclineResponse_ThenSendsNegativeConsentWithoutItems() async throws {
    let service = DecliningPresentationService(redirectURL: nil)
    let sut = RemoteSessionCoordinatorImpl(session: makeSession(with: service))

    _ = try await sut.declineResponse()

    XCTAssertEqual(service.recordedUserAccepted, [false])
    XCTAssertEqual(service.recordedItemCounts, [0])
  }

  func testDeclineResponse_WhenDispatchFails_ThenThrows() async {
    let service = DecliningPresentationService(redirectURL: nil, failure: DecliningPresentationService.DispatchFailure())
    let sut = RemoteSessionCoordinatorImpl(session: makeSession(with: service))

    do {
      _ = try await sut.declineResponse()
      XCTFail("Expected declineResponse to throw")
    } catch {
      XCTAssertTrue(error is DecliningPresentationService.DispatchFailure)
    }
  }

  func testInitialize_WhenRequestMatchesNoStoredDocument_ThenDoesNotFetchAgain() async {
    let service = DecliningPresentationService(redirectURL: nil)
    let session = makeSession(with: service)
    let sut = RemoteSessionCoordinatorImpl(session: session)

    await sut.initialize()
    await sut.initialize()

    XCTAssertEqual(service.receiveRequestCallCount, 1)
    XCTAssertEqual(session.uiError?.code, .noDocumentsAvailable)
  }

  func testInitialize_WhenDownloadFails_ThenFetchesAgainOnRetry() async {
    let service = DecliningPresentationService(
      redirectURL: nil,
      receiveRequestFailure: DecliningPresentationService.DispatchFailure()
    )
    let sut = RemoteSessionCoordinatorImpl(session: makeSession(with: service))

    await sut.initialize()
    await sut.initialize()

    XCTAssertEqual(service.receiveRequestCallCount, 2)
  }

  func testInitialize_WhenAQueryNamesNoClaims_ThenLogsItRequestingNone() async throws {
    let logger = RecordingTransactionLogger()
    let service = ClaimlessPresentationService()
    let sut = RemoteSessionCoordinatorImpl(session: try makeClaimlessSession(with: service, logger: logger))

    await sut.initialize()

    let expected = [ClaimInfo(credentialIdentifier: ClaimlessPresentationService.vct, claims: [])]
    XCTAssertEqual(service.presentation?.listOfClaimsRequested, expected)
    let lastLogged = await logger.logged.last
    XCTAssertEqual(lastLogged, service.transactionLog)
  }

  func testSendResponse_WhenAQueryNamesNoClaims_ThenLogsItPresentingNone() async throws {
    let logger = RecordingTransactionLogger()
    let service = ClaimlessPresentationService()
    let sut = RemoteSessionCoordinatorImpl(session: try makeClaimlessSession(with: service, logger: logger))
    await sut.initialize()

    try await sut.sendResponse(response: RequestItemsWrapper())

    let expected = [ClaimInfo(credentialIdentifier: ClaimlessPresentationService.vct, claims: [])]
    XCTAssertEqual(service.presentation?.transactionResult, .completed)
    XCTAssertEqual(service.presentation?.listOfClaimsRequested, expected)
    XCTAssertEqual(service.presentation?.listOfClaimsPresented, expected)
    let lastLogged = await logger.logged.last
    XCTAssertEqual(lastLogged, service.transactionLog)
  }

  func testSendResponse_WhenDispatchFails_ThenStillLogsPresentingNoneAndThrows() async throws {
    let logger = RecordingTransactionLogger()
    let service = ClaimlessPresentationService(sendFailure: ClaimlessPresentationService.SendFailure())
    let sut = RemoteSessionCoordinatorImpl(session: try makeClaimlessSession(with: service, logger: logger))
    await sut.initialize()

    do {
      try await sut.sendResponse(response: RequestItemsWrapper())
      XCTFail("Expected sendResponse to throw")
    } catch {
      XCTAssertTrue(error is ClaimlessPresentationService.SendFailure)
    }

    XCTAssertEqual(service.presentation?.transactionResult, .notCompleted)
    XCTAssertEqual(
      service.presentation?.listOfClaimsPresented,
      [ClaimInfo(credentialIdentifier: ClaimlessPresentationService.vct, claims: [])]
    )
    let lastLogged = await logger.logged.last
    XCTAssertEqual(lastLogged, service.transactionLog)
  }

  private func makeSession(with service: DecliningPresentationService) -> PresentationSession {
    PresentationSession(
      presentationService: service,
      docIdToPresentInfo: [:],
      documentKeyIndexes: [:],
      userAuthenticationRequired: false,
      localAuthenticationContext: ThreadSafeAuthContext()
    )
  }

  private func makeClaimlessSession(
    with service: ClaimlessPresentationService,
    logger: RecordingTransactionLogger
  ) throws -> PresentationSession {
    let presentInfo = DocPresentInfo(
      docType: ClaimlessPresentationService.vct,
      secureAreaName: nil,
      docDataFormat: .sdjwt,
      displayName: nil,
      docClaims: [],
      typedData: .sdJwt(try CompactParser().getSignedSdJwt(serialisedString: Self.unsignedSdJwt))
    )
    return PresentationSession(
      presentationService: service,
      docIdToPresentInfo: ["pid": presentInfo],
      documentKeyIndexes: [:],
      userAuthenticationRequired: false,
      localAuthenticationContext: ThreadSafeAuthContext(),
      transactionLogger: logger
    )
  }

  // Only parsed, never verified, so the signature is a placeholder.
  private static let unsignedSdJwt: String = {
    let encode: (String) -> String = {
      Data($0.utf8).base64EncodedString()
        .replacingOccurrences(of: "+", with: "-")
        .replacingOccurrences(of: "/", with: "_")
        .replacingOccurrences(of: "=", with: "")
    }
    let header = encode(#"{"alg":"ES256","typ":"dc+sd-jwt"}"#)
    let payload = encode(#"{"vct":"\#(ClaimlessPresentationService.vct)","iss":"https://issuer.example","family_name":"Doe"}"#)
    return "\(header).\(payload).c2lnbmF0dXJl~"
  }()
}

private actor RecordingTransactionLogger: TransactionLogger {
  private(set) var logged: [MdocDataModel18013.TransactionEntry] = []

  func log(transaction: MdocDataModel18013.TransactionEntry) async throws {
    logged.append(transaction)
  }
}

// Logs the way wallet-kit does for a claim-less query: every claim held as requested, the always-sent ones as presented.
private final class ClaimlessPresentationService: PresentationService, @unchecked Sendable {

  struct SendFailure: Error {}

  static let vct = "urn:eudi:pid:1"

  private let sendFailure: Error?

  init(sendFailure: Error? = nil) {
    self.sendFailure = sendFailure
  }

  var flow: FlowType { .other }

  var transactionLog: MdocDataModel18013.TransactionEntry = .presentation(
    .init(
      transactionIdentifier: "presentation-1",
      time: Date(timeIntervalSince1970: 1_790_000_000),
      transactionResult: .notCompleted,
      listOfClaimsRequested: [
        ClaimInfo(credentialIdentifier: vct, claims: ["family_name", "given_name"].map { MdocDataModel18013.ClaimPath([.claim(name: $0)]) })
      ],
      listOfClaimsPresented: []
    )
  )

  var transactionLogger: (any MdocDataModel18013.TransactionLogger)?

  var presentation: MdocDataModel18013.TransactionEntry.Presentation? {
    guard case .presentation(let presentation) = transactionLog else { return nil }
    return presentation
  }

  var zkpDocumentIds: [WalletStorage.Document.ID]? { nil }
  var wrpVerifierPolicy: WrpRegistrationPolicy? { nil }
  var wrpVerifierWarnings: [String: [PresentationPolicyViolation]]? { nil }

  func startQrEngagement(secureAreaName: String?, keyOptions: KeyOptions) async throws -> String {
    ""
  }

  func receiveRequest() async throws -> [MdocDataTransfer18013.UserRequestInfo] {
    [UserRequestInfo(docDataFormats: [Self.vct: .sdjwt], itemsRequested: [Self.vct: [:]])]
  }

  func sendResponse(
    userAccepted: Bool,
    itemsToSend: EudiWalletKit.RequestItems,
    deviceNameSpacesToSend: RequestDeviceNameSpaces?,
    authenticationContext: ThreadSafeAuthContext,
    onSuccess: (@Sendable (URL?) -> Void)?
  ) async throws {
    let alwaysSent = ["iss", "vct"].map { MdocDataModel18013.ClaimPath([.claim(name: $0)]) }
    TransactionLogUtils.withResult(
      sendFailure == nil ? .completed : .notCompleted,
      presented: [ClaimInfo(credentialIdentifier: Self.vct, claims: alwaysSent)],
      transactionLog: &transactionLog
    )
    if let sendFailure {
      throw sendFailure
    }
    onSuccess?(nil)
  }

  func waitForDisconnect() async throws {}
}

private final class DecliningPresentationService: PresentationService, @unchecked Sendable {

  struct DispatchFailure: Error {}

  private let redirectURL: URL?
  private let failure: Error?
  private let receiveRequestFailure: Error?
  private(set) var recordedUserAccepted: [Bool] = []
  private(set) var recordedItemCounts: [Int] = []
  private(set) var receiveRequestCallCount = 0

  init(redirectURL: URL?, failure: Error? = nil, receiveRequestFailure: Error? = nil) {
    self.redirectURL = redirectURL
    self.failure = failure
    self.receiveRequestFailure = receiveRequestFailure
  }

  var flow: FlowType { .other }

  var transactionLog: MdocDataModel18013.TransactionEntry = .otherTransaction(
    .init(
      transactionIdentifier: UUID().uuidString,
      time: Date(),
      transactionResult: .notCompleted,
      description: ["declining"]
    )
  )

  var transactionLogger: (any MdocDataModel18013.TransactionLogger)?

  var zkpDocumentIds: [WalletStorage.Document.ID]? { nil }
  var wrpVerifierPolicy: WrpRegistrationPolicy? { nil }
  var wrpVerifierWarnings: [String: [PresentationPolicyViolation]]? { nil }

  func startQrEngagement(secureAreaName: String?, keyOptions: KeyOptions) async throws -> String {
    ""
  }

  func receiveRequest() async throws -> [MdocDataTransfer18013.UserRequestInfo] {
    receiveRequestCallCount += 1
    if let receiveRequestFailure {
      throw receiveRequestFailure
    }
    return []
  }

  func sendResponse(
    userAccepted: Bool,
    itemsToSend: EudiWalletKit.RequestItems,
    deviceNameSpacesToSend: RequestDeviceNameSpaces?,
    authenticationContext: ThreadSafeAuthContext,
    onSuccess: (@Sendable (URL?) -> Void)?
  ) async throws {
    recordedUserAccepted.append(userAccepted)
    recordedItemCounts.append(itemsToSend.count)
    if let failure {
      throw failure
    }
    onSuccess?(redirectURL)
  }

  func waitForDisconnect() async throws {}
}
