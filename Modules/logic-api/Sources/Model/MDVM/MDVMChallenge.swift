//
//  MDVMChallenge.swift
//  logic-api
//

import Foundation

public struct MDVMChallenge: Sendable, Equatable {
  public let mdvmAuthChallenge: String
  public let mdvmRaspChallenge: String?

  public init(mdvmAuthChallenge: String, mdvmRaspChallenge: String?) {
    self.mdvmAuthChallenge = mdvmAuthChallenge
    self.mdvmRaspChallenge = mdvmRaspChallenge
  }
}
