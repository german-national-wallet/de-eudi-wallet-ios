//
//  AttestationSDK.swift
//  logic-rasp
//
//  Stands in for the RASP vendor SDK when RASP/ does not hold it, see
//  Package.swift. Builds that get shielded never use this: CI requires the
//  SDK there.
//

import Foundation

enum AttestationSDK {

  /// What the SDK does in an app that was not shielded: the challenge token
  /// comes back unchanged.
  static func check(_ token: Data) -> Data? {
    token
  }
}
