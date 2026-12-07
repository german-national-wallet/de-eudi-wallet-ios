//
//  RecentLogsHandlerTests.swift
//  logic-business
//

import Logging
import Testing

@testable import logic_business

struct RecentLogsHandlerTests {

  private let credential = "eyJ4NWMiOlsiTUlJRG9qQ0NBd09nQXdJQkFnSVFXZHd0UE5EVG5aM2VhNytQSjBPaE5qQUtC"
  private let url = "https://verifier.example/presentations/2a03271c-d9e1-46d6-990e-564938911255/oid4vp"

  @Test(arguments: [AppBuildVariant.DEV, .SANDBOX])
  func log_forwardsInfoUnredactedInDevAndSandbox(variant: AppBuildVariant) {
    let recentLogs = RecentLogsBuffer()

    makeLogger(label: "OpenId4VCI", recentLogs: recentLogs, variant: variant)
      .info("data: \(credential) at \(url)")

    #expect(recentLogs.snapshot().map(\.message) == ["[INFO] [OpenId4VCI] data: \(credential) at \(url)"])
  }

  @Test(arguments: [AppBuildVariant.STAGING, .PROD])
  func log_forwardsOnlyRedactedWarningsAndAboveInStagingAndProd(variant: AppBuildVariant) {
    let recentLogs = RecentLogsBuffer()
    let kitLogger = makeLogger(label: "OpenId4VpService", recentLogs: recentLogs, variant: variant)

    kitLogger.notice("Issued credential data: \(credential)")
    kitLogger.error("Claim not found: eu.europa.ec.eudi.pid.1/age_over_18, data: \(credential) at \(url)")

    #expect(recentLogs.snapshot().map(\.message) == [
      "[ERROR] [OpenId4VpService] Claim not found: eu.europa.ec.eudi.pid.1/age_over_18, data: REDACTED at https://verifier.example/REDACTED"
    ])
  }

  @Test
  func log_skipsAppLogsAlreadyBufferedByDebugLogger() {
    let recentLogs = RecentLogsBuffer()

    makeLogger(label: logger.label, recentLogs: recentLogs, variant: .DEV).error("app log")

    #expect(recentLogs.snapshot().isEmpty)
  }

  private func makeLogger(label: String, recentLogs: RecentLogsBuffer, variant: AppBuildVariant) -> Logger {
    Logger(label: label) { RecentLogsHandler(label: $0, recentLogs: recentLogs, variant: variant) }
  }
}
