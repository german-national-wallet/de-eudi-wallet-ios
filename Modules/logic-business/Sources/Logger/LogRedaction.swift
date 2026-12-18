//
//  LogRedaction.swift
//  logic-business
//

import Foundation
import Logging
import SensitivityAttribute

public enum LogRedaction {

  public static let redactedValue = "REDACTED"

  public static func isRedacted(_ key: String, variant: AppBuildVariant = .current) -> Bool {
    switch variant {
    case .DEV, .SANDBOX: staticApiKeys.contains(key.lowercased())
    case .STAGING, .PROD: !allowedKeys.contains(key.lowercased())
    }
  }

  public static func minimumLibraryLogLevel(variant: AppBuildVariant = .current) -> Logger.Level {
    switch variant {
    case .DEV, .SANDBOX: .info
    case .STAGING, .PROD: .warning
    }
  }

  public static func redactedFreeText(_ text: String, variant: AppBuildVariant = .current) -> String {
    switch variant {
    case .DEV, .SANDBOX:
      text
    case .STAGING, .PROD:
      freeTextRules.reduce(text) { text, rule in
        rule.pattern?.stringByReplacingMatches(
          in: text,
          range: NSRange(text.startIndex..., in: text),
          withTemplate: rule.template
        ) ?? redactedValue
      }
    }
  }

  // Outside dev and sandbox only values the library tagged public are kept, so untagged ones are redacted too.
  public static func metadataValue(_ value: Logger.MetadataValue, variant: AppBuildVariant = .current) -> String {
    switch variant {
    case .DEV, .SANDBOX:
      "\(value)"
    case .STAGING, .PROD:
      value.attributes[Sensitivity.self] == .public ? "\(value)" : redactedValue
    }
  }

  private static let freeTextRules: [(pattern: NSRegularExpression?, template: String)] = [
    (try? NSRegularExpression(pattern: #"(https?://[^/\s?#"')]+)[^\s"')]*"#), "$1/\(redactedValue)"),
    (try? NSRegularExpression(pattern: #"(?=[A-Za-z0-9+/=_-]*[0-9])[A-Za-z0-9+/=_-]{32,}"#), redactedValue)
  ]

  private static let staticApiKeys: Set<String> = [
    "x-auth-token",
    "apikey"
  ]

  private static let allowedKeys = Set(
    (mdvmKeys + wpbKeys + rwscaKeys + pnsKeys + issuanceKeys + presentationKeys + nonAssetKeys).map { $0.lowercased() }
  )

  private static let mdvmKeys = [
    "auth-challenge",
    "mdvm_auth_challenge",
    "mdvm_rasp_challenge",
    "wi_rasp_kid",
    // Note: assumed to be the wire name of wi_rasp_kid
    "wi_rasp_symk_kid",
    "mdvm_wi_id",
    "mdvm-wi-id",
    "wi_mdvm_auth_pubk",
    "wi_mdvm_reattest_pubk",
    "wi_android_key_attestation",
    "wi_platform_attestation_challenge",
    "wi_devicecheck_pubk",
    "mpp_devicecheck_attestation",
    // Note: assumed to be the wire name of mpp_devicecheck_attestation
    "pap_devicecheck_attestation",
    "wi_mdvm_register_pop",
    "wi_mdvm_auth_pop",
    "wi_device_class",
    "mdvm_token",
    "mdvm-token"
  ]

  private static let wpbKeys = [
    "wpb_auth_challenge",
    "wpb_wi_id",
    "wpb-wi-id"
  ]

  private static let rwscaKeys = [
    "rwsca_auth_challenge",
    "rwsca_account_id",
    "rwsca-account-id",
    "rwsca_pin_enc_pubk",
    "rwsca_wi_enc_pubk",
    "rwsca_pin_retry_counter"
  ]

  private static let pnsKeys = [
    "pns_auth_challenge"
  ]

  private static let issuanceKeys = [
    "pp_meta_data",
    "ep_meta_data",
    "pp_access_cert",
    "ep_access_cert",
    "pp_registration_cert",
    "ep_registration_cert",
    "wpb_client_id",
    "wpb_redirect_uri",
    "client_id"
  ]

  private static let presentationKeys = [
    "rp_access_cert",
    "rp_registration_cert",
    "rp_client_id",
    "client_id",
    "rp_dcql_query",
    "dcql_query"
  ]

  private static let nonAssetKeys = [
    "content-type",
    "content-length",
    "accept",
    "date",
    "retry-after",
    "traceparent",
    "error",
    "trace_id",
    "number_of_keys"
  ]
}
