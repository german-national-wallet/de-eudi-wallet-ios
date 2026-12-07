//
//  MDVMChallengeResponse.swift
//  logic-api
//

import Foundation

struct MDVMChallengeResponse: Decodable {
  let mdvmAuthChallenge: String
  let mdvmRaspChallenge: String?

  enum CodingKeys: String, CodingKey {
    case mdvmAuthChallenge = "mdvm_auth_challenge"
    case mdvmRaspChallenge = "mdvm_rasp_challenge"
  }
}
