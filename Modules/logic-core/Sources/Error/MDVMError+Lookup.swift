//
//  MDVMError+Lookup.swift
//  logic-core
//

import Foundation
import logic_api

public extension MDVMError {

  private static let lookupMaxDepth = 8

  // wallet-kit may wrap MDVM errors via IOC flows
  static func find(in error: Error) -> MDVMError? {
    var current: Error? = error
    var depth = 0
    while let candidate = current, depth < lookupMaxDepth {
      if let mdvmError = candidate as? MDVMError {
        return mdvmError
      }
      current = innerError(of: candidate)
      depth += 1
    }
    return nil
  }

  private static func innerError(of error: Error) -> Error? {
    if let walletError = error as? WalletError {
      return walletError.innerError
    }
    return (error as NSError).userInfo[NSUnderlyingErrorKey] as? Error
  }
}
