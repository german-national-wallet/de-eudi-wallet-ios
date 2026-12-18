//
//  RWSCAInitializePinAndStartPinSessionPayload.swift
//  logic-api
//

import Foundation

public struct RWSCAInitializePinAndStartPinSessionPayload: Codable {

  enum CodingKeys: String, CodingKey {
    case wiRwscaPinPubk = "wi_rwsca_pin_pubk"
    case wiRwscaEncPubk = "wi_rwsca_enc_pubk"
  }

  let wiRwscaPinPubk: String
  let wiRwscaEncPubk: String

  public init(wiRwscaPinPubk: String, wiRwscaEncPubk: String) {
    self.wiRwscaPinPubk = wiRwscaPinPubk
    self.wiRwscaEncPubk = wiRwscaEncPubk
  }
}
