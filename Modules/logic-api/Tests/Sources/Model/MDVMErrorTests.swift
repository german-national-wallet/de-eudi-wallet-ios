//
//  MDVMErrorTests.swift
//  logic-api
//

import Foundation
import Testing

@testable import logic_api

struct MDVMErrorTests {

  @Test(arguments: [
    (MDVMServerErrorCode.outdatedAppVersion, MDVMError.Kind.updateRequired(.outdatedAppVersion)),
    (MDVMServerErrorCode.outdatedOSVersion, MDVMError.Kind.updateRequired(.outdatedOSVersion)),
    (MDVMServerErrorCode.outdatedPatchLevel, MDVMError.Kind.updateRequired(.outdatedPatchLevel)),
    (MDVMServerErrorCode.deviceVulnerableFixable, MDVMError.Kind.updateRequired(.deviceVulnerableFixable)),
    (MDVMServerErrorCode.deviceVulnerableUnfixable, MDVMError.Kind.deviceBlocked(.deviceVulnerableUnfixable)),
    (MDVMServerErrorCode.invalidBootloaderState, MDVMError.Kind.deviceBlocked(.invalidBootloaderState)),
    (MDVMServerErrorCode.securityViolation, MDVMError.Kind.deviceBlocked(.securityViolation)),
    (MDVMServerErrorCode.challengeExpired, MDVMError.Kind.server),
    ("UNKNOWN_MDVM_CODE", MDVMError.Kind.server)
  ])
  func kind_IsDerivedFromTheErrorCode(code: String, expected: MDVMError.Kind) {
    let error = MDVMError(backendError: .serverError(code: code, description: "", traceID: "trace-id"))

    #expect(error.kind == expected)
  }

  @Test
  func flags_FollowTheKind() {
    let updateRequired = MDVMError(backendError: .serverError(
      code: MDVMServerErrorCode.outdatedOSVersion, description: "", traceID: ""
    ))
    let deviceBlocked = MDVMError(backendError: .serverError(
      code: MDVMServerErrorCode.securityViolation, description: "", traceID: ""
    ))
    let server = MDVMError(backendError: .serverError(
      code: MDVMServerErrorCode.dbUnavailable, description: "", traceID: ""
    ))

    #expect(updateRequired.isUpdateRequired && !updateRequired.isDeviceBlocked)
    #expect(deviceBlocked.isDeviceBlocked && !deviceBlocked.isUpdateRequired)
    #expect(!server.isUpdateRequired && !server.isDeviceBlocked)
    #expect(updateRequired.isBlocking)
    #expect(deviceBlocked.isBlocking)
    #expect(!server.isBlocking)
  }

  @Test
  func errorCodeAndTraceId_ComeFromTheBackendError() {
    let error = MDVMError(backendError: .serverError(code: "CODE", description: "", traceID: "trace-id"))

    #expect(error.errorCode == "CODE")
    #expect(error.traceId == "trace-id")
  }

  @Test
  func hsmUnavailable_IsDisplayedAsServerUnavailable() {
    let error = MDVMError(backendError: .serverError(
      code: MDVMServerErrorCode.hsmUnavailable, description: "", traceID: "trace-id"
    ))

    #expect(error.displayableErrorCode == "SERVER_UNAVAILABLE")
    #expect(error.errorCode == MDVMServerErrorCode.hsmUnavailable)
    #expect(error.kind == .server)
  }

  @Test
  func otherCodes_AreDisplayedUnchanged() {
    let error = MDVMError(backendError: .serverError(
      code: MDVMServerErrorCode.dbUnavailable, description: "", traceID: ""
    ))

    #expect(error.displayableErrorCode == MDVMServerErrorCode.dbUnavailable)
  }
}
