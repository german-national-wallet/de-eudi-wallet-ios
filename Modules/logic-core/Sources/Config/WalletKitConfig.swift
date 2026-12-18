/*
 * Copyright (c) 2023 European Commission
 *
 * Licensed under the EUPL, Version 1.2 or - as soon they will be approved by the European
 * Commission - subsequent versions of the EUPL (the "Licence"); You may not use this work
 * except in compliance with the Licence.
 *
 * You may obtain a copy of the Licence at:
 * https://joinup.ec.europa.eu/software/page/eupl
 *
 * Unless required by applicable law or agreed to in writing, software distributed under
 * the Licence is distributed on an "AS IS" basis, WITHOUT WARRANTIES OR CONDITIONS OF
 * ANY KIND, either express or implied. See the Licence for the specific language
 * governing permissions and limitations under the Licence.
 */
import Foundation
import logic_business
import EudiWalletKit
import EudiEtsi1196x2
import MdocSecurity18013
import OpenID4VCI
import enum OpenID4VP.ErrorDispatchPolicy

protocol WalletKitConfig: Sendable {

  /**
   * VCI Configuration
   */
  var issuersConfig: [String: VciConfig] { get }

  /**
   * VCI Configuration
   */
  var vciConfig: [String: OpenId4VciConfiguration]? { get }

  /**
   * VP Configuration
   */
  var vpConfig: OpenId4VpConfiguration { get }

  /**
   * Trust configuration: bundled trust anchors per verification context,
   * doc-type mappings and trust policies used for reader / issuer validation.
   */
  var trustConfiguration: TrustConfiguration { get }

  /**
   * User authentication required accessing core's secure storage
   */
  var userAuthenticationRequired: Bool { get }

  /**
   * Service name for documents key chain storage
   */
  var documentStorageServiceName: String { get }

  /**
   * The name of the file to be created to store logs
   */
  var logFileName: String? { get }
    
 /**
  * Document categories
  */
  var documentsCategories: DocumentCategories { get }

  /**
   * Configuration for document issuance, including default rules and specific overrides.
   */
  var documentIssuanceConfig: DocumentIssuanceConfig { get }

  var pidIssuerName: String { get }

  var batchRefreshThreshold: Int { get }
}

struct WalletKitConfigImpl: WalletKitConfig {
  let configLogic: ConfigLogic
  let walletKitAttestationProvider: WalletAttestationsProvider
  let vciRedirectURI: String
  // Stored so the status-list cache is created once, not on every access.
  let trustConfiguration: TrustConfiguration

  init(
    configLogic: ConfigLogic,
    walletKitAttestationProvider: WalletAttestationsProvider,
    vciRedirectURI: String = "VCI_REDIRECT_URI".valueFromBundle,
    certificatesBundle: Bundle = .main,
    logger: Logging? = nil
  ) {
    self.configLogic = configLogic
    self.walletKitAttestationProvider = walletKitAttestationProvider
    self.vciRedirectURI = vciRedirectURI
    self.trustConfiguration = Self.makeTrustConfiguration(
      anchorsPerContext: Self.anchorsPerContext(
        access: Self.accessCertificates(in: certificatesBundle, logger: logger),
        registration: Self.registrationCertificates(in: certificatesBundle, logger: logger)
      ),
      pidAnchors: Self.pidCertificates(in: certificatesBundle, logger: logger)
    )
  }

  var userAuthenticationRequired: Bool {
    getBundleValue(key: "CORE_USER_AUTH").toBool()
  }

  var pidIssuerName: String {
    configLogic.vciIssuerName ?? ""
  }

  var issuersConfig: [String: VciConfig] {
    (vciConfig ?? [:]).mapValues { config in
      VciConfig(config: config, order: 0)
    }
  }

  var vciConfig: [String: OpenId4VciConfiguration]? {
    let openId4VciConfigurations: [OpenId4VciConfiguration] = [
      .init(
        credentialIssuerURL: configLogic.vciIssuerURL.map(\.trimmingTrailingSlash),
        clientId: getBundleNullableValue(key: "VCI_CLIENT_ID"),
        keyAttestationsConfig: .init(walletAttestationsProvider: walletKitAttestationProvider),
        authFlowRedirectionURI: URL(string: vciRedirectURI)!,
        authResponseIssChecking: .ifSupported,
        allowPlainJwtProof: true,
        requireDpop: true,
        issuerMetadataPolicy: trustConfiguration.issuerMetadataPolicy,
        validateRegistrationCertificate: true,
        encryptionSupportConfig: Self.responseEncryptionConfig,
        authorizationFlowHandler: WebAuthenticationFlowHandler()
      )
    ]
    return openId4VciConfigurations.reduce(
      into: [String: OpenId4VciConfiguration]()
    ) { dict, config in
      guard
        let issuer = config.credentialIssuerURL,
        let url = URL(string: issuer),
        let host = url.host
      else {
        return
      }
      dict[host] = config
    }
  }

  // HAIP: ECDH-ES on P-256 for alg, A256GCM or A128GCM for enc (the issuer's order picks between them). RSA is disabled.
  // Unregistered issuers get a copy of this configuration and inherit the setting.
  static let responseEncryptionAlgorithms: [JWEAlgorithm] = [JWEAlgorithm(.ECDH_ES)]
  static let responseEncryptionMethods: [JOSEEncryptionMethod] = [JOSEEncryptionMethod(.A256GCM), JOSEEncryptionMethod(.A128GCM)]

  static let responseEncryptionConfig = EncryptionSupportConfig(
    credentialResponseEncryptionPolicy: .supported,
    ecConfig: EcConfig(ecKeyCurve: .P256, supportedJWEAlgorithms: responseEncryptionAlgorithms),
    rsaConfig: nil,
    supportedEncryptionMethods: responseEncryptionMethods
  )

  var vpConfig: OpenId4VpConfiguration {
    .init(
      clientIdSchemes: [.x509SanDns, .x509Hash],
      preferredResponseMode: .directPostJWT,
      validateRegistrationCertificate: true,
      errorDispatchPolicy: Self.errorDispatchPolicy(for: AppBuildVariant.current)
    )
  }

  static func errorDispatchPolicy(for variant: AppBuildVariant) -> ErrorDispatchPolicy {
    switch variant {
    case .DEV, .SANDBOX: .allClients
    case .STAGING, .PROD: .onlyAuthenticatedClients
    }
  }

  static let crlChecker = CRLRevocationChecker()

  static let accessCertificatesDirectory = "Wallet/Certificates/access"
  static let registrationCertificatesDirectory = "Wallet/Certificates/registration"
  static let pidCertificatesDirectory = "Wallet/Certificates/pid"

  static func accessCertificates(in bundle: Bundle, logger: Logging? = nil) -> [Data] {
    certificates(in: bundle, subdirectory: accessCertificatesDirectory, logger: logger)
  }

  static func registrationCertificates(in bundle: Bundle, logger: Logging? = nil) -> [Data] {
    certificates(in: bundle, subdirectory: registrationCertificatesDirectory, logger: logger)
  }

  static func pidCertificates(in bundle: Bundle, logger: Logging? = nil) -> [Data] {
    certificates(in: bundle, subdirectory: pidCertificatesDirectory, logger: logger)
  }

  private static func certificates(in bundle: Bundle, subdirectory: String, logger: Logging?) -> [Data] {
    (bundle.urls(forResourcesWithExtension: "der", subdirectory: subdirectory) ?? [])
      .sorted { $0.lastPathComponent < $1.lastPathComponent }
      .compactMap { url in
        guard let data = try? Data(contentsOf: url) else {
          logger?.e("trust: could not read anchor \(subdirectory)/\(url.lastPathComponent), skipping it")
          return nil
        }
        return data
      }
  }

  // The three reader contexts are always present, so an empty folder fails closed.
  static func anchorsPerContext(access: [Data], registration: [Data]) -> [EtsiContextType: [Data]] {
    [
      .wrpac: access,
      .wrprc: registration,
      .wrprcStatus: registration
    ]
  }

  // A superset of `DocumentTypeIdentifier.isPID`, as on Android: `urn:eudi:pid:1` is checked too, which only checks more.
  static let pidDocTypes: Set<String> = [
    DocumentTypeIdentifier.mDocPid.rawValue,
    "urn:eudi:pid:1",
    DocumentTypeIdentifier.sdJwtPid.rawValue
  ]

  // A PID chain must lead to a bundled PID Provider CA, be unexpired and pass the CRL check of its distribution
  // points (unlike Android, which skips revocation). Bundled anchors get no ETSI end-entity profile, so the PID
  // QCType is not required. The PID CRLs are served over HTTP, see the CRL hosts in NSAppTransportSecurity.
  static func makeTrustConfiguration(
    anchorsPerContext: [EtsiContextType: [Data]],
    pidAnchors: [Data],
    crlChecker: CRLRevocationChecker = WalletKitConfigImpl.crlChecker
  ) -> TrustConfiguration {
    TrustConfiguration(
      trustSource: .staticList(
        StaticListTrustSource(
          anchorsPerContext: anchorsPerContext,
          // No issued-document classification here, so issuer chains are never checked against the bundled reader CAs.
          contextTypeMappings: [:],
          revocationPolicy: .crlOnly,
          crlChecker: crlChecker
        )
      ),
      fallbackTrustSource: .staticList(
        StaticListTrustSource(
          anchorsPerContext: [.pid: pidAnchors],
          contextTypeMappings: EtsiContextTypeMappings(uniqueKeysWithValues: pidDocTypes.map { ($0, .pid) }),
          revocationPolicy: .crlOnly,
          crlChecker: crlChecker
        )
      ),
      defaultPolicy: .warning,
      docTypePolicies: Dictionary(uniqueKeysWithValues: pidDocTypes.map { ($0, .enforce) }),
      // Applies to credential offers, including EAA issuers; the PID issuer reuses `issuerMetadataPolicy` in `vciConfig`
      requireSignedMetadata: true,
      statusTrustPolicy: .enforce,
      readerTrustPolicy: .enforce,
      wrprcVpTrustPolicy: .enforce,
      wrprcVciTrustPolicy: .enforce
    )
  }

  var documentStorageServiceName: String {
    guard let identifier = Bundle.main.bundleIdentifier else {
      return "eudi.document.storage"
    }
    return "\(identifier).eudi.document.storage"
  }

  var logFileName: String? {
    [.DEV, .SANDBOX].contains(AppBuildVariant.current) ? "eudi-ios-wallet-logs.txt" : nil
  }

  var documentsCategories: DocumentCategories {
    [
      .Government: [
        .mDocPid,
        .sdJwtPid,
        .mDocPseudonym,
        .other(formatType: "org.iso.18013.5.1.mDL"),
        .other(formatType: "eu.europa.ec.eudi.tax.1"),
        .other(formatType: "eu.europa.ec.eudi.pseudonym.age_over_18.deferred_endpoint")
      ],
      .Travel: [
        .other(formatType: "org.iso.23220.2.photoid.1"),
        .other(formatType: "org.iso.18013.5.1.reservation")
      ],
      .Finance: [
        .other(formatType: "eu.europa.ec.eudi.iban.1")
      ],
      .Education: [],
      .Health: [
        .other(formatType: "eu.europa.ec.eudi.hiid.1"),
        .other(formatType: "eu.europa.ec.eudi.ehic.1")
      ],
      .SocialSecurity: [
        .other(formatType: "eu.europa.ec.eudi.samplepda1.1")
      ],
      .Retail: [
        .other(formatType: "eu.europa.ec.eudi.loyalty.1"),
        .other(formatType: "eu.europa.ec.eudi.msisdn.1")
      ],
      .Other: [
        .other(formatType: "eu.europa.ec.eudi.por.1")
      ]
    ]
  }

  var documentIssuanceConfig: DocumentIssuanceConfig {
    DocumentIssuanceConfig(
      defaultRule: DocumentIssuanceRule(
        policy: .rotateUse,
        numberOfCredentials: 1
      ),
      documentSpecificRules: [
        DocumentTypeIdentifier.mDocPid: DocumentIssuanceRule(
          policy: .oneTimeUse,
          numberOfCredentials: getBundleValue(key: "BATCH_COUNT").toInteger() ?? 5
        ),
        DocumentTypeIdentifier.sdJwtPid: DocumentIssuanceRule(
          policy: .oneTimeUse,
          numberOfCredentials: getBundleValue(key: "BATCH_COUNT").toInteger() ?? 5
        )
      ]
    )
  }

  var batchRefreshThreshold: Int {
    1
  }
}
