//
//  CredentialDates.swift
//  logic-core
//
//  Created by Pankaj Sachdeva on 25.11.26.
//

import Foundation
import EudiWalletKit

public struct CredentialDates: Equatable, Sendable {
  public let issuedAt: Date?
  public let expiresAt: Date?

  public init(issuedAt: Date?, expiresAt: Date?) {
    self.issuedAt = issuedAt
    self.expiresAt = expiresAt
  }
}

extension CredentialDates {
  // The batch size stored at issuance wins, because the issuance rule can change after the credential was issued.
  static func isBatchIssued(storedBatchSize: Int?, configuredBatchSize: Int) -> Bool {
    (storedBatchSize ?? configuredBatchSize) > 1
  }

  // Batch-issued credentials are renewed with a refresh token, so they show the authorization's lifetime
  // instead of the dates of whichever credential in the batch happens to be stored.
  static func resolve(
    for document: DocClaimsDecodable,
    isBatchIssued: Bool,
    authorizationLifetime: () async -> AuthorizationLifetime?,
    signedDate: () async -> Date?
  ) async -> CredentialDates {
    if isBatchIssued {
      let lifetime = await authorizationLifetime()
      return CredentialDates(issuedAt: lifetime?.issuedAt, expiresAt: lifetime?.expiresAt)
    }
    switch document.docDataFormat {
    case .cbor:
      return CredentialDates(issuedAt: await signedDate(), expiresAt: document.validUntil)
    case .sdjwt:
      // wallet-kit reads validFrom from `iat` and validUntil from `exp`; `nbf` is not used.
      return CredentialDates(issuedAt: document.validFrom, expiresAt: document.validUntil)
    }
  }
}
