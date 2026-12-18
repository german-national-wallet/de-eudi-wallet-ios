//
//  WPBRegisterRequest.swift
//  wallet-backend
//

import Foundation
import logic_api

struct WPBRegisterRequest: NetworkRequest {
  typealias Response = WPBRegisterResponse

  var baseURL: String?
  var method: NetworkMethod { .POST }
  var additionalHeaders: [String: String]
  var path: String = WPBConstants.Path.register
  var body: Data?

  init(body: Data?, additionalHeaders: [String: String]) {
    self.body = body
    self.additionalHeaders = additionalHeaders
  }
}
