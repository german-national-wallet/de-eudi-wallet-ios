//
//  WPBRegisterPayload.swift
//  wallet-backend
//

public struct WPBRegisterPayload: Encodable, Equatable {
  public let wiWPBEncPublicKey: String

  enum CodingKeys: String, CodingKey {
    case wiWPBEncPublicKey = "wi_wpb_enc_pubk"
  }

  public init(wiWPBEncPublicKey: String) {
    self.wiWPBEncPublicKey = wiWPBEncPublicKey
  }
}
