//
//  RelyingPartyRegistration.swift
//  logic-core
//

import Foundation

public struct RelyingPartyRegistration: Sendable, Equatable {
  public let legalName: String?
  public let country: String?
  public let identifier: String?

  public init(legalName: String?, country: String?, identifier: String?) {
    self.legalName = legalName
    self.country = country
    self.identifier = identifier
  }
}
