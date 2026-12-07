//
//  MDVMChallengePayload.swift
//  logic-api
//

import Foundation

public struct MDVMChallengePayload: Encodable, Equatable {
  public let wiRASPSymkKid: String?

  enum CodingKeys: String, CodingKey {
    case wiRASPSymkKid = "wi_rasp_symk_kid"
  }

  public init(wiRASPSymkKid: String?) {
    self.wiRASPSymkKid = wiRASPSymkKid
  }
}
