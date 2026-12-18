//
//  AutomationsConstants.swift
//  logic-core
//

import Foundation

#if DEBUG
enum AppConstants {
  enum LaunchArguments {
    static let uiTesting = "--ui-testing"
  }
  enum LaunchEnvironment {
    static let uiTestWebURL = "UI_TEST_WEB_URL"
  }
}
#endif
public enum AppEnvironment {
  public static var isUITesting: Bool {
    #if DEBUG
    return CommandLine.arguments.contains(AppConstants.LaunchArguments.uiTesting)
    #else
    return false
    #endif
  }

  /// Page loaded by the UI-testing deep-link sheet (`deeplinkTriggerButton`).
  /// XCUITests can point it at a local Ambor instance through the `UI_TEST_WEB_URL`
  /// launch environment variable; otherwise it is the public playground, so the
  /// existing playground tests keep working. Only honoured in UI-testing mode.
  public static var uiTestWebURL: URL? {
    #if DEBUG
    let playground = URL(string: "https://playground.eudi-wallet.org/")
    guard isUITesting,
          let raw = ProcessInfo.processInfo.environment[AppConstants.LaunchEnvironment.uiTestWebURL],
          let url = URL(string: raw),
          let scheme = url.scheme?.lowercased(),
          ["http", "https"].contains(scheme) else {
      return playground
    }
    return url
    #else
    return nil
    #endif
  }

  private static var environmentLanguageSuffix: String {
    guard let languageCode = Bundle.assetsBundle.preferredLocalizations.first?.components(separatedBy: "-").first else {
      return "EN"
    }
    return languageCode.uppercased()
  }

  private static func localizedLink(_ key: String) -> URL? {
    let localized = "\(key)_\(environmentLanguageSuffix)".optionalValueFromBundle
    return URL(string: localized ?? "\(key)_EN".valueFromBundle)
  }

  public static var burgeramtServiceLink: URL? {
    URL(string: "BURGERAMT_SERVICE_LINK".valueFromBundle)
  }

  public static var ausweisAppStoreLink: URL? {
    URL(string: "AUSWEISAPP_STORE_LINK".valueFromBundle)
  }

  public static var privacyPolicyLink: URL? {
    localizedLink("PRIVACY_POLICY_LINK")
  }

  public static var pidPrivacyPolicyLink: URL? {
    localizedLink("PID_PRIVACY_POLICY_LINK")
  }

  public static var faqLink: URL? {
    localizedLink("FAQ_LINK")
  }

  public static var firstStepsLink: URL? {
    localizedLink("FIRST_STEPS_LINK")
  }

  public static var faqSetupLink: URL? {
    localizedLink("FAQ_SETUP_LINK")
  }

  public static var faqDeviceLossLink: URL? {
    localizedLink("FAQ_DEVICE_LOSS_LINK")
  }

  public static var faqDataProtectionLink: URL? {
    localizedLink("FAQ_DATA_PROTECTION_LINK")
  }

  public static var faqTroubleshootingLink: URL? {
    localizedLink("FAQ_TROUBLESHOOTING_LINK")
  }

  public static var aboutLink: URL? {
    localizedLink("ABOUT_LINK")
  }

  public static var accessibilityStatementLink: URL? {
    localizedLink("ACCESSIBILITY_STATEMENT_LINK")
  }

  public static var reportBarrierFormLink: URL? {
    localizedLink("REPORT_BARRIER_FORM_LINK")
  }

  public static var termsAndConditionsLink: URL? {
    return localizedLink("TERMS_AND_CONDITIONS_LINK")
  }

  public static var imprintLink: URL? {
    localizedLink("IMPRINT_LINK")
  }

  public static var credentialCatalogueLink: URL? {
    if Locale.current.language.languageCode?.identifier == "de" {
      return URL(string: "https://eudi-hub.gov.de/de/credentials/nachweisuebersicht?showNavigation=false")
    }
    return URL(string: "https://eudi-hub.gov.de/en/credentials/credential-overview?showNavigation=false")
  }

  public static let ausweisSdkSimulatorIdentifier = "Simulator"

  public static var reportIssueUrl: URL? {
    URL(string: "REPORT_ISSUE_URL".valueFromBundle)
  }

  public static func supportFormLink(traceId: String) -> URL? {
    // Language-specific form, EN as fallback; button stays hidden when neither is configured
    let link = "SUPPORT_FORM_LINK_\(environmentLanguageSuffix)".optionalValueFromBundle
      ?? "SUPPORT_FORM_LINK_EN".optionalValueFromBundle
    return supportFormLink(from: link, traceId: traceId)
  }

  static func supportFormLink(from link: String?, traceId: String) -> URL? {
    guard let link,
          var components = URLComponents(string: link),
          ["http", "https"].contains(components.scheme?.lowercased() ?? "") else {
      return nil
    }
    let queryItems = components.queryItems ?? []
    components.queryItems = queryItems + [URLQueryItem(name: "trace_id", value: traceId)]
    return components.url
  }
}
