//
//  BackendError+Lookup.swift
//  logic-core
//

import Foundation
import logic_api

public extension BackendError {

  private static let lookupMaxDepth = 8

  static func find(in error: Error) -> BackendError? {
    if let mdvmError = MDVMError.find(in: error) {
      return mdvmError.backendError
    }
    var current: Error? = error
    var depth = 0
    while let candidate = current, depth < lookupMaxDepth {
      if let backendError = candidate as? BackendError {
        return backendError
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
