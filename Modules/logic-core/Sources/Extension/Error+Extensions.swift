//
//  Error+Extensions.swift
//  logic-core
//
//  Created by Pankaj Sachdeva on 26.08.26.
//

import Foundation
import EudiWalletKit
import MdocSecurity18013
import OpenID4VCI

public extension Error {
  var isGrantRejection: Bool {
    if let walletError = self as? WalletError, let inner = walletError.innerError {
      return inner.isGrantRejection
    }
    guard let issuanceError = self as? CredentialIssuanceError else { return false }
    switch issuanceError {
    case .pushedAuthorizationRequestFailed(let error, _),
        .accessTokenRequestFailed(let error, _),
        .requestFailed(_, let error, _):
      return error == "invalid_grant"
    default:
      return false
    }
  }

  /// The issuer's signed metadata is missing, not trusted or invalid, which is an issuer-side failure.
  var isIssuerMetadataVerificationFailure: Bool {
    if let walletError = self as? WalletError, let inner = walletError.innerError {
      return inner.isIssuerMetadataVerificationFailure
    }
    guard let metadataError = self as? CredentialIssuerMetadataError else { return false }
    switch metadataError {
    case .missingSignedMetadata,
        .missingContentType,
        .missingRightContentTypeHeader,
        .invalidSignedMetadata,
        .invalidJOSEHeader,
        .invalidJWTClaims,
        .nonParseableSignedMetadata,
        .invalidIssuerTrust:
      return true
    default:
      return false
    }
  }

  // During issuance wallet-kit raises `.trustError` only for the issued SD-JWT (its x5c chain or signing key).
  // A rejected registration certificate surfaces as `WRPRCError.policyNotMet` instead.
  var isIssuedCredentialTrustFailure: Bool {
    if let walletError = self as? WalletError {
      return walletError.code == .trustError || walletError.innerError?.isIssuedCredentialTrustFailure == true
    }
    guard let msoError = self as? MsoValidationError else { return false }
    switch msoError {
    case .issuerTrustFailed:
      return true
    case .multipleErrors(let errors):
      return errors.contains { $0.isIssuedCredentialTrustFailure }
    default:
      return false
    }
  }
}
