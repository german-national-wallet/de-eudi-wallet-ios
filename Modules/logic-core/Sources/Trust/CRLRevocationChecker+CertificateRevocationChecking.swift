//
//  CRLRevocationChecker+CertificateRevocationChecking.swift
//  logic-core
//

import Foundation
import EudiEtsi1196x2
import logic_api

extension CRLRevocationChecker: CertificateRevocationChecking {
  func isNotRevoked(certificate: Data, issuer: Data) -> Bool {
    invoke(certificate: certificate, issuer: issuer) is IosRevocationStatusGood
  }
}
