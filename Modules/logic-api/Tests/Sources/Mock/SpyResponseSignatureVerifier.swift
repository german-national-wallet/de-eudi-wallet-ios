//
//  SpyResponseSignatureVerifier.swift
//  logic-api
//

import Foundation

@testable import logic_api

final class SpyResponseSignatureVerifier: HTTPResponseSignatureVerifier {
  struct Call: Equatable {
    let label: String
    let method: String
    let path: String
    let authChallenge: String?
  }

  var error: Error?
  private(set) var calls: [Call] = []

  func verify(
    _ response: NetworkResponse,
    label: String,
    method: String,
    path: String,
    authChallenge: String?
  ) throws {
    calls.append(Call(label: label, method: method, path: path, authChallenge: authChallenge))
    if let error { throw error }
  }
}
