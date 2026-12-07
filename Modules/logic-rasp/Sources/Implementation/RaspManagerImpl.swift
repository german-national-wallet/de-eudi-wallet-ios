//
//  RaspManagerImpl.swift
//  logic-rasp
//

import Foundation

public final class RaspManagerImpl: RASPManager {

  public init() {}

  public func challenge(_ challenge: String) -> String? {
    guard let challengeToken = Data(base64Encoded: challenge) else {
      return nil
    }
    return AttestationSDK.check(challengeToken)?.base64EncodedString()
  }
}
