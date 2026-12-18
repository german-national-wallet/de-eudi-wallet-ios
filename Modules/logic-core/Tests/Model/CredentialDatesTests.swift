//
//  CredentialDatesTests.swift
//  logic-core
//
//  Created by Pankaj Sachdeva on 03.12.26.
//

import XCTest
import EudiWalletKit
import MdocDataModel18013
import WalletStorage
@testable import logic_core

final class CredentialDatesTests: XCTestCase {

  private let issuedAt = Date(timeIntervalSince1970: 1_767_268_800)
  private let expiresAt = Date(timeIntervalSince1970: 1_798_718_400)
  private static let credentialFrom = Date(timeIntervalSince1970: 1_780_000_000)
  private static let credentialUntil = Date(timeIntervalSince1970: 1_790_000_000)
  private var credentialFrom: Date { Self.credentialFrom }
  private var credentialUntil: Date { Self.credentialUntil }

  func testResolve_WhenBatchIssued_ThenShowsTheAuthorizationLifetimeNotTheCredentialDates() async {
    let lookups = Lookups(
      lifetime: AuthorizationLifetime(issuedAt: issuedAt, expiresAt: expiresAt),
      signedDate: credentialFrom
    )

    let dates = await resolve(document(format: .cbor), isBatchIssued: true, lookups)

    XCTAssertEqual(dates, CredentialDates(issuedAt: issuedAt, expiresAt: expiresAt))
    XCTAssertEqual(lookups.signedDateCalls, 0)
  }

  func testResolve_WhenBatchIssuedWithoutAuthorizationExpiry_ThenShowsOnlyTheIssueDate() async {
    let lookups = Lookups(lifetime: AuthorizationLifetime(issuedAt: issuedAt, expiresAt: nil))

    let dates = await resolve(document(format: .sdjwt), isBatchIssued: true, lookups)

    XCTAssertEqual(dates, CredentialDates(issuedAt: issuedAt, expiresAt: nil))
  }

  func testResolve_WhenBatchIssuedWithoutStoredLifetime_ThenShowsNoDatesInsteadOfTheCredentialDates() async {
    let lookups = Lookups(lifetime: nil)

    let dates = await resolve(document(format: .sdjwt), isBatchIssued: true, lookups)

    XCTAssertEqual(dates, CredentialDates(issuedAt: nil, expiresAt: nil))
  }

  func testResolve_WhenSdJwtIsNotBatchIssued_ThenShowsIatAndExp() async {
    let lookups = Lookups(lifetime: AuthorizationLifetime(issuedAt: issuedAt, expiresAt: expiresAt))

    let dates = await resolve(document(format: .sdjwt), isBatchIssued: false, lookups)

    XCTAssertEqual(dates, CredentialDates(issuedAt: credentialFrom, expiresAt: credentialUntil))
    XCTAssertEqual(lookups.lifetimeCalls, 0)
  }

  func testResolve_WhenSdJwtHasNoIatOrExp_ThenShowsNoDates() async {
    let lookups = Lookups(lifetime: nil)

    let dates = await resolve(document(format: .sdjwt, validFrom: nil, validUntil: nil), isBatchIssued: false, lookups)

    XCTAssertEqual(dates, CredentialDates(issuedAt: nil, expiresAt: nil))
  }

  func testResolve_WhenMdocIsNotBatchIssued_ThenShowsSignedAndValidUntilNotValidFrom() async {
    let signed = Date(timeIntervalSince1970: 1_779_000_000)
    let lookups = Lookups(lifetime: AuthorizationLifetime(issuedAt: issuedAt, expiresAt: expiresAt), signedDate: signed)

    let dates = await resolve(document(format: .cbor), isBatchIssued: false, lookups)

    XCTAssertEqual(dates, CredentialDates(issuedAt: signed, expiresAt: credentialUntil))
    XCTAssertEqual(lookups.lifetimeCalls, 0)
  }

  func testResolve_WhenMdocHasNoSignedDate_ThenShowsOnlyTheExpiry() async {
    let lookups = Lookups(lifetime: nil, signedDate: nil)

    let dates = await resolve(document(format: .cbor), isBatchIssued: false, lookups)

    XCTAssertEqual(dates, CredentialDates(issuedAt: nil, expiresAt: credentialUntil))
  }

  func testResolve_WhenSdJwtIsDecodedByWalletKit_ThenShowsIatNotNbf() async throws {
    let iat = 1_780_000_000
    let nbf = 1_781_000_000
    let exp = 1_790_000_000
    let stored = WalletStorage.Document(
      docType: "urn:eudi:pid:de:1",
      docDataFormat: .sdjwt,
      data: Data(try sdJwt(payload: ["iss": "https://issuer.example", "vct": "urn:eudi:pid:de:1", "iat": iat, "nbf": nbf, "exp": exp]).utf8),
      docKeyInfo: nil,
      createdAt: nil,
      metadata: nil,
      displayName: nil,
      status: .issued
    )
    let decoded = try XCTUnwrap(SdJwtUtils.toSdJwtDocModel(doc: stored, uiCulture: nil))

    let dates = await CredentialDates.resolve(
      for: decoded,
      isBatchIssued: false,
      authorizationLifetime: { nil },
      signedDate: { nil }
    )

    XCTAssertEqual(dates, CredentialDates(
      issuedAt: Date(timeIntervalSince1970: TimeInterval(iat)),
      expiresAt: Date(timeIntervalSince1970: TimeInterval(exp))
    ))
  }

  func testIsBatchIssued_WhenTheBatchSizeWasStored_ThenItWinsOverTheIssuanceRule() {
    XCTAssertFalse(CredentialDates.isBatchIssued(storedBatchSize: 1, configuredBatchSize: 5))
    XCTAssertTrue(CredentialDates.isBatchIssued(storedBatchSize: 5, configuredBatchSize: 1))
  }

  func testIsBatchIssued_WhenNoBatchSizeWasStored_ThenFallsBackToTheIssuanceRule() {
    XCTAssertTrue(CredentialDates.isBatchIssued(storedBatchSize: nil, configuredBatchSize: 5))
    XCTAssertFalse(CredentialDates.isBatchIssued(storedBatchSize: nil, configuredBatchSize: 1))
  }

  private func sdJwt(payload: [String: Any]) throws -> String {
    let header = try base64URL(JSONSerialization.data(withJSONObject: ["alg": "ES256", "typ": "dc+sd-jwt"]))
    let body = try base64URL(JSONSerialization.data(withJSONObject: payload))
    return "\(header).\(body).\(base64URL(Data(repeating: 1, count: 64)))~"
  }

  private func base64URL(_ data: Data) -> String {
    data.base64EncodedString()
      .replacingOccurrences(of: "+", with: "-")
      .replacingOccurrences(of: "/", with: "_")
      .replacingOccurrences(of: "=", with: "")
  }

  private func resolve(_ document: DeferrredDocument, isBatchIssued: Bool, _ lookups: Lookups) async -> CredentialDates {
    await CredentialDates.resolve(
      for: document,
      isBatchIssued: isBatchIssued,
      authorizationLifetime: { lookups.authorizationLifetime() },
      signedDate: { lookups.credentialSignedDate() }
    )
  }

  private func document(
    format: DocDataFormat,
    validFrom: Date? = credentialFrom,
    validUntil: Date? = credentialUntil
  ) -> DeferrredDocument {
    DeferrredDocument(
      id: "document-1",
      statusList: nil,
      createdAt: Date(timeIntervalSince1970: 1_800_000_000),
      modifiedAt: nil,
      displayName: nil,
      docType: "urn:eudi:pid:de:1",
      docClaims: [],
      docDataFormat: format,
      ageOverXX: [:],
      display: nil,
      issuerDisplay: nil,
      credentialIssuerIdentifier: nil,
      configurationIdentifier: nil,
      validFrom: validFrom,
      validUntil: validUntil,
      secureAreaName: nil,
      credentialsUsageCounts: nil,
      credentialPolicy: .rotateUse
    )
  }
}

private final class Lookups {
  private let lifetime: AuthorizationLifetime?
  private let signedDate: Date?
  private(set) var lifetimeCalls = 0
  private(set) var signedDateCalls = 0

  init(lifetime: AuthorizationLifetime?, signedDate: Date? = nil) {
    self.lifetime = lifetime
    self.signedDate = signedDate
  }

  func authorizationLifetime() -> AuthorizationLifetime? {
    lifetimeCalls += 1
    return lifetime
  }

  func credentialSignedDate() -> Date? {
    signedDateCalls += 1
    return signedDate
  }
}
