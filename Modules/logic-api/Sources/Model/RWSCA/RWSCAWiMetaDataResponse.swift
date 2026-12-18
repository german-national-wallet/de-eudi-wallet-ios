//
//  RWSCAWiMetaDataResponse.swift
//  logic-api
//

import JOSESwift

struct RWSCAWiMetaDataResponse: Decodable {
  let rwscaWiEncPubk: ECPublicKey

  enum CodingKeys: String, CodingKey {
    case rwscaWiEncPubk = "rwsca_wi_enc_pubk"
  }
}
