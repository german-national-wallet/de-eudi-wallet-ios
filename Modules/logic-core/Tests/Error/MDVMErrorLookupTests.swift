//
//  MDVMErrorLookupTests.swift
//  logic-core
//

import Testing
import Foundation
import logic_api
@testable import logic_core

@Suite("MDVMError lookup")
struct MDVMErrorLookupTests {

  private let mdvmError = MDVMError(backendError: .serverError(
    code: MDVMServerErrorCode.securityViolation, description: "", traceID: "trace-id"
  ))

  @Test("A bare MDVMError is found as is")
  func bareError() {
    #expect(MDVMError.find(in: mdvmError) == mdvmError)
  }

  @Test("An MDVMError wrapped by wallet-kit is found through WalletError.innerError")
  func walletErrorWrapped() {
    let inner = WalletError(description: "request failed", code: .issuanceRequestFailed, innerError: mdvmError)
    let outer = WalletError(description: inner.description, code: .issuanceRequestFailed, innerError: inner)

    #expect(MDVMError.find(in: outer) == mdvmError)
  }

  @Test("An MDVMError behind NSUnderlyingErrorKey is found")
  func underlyingErrorWrapped() {
    let wrapped = NSError(domain: "test", code: 1, userInfo: [NSUnderlyingErrorKey: mdvmError])

    #expect(MDVMError.find(in: wrapped) == mdvmError)
  }

  @Test("An error chain without MDVMError yields nil")
  func noMDVMError() {
    let backendError = BackendError.serverError(code: "OTHER", description: "", traceID: "")
    let wrapped = WalletError(description: "request failed", code: .issuanceRequestFailed, innerError: backendError)

    #expect(MDVMError.find(in: wrapped) == nil)
  }
}
