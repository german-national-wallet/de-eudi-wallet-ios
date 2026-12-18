//
//  RWSCAStartPinSessionPayload.swift
//  logic-api
//

import Foundation

public struct RWSCAStartPinSessionPayload: Codable {

  enum CodingKeys: String, CodingKey {
    case wiRwscaEncPubk = "wi_rwsca_enc_pubk"
  }

  let wiRwscaEncPubk: String

  public init(wiRwscaEncPubk: String) {
    self.wiRwscaEncPubk = wiRwscaEncPubk
  }
}
