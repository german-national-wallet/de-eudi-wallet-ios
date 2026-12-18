//
//  RWSCAPinVerificationError.swift
//  logic-api
//
//  Created by Pankaj Sachdeva on 08.12.26.
//

import Foundation

public struct RWSCAPinVerificationError: Error, Equatable, CustomNSError {
  public let backendError: BackendError
  public let tryCounter: Int?

  public init(backendError: BackendError, tryCounter: Int?) {
    self.backendError = backendError
    self.tryCounter = tryCounter
  }

  public var errorUserInfo: [String: Any] {
    [NSUnderlyingErrorKey: backendError]
  }
}
