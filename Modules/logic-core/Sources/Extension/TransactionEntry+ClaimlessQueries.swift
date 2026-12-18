//
//  TransactionEntry+ClaimlessQueries.swift
//  logic-core
//
//  Created by Pankaj Sachdeva on 01.12.26.
//

import Foundation
import EudiWalletKit
import MdocDataModel18013

public extension DocElements {
  // True only when the query named no claims at all, not when the named claims are missing from the credential.
  var requestsNoClaims: Bool {
    switch self {
    case .msoMdoc(let doc):
      doc.nameSpacedElements.allSatisfy(\.elements.isEmpty)
    case .sdJwt(let doc):
      doc.sdJwtElements.isEmpty
    }
  }
}

extension DocElements {
  var credentialIdentifier: String {
    switch self {
    case .msoMdoc(let doc): doc.docType
    case .sdJwt(let doc): doc.vct
    }
  }
}

extension Array where Element == [DocElements] {
  // Known gap: a type that is also requested with claims is left as logged and still over-reports, e.g. "23 of 23".
  // The kit merges both queries into one claim list, so the claim-less query's share can't be told apart.
  var claimlessCredentialIdentifiers: Set<String> {
    let elements = joined()
    let claimless = Set(elements.filter(\.requestsNoClaims).map(\.credentialIdentifier))
    let withClaims = Set(elements.filter { !$0.requestsNoClaims }.map(\.credentialIdentifier))
    return claimless.subtracting(withClaims)
  }
}

extension TransactionEntry {
  // For a credential query without claims (OpenID4VP 1.0 section 6.4.1) wallet-kit logs every claim the wallet
  // holds for that type as requested, and the SD-JWT claims that are always sent (cnf, iss, exp, status, ...) as
  // presented. Returns the entry with those credentials requesting and presenting none, or nil if unchanged.
  func withNoClaims(for credentialIdentifiers: Set<String>) -> TransactionEntry? {
    guard case .presentation(let entry) = self else { return nil }
    let emptied: ([ClaimInfo]) -> [ClaimInfo] = { claims in
      claims.map { info in
        credentialIdentifiers.contains(info.credentialIdentifier)
        ? ClaimInfo(credentialIdentifier: info.credentialIdentifier, claims: [])
        : info
      }
    }
    let requested = emptied(entry.listOfClaimsRequested)
    let presented = emptied(entry.listOfClaimsPresented)
    guard requested != entry.listOfClaimsRequested || presented != entry.listOfClaimsPresented else { return nil }
    return .presentation(
      .init(
        transactionIdentifier: entry.transactionIdentifier,
        time: entry.time,
        transactionResult: entry.transactionResult,
        reasonOfNoncompletion: entry.reasonOfNoncompletion,
        listOfClaimsRequested: requested,
        listOfClaimsPresented: presented,
        interactingPartyType: entry.interactingPartyType,
        interactingPartyName: entry.interactingPartyName,
        interactingPartyIdentifier: entry.interactingPartyIdentifier,
        interactingPartyContact: entry.interactingPartyContact,
        isIntermediary: entry.isIntermediary,
        intermediaryIdentifier: entry.intermediaryIdentifier,
        intermediaryName: entry.intermediaryName,
        intermediaryContact: entry.intermediaryContact,
        registrarURL: entry.registrarURL,
        purpose: entry.purpose,
        privacyPolicy: entry.privacyPolicy,
        dpaName: entry.dpaName,
        dpaCountry: entry.dpaCountry,
        dpaContact: entry.dpaContact,
        transactionalData: entry.transactionalData
      )
    )
  }
}
