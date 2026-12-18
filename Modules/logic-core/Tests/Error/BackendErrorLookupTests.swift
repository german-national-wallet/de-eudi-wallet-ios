//
//  BackendErrorLookupTests.swift
//  logic-core
//

import Testing
import Foundation
import logic_api
@testable import logic_core

@Suite("BackendError lookup")
struct BackendErrorLookupTests {

  private let backendError = BackendError.serverError(
    code: "WB_SERVICE_UNAVAILABLE", description: "", traceID: "trace-id"
  )

  @Test("A bare BackendError is found as is")
  func bareError() {
    #expect(BackendError.find(in: backendError) == backendError)
  }

  @Test("A BackendError wrapped by wallet-kit is found through WalletError.innerError")
  func walletErrorWrapped() {
    let inner = WalletError(description: "request failed", code: .issuanceRequestFailed, innerError: backendError)
    let outer = WalletError(description: inner.description, code: .issuanceRequestFailed, innerError: inner)

    #expect(BackendError.find(in: outer) == backendError)
  }

  @Test("A BackendError behind NSUnderlyingErrorKey is found")
  func underlyingErrorWrapped() {
    let wrapped = NSError(domain: "test", code: 1, userInfo: [NSUnderlyingErrorKey: backendError])

    #expect(BackendError.find(in: wrapped) == backendError)
  }

  @Test("An MDVMError yields the BackendError it carries")
  func mdvmError() {
    let mdvmBackendError = BackendError.serverError(
      code: MDVMServerErrorCode.securityViolation, description: "", traceID: "mdvm-trace-id"
    )
    let wrapped = WalletError(
      description: "request failed",
      code: .issuanceRequestFailed,
      innerError: MDVMError(backendError: mdvmBackendError)
    )

    #expect(BackendError.find(in: wrapped) == mdvmBackendError)
  }

  @Test("A BackendError carried by a wrong-PIN error is found")
  func pinVerificationErrorWrapped() {
    let wrapped = WalletError(
      description: "request failed",
      code: .issuanceRequestFailed,
      innerError: RWSCAPinVerificationError(backendError: backendError, tryCounter: 1)
    )

    #expect(BackendError.find(in: wrapped) == backendError)
  }

  @Test("An error chain without a BackendError yields nil")
  func noBackendError() {
    let wrapped = WalletError(description: "request failed", code: .issuanceRequestFailed, innerError: URLError(.badServerResponse))

    #expect(BackendError.find(in: wrapped) == nil)
  }
}
