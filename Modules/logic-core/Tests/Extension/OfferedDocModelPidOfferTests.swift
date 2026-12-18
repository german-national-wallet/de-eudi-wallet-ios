//
//  OfferedDocModelPidOfferTests.swift
//  logic-core
//

import Testing
import MdocDataModel18013
import EudiWalletKit

@testable import logic_core

struct OfferedDocModelPidOfferTests {

  private let pidProviderURL = "https://pid.example.com"

  @Test(arguments: [DocumentTypeIdentifier.mDocPid, .sdJwtPid])
  func pidFromPidProvider_IsPidOffer(docType: DocumentTypeIdentifier) {
    #expect(offeredDocModel(docType).isPidOffer(credentialIssuer: pidProviderURL, pidProviderURL: pidProviderURL))
  }

  @Test(arguments: [
    ("https://pid.example.com/", "https://pid.example.com"),
    ("https://pid.example.com", "https://pid.example.com/")
  ])
  func pidFromPidProvider_IgnoresTrailingSlash(credentialIssuer: String, configuredURL: String) {
    #expect(offeredDocModel(.sdJwtPid).isPidOffer(credentialIssuer: credentialIssuer, pidProviderURL: configuredURL))
  }

  @Test(arguments: [DocumentTypeIdentifier.mDocPid, .sdJwtPid], [
    "https://issuer.example.org",
    "https://pid.example.com.evil.org",
    "https://pid.example.com/other",
    "http://pid.example.com"
  ])
  func pidFromOtherIssuer_IsNotPidOffer(docType: DocumentTypeIdentifier, credentialIssuer: String) {
    #expect(!offeredDocModel(docType).isPidOffer(credentialIssuer: credentialIssuer, pidProviderURL: pidProviderURL))
  }

  @Test
  func pidWithoutKnownIssuer_IsNotPidOffer() {
    #expect(!offeredDocModel(.mDocPid).isPidOffer(credentialIssuer: nil, pidProviderURL: pidProviderURL))
  }

  @Test(arguments: [nil, ""] as [String?])
  func pidWithoutConfiguredPidProvider_IsNotPidOffer(configuredURL: String?) {
    #expect(!offeredDocModel(.mDocPid).isPidOffer(credentialIssuer: pidProviderURL, pidProviderURL: configuredURL))
  }

  @Test(arguments: [DocumentTypeIdentifier.other(formatType: "org.iso.18013.5.1.mDL"), .mDocPseudonym])
  func nonPidFromPidProvider_IsNotPidOffer(docType: DocumentTypeIdentifier) {
    #expect(!offeredDocModel(docType).isPidOffer(credentialIssuer: pidProviderURL, pidProviderURL: pidProviderURL))
  }

  private func offeredDocModel(_ docType: DocumentTypeIdentifier) -> OfferedDocModel {
    let isSdJwt = docType == .sdJwtPid
    return OfferedDocModel(
      credentialConfigurationIdentifier: "test_configuration",
      docType: isSdJwt ? nil : docType.rawValue,
      vct: isSdJwt ? docType.rawValue : nil,
      scope: nil,
      identifier: nil,
      displayName: "Test document",
      algValuesSupported: [],
      claims: [],
      credentialOptions: CredentialOptions(credentialPolicy: .rotateUse, batchSize: 1),
      keyOptions: nil
    )
  }
}
