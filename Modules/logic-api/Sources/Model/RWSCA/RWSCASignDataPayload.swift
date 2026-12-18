//
//  RWSCASignDataPayload.swift
//  logic-api
//

import Foundation

public struct RWSCASignDataPayload: Codable, Equatable {

  enum CodingKeys: String, CodingKey {
    case rwscaWIWrappedPrvk = "rwsca_wi_wrapped_prvk"
    case wiKeyBindingDataHash = "wi_key_binding_data_hash"
    case rwscaPinSessionToken = "rwsca_pin_session_token"
  }

  public let rwscaWIWrappedPrvk: String
  public let wiKeyBindingDataHash: String
  public let rwscaPinSessionToken: String?

  public init(rwscaWIWrappedPrvk: String, wiKeyBindingDataHash: String, rwscaPinSessionToken: String? = nil) {
    self.rwscaWIWrappedPrvk = rwscaWIWrappedPrvk
    self.wiKeyBindingDataHash = wiKeyBindingDataHash
    self.rwscaPinSessionToken = rwscaPinSessionToken
  }
}
