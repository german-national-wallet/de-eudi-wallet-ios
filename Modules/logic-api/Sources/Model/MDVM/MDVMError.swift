//
//  MDVMError.swift
//  logic-api
//

import Foundation

public struct MDVMError: Error, Equatable, Sendable {

  private enum DisplayErrorCode {
    static let serverUnavailable = "SERVER_UNAVAILABLE"
  }

  public enum UpdateRequiredReason: Equatable, Sendable {
    case outdatedAppVersion
    case outdatedOSVersion
    case outdatedPatchLevel
    case deviceVulnerableFixable
  }

  public enum DeviceBlockedReason: Equatable, Sendable {
    case deviceVulnerableUnfixable
    case invalidBootloaderState
    case securityViolation
  }

  public enum Kind: Equatable, Sendable {
    /// Fixable
    case updateRequired(UpdateRequiredReason)
    /// Non-fixable
    case deviceBlocked(DeviceBlockedReason)
    /// Generic MDVM error
    case server
  }

  public let backendError: BackendError

  public init(backendError: BackendError) {
    self.backendError = backendError
  }

  public var errorCode: String { backendError.errorCode }

  public var displayableErrorCode: String {
    switch backendError.errorCode {
    case MDVMServerErrorCode.hsmUnavailable:
      return DisplayErrorCode.serverUnavailable
    default:
      return backendError.errorCode
    }
  }

  public var traceId: String { backendError.traceId }

  public var kind: Kind {
    switch backendError.errorCode {
    case MDVMServerErrorCode.outdatedAppVersion: .updateRequired(.outdatedAppVersion)
    case MDVMServerErrorCode.outdatedOSVersion: .updateRequired(.outdatedOSVersion)
    case MDVMServerErrorCode.outdatedPatchLevel: .updateRequired(.outdatedPatchLevel)
    case MDVMServerErrorCode.deviceVulnerableFixable: .updateRequired(.deviceVulnerableFixable)
    case MDVMServerErrorCode.deviceVulnerableUnfixable: .deviceBlocked(.deviceVulnerableUnfixable)
    case MDVMServerErrorCode.invalidBootloaderState: .deviceBlocked(.invalidBootloaderState)
    case MDVMServerErrorCode.securityViolation: .deviceBlocked(.securityViolation)
    default: .server
    }
  }

  public var isUpdateRequired: Bool {
    if case .updateRequired = kind { return true }
    return false
  }

  public var isDeviceBlocked: Bool {
    if case .deviceBlocked = kind { return true }
    return false
  }

  public var isBlocking: Bool {
    isUpdateRequired || isDeviceBlocked
  }
}
