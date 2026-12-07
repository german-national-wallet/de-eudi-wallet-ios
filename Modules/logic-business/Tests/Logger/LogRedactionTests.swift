//
//  LogRedactionTests.swift
//  logic-business
//

import Testing

@testable import logic_business

struct LogRedactionTests {

  @Test(arguments: [AppBuildVariant.DEV, .SANDBOX])
  func isRedacted_onlyHidesStaticApiKeysInDevAndSandbox(variant: AppBuildVariant) {
    #expect(LogRedaction.isRedacted("X-Auth-Token", variant: variant))
    #expect(LogRedaction.isRedacted("apiKey", variant: variant))
    #expect(!LogRedaction.isRedacted("Authorization", variant: variant))
    #expect(!LogRedaction.isRedacted("access_token", variant: variant))
  }

  @Test(arguments: [AppBuildVariant.STAGING, .PROD])
  func isRedacted_onlyShowsAllowedKeysInStagingAndProd(variant: AppBuildVariant) {
    #expect(LogRedaction.isRedacted("X-Auth-Token", variant: variant))
    #expect(LogRedaction.isRedacted("apiKey", variant: variant))
    #expect(LogRedaction.isRedacted("Authorization", variant: variant))
    #expect(LogRedaction.isRedacted("access_token", variant: variant))
    #expect(LogRedaction.isRedacted("code", variant: variant))
    #expect(LogRedaction.isRedacted("", variant: variant))
    #expect(!LogRedaction.isRedacted("mdvm-token", variant: variant))
    #expect(!LogRedaction.isRedacted("RWSCA_ACCOUNT_ID", variant: variant))
    #expect(!LogRedaction.isRedacted("Content-Type", variant: variant))
  }
}
