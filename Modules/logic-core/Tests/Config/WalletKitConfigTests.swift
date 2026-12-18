//
//  WalletKitConfigTests.swift
//  WalletKitConfigTests
//
//  Created by Tamas Dancsi  on 05.05.26.
//

import XCTest
import Cuckoo
import OpenID4VCI
import MdocSecurity18013
@testable import EudiWalletKit
import enum OpenID4VP.ErrorDispatchPolicy
import logic_business
@testable import logic_core

final class WalletKitConfigTests: XCTestCase {

  func testPIDIssuerName_WhenConfigLogicHasIssuerName_ThenReturnsIssuerName() {
    let configLogic = MockConfigLogic()
    stub(configLogic) { mock in
      when(mock.vciIssuerName.get).thenReturn("PID issuer")
    }
    let sut = makeSUT(configLogic: configLogic)

    XCTAssertEqual(sut.pidIssuerName, "PID issuer")
  }

  func testDocumentStorageServiceName_WhenRequested_ThenReturnsDocumentStorageSuffix() {
    let sut = makeSUT()

    XCTAssertTrue(sut.documentStorageServiceName.hasSuffix(".eudi.document.storage"))
  }

  func testGetBundleValue_WhenBundleKeyExists_ThenReturnsBundleValue() {
    let sut = makeSUT()

    XCTAssertEqual(
      sut.getBundleValue(key: "CFBundleShortVersionString"),
      "CFBundleShortVersionString".valueFromBundle
    )
  }

  func testDocumentCategories_WhenRequested_ThenGroupsPIDDocumentsUnderGovernment() {
    let categories = makeSUT().documentsCategories

    XCTAssertEqual(categories.keys.first, .Government)
    XCTAssertTrue(categories[.Government]?.contains(.mDocPid) == true)
    XCTAssertTrue(categories[.Government]?.contains(.sdJwtPid) == true)
  }

  func testDocumentIssuanceConfig_WhenRequested_ThenUsesOneTimeRulesForPIDDocuments() {
    let config = makeSUT().documentIssuanceConfig

    XCTAssertEqual(config.rule(for: .mDocPid).numberOfCredentials, 5)
    XCTAssertEqual(config.rule(for: .sdJwtPid).numberOfCredentials, 5)
    XCTAssertEqual(config.rule(for: nil).numberOfCredentials, 1)
  }

  func testVciConfig_WhenBuilt_ThenUsesTheApprovedResponseEncryptionAllowlist() throws {
    let configLogic = MockConfigLogic()
    stub(configLogic) { mock in
      when(mock.vciIssuerURL.get).thenReturn("https://issuer.example.com")
    }
    let config = try XCTUnwrap(makeSUT(configLogic: configLogic).vciConfig?["issuer.example.com"])
    let encryption = config.encryptionSupportConfig

    XCTAssertNil(encryption.rsaConfig)
    XCTAssertEqual(encryption.ecConfig?.ecKeyCurve, .P256)
    XCTAssertEqual(encryption.supportedEncryptionAlgorithms.map(\.name), Self.approvedAlgorithms)
    XCTAssertEqual(encryption.supportedEncryptionMethods.map(\.name), Self.approvedMethods)
  }

  func testVciConfig_WhenBuilt_ThenUsesNonEphemeralWebAuthenticationHandler() throws {
    let configLogic = MockConfigLogic()
    stub(configLogic) { mock in
      when(mock.vciIssuerURL.get).thenReturn("https://issuer.example.com")
    }
    let config = try XCTUnwrap(makeSUT(configLogic: configLogic).vciConfig?["issuer.example.com"])

    XCTAssertTrue(config.authorizationFlowHandler is WebAuthenticationFlowHandler)
  }

  func testVciConfig_WhenBuilt_ThenValidatesIssuerRegistrationCertificate() throws {
    let configLogic = MockConfigLogic()
    stub(configLogic) { mock in
      when(mock.vciIssuerURL.get).thenReturn("https://issuer.example.com")
    }
    let config = try XCTUnwrap(makeSUT(configLogic: configLogic).vciConfig?["issuer.example.com"])

    XCTAssertTrue(config.validateRegistrationCertificate)
  }

  func testResponseEncryptionConfig_WhenRequested_ThenDefersEncryptionRequirementToIssuerMetadata() {
    XCTAssertEqual(WalletKitConfigImpl.responseEncryptionConfig.credentialResponseEncryptionPolicy, .supported)
  }

  func testResponseEncryptionConfig_WhenRequested_ThenExcludesWeakJWEPrimitives() {
    let encryption = WalletKitConfigImpl.responseEncryptionConfig
    let algorithms = encryption.supportedEncryptionAlgorithms.map(\.name)
    let methods = encryption.supportedEncryptionMethods.map(\.name)

    let weakAlgorithms: [JWEAlgorithm.AlgorithmType] = [.RSA1_5, .RSA_OAEP, .RSA_OAEP_256, .A128KW, .DIR, .ECDH_ES_A128KW]
    let weakMethods: [JOSEEncryptionMethod.EncryptionMethodType] = [.A128CBC_HS256, .A192CBC_HS384, .A256CBC_HS512]

    for weak in weakAlgorithms.map(\.rawValue) {
      XCTAssertFalse(algorithms.contains(weak), "\(weak) must not be allowed")
    }
    for weak in weakMethods.map(\.rawValue) {
      XCTAssertFalse(methods.contains(weak), "\(weak) must not be allowed")
    }
  }

  func testResponseEncryptionAllowlist_WhenCheckedAgainstOpenID4VCI_ThenIsStillSupported() {
    let supportedAlgorithms = EcConfig.platformSupportedAlgorithms.map(\.name)
    let supportedMethods = EncryptionSupportConfig.platformSupportedEncryptionMethods.map(\.name)

    XCTAssertTrue(Set(Self.approvedAlgorithms).isSubset(of: supportedAlgorithms))
    XCTAssertTrue(Set(Self.approvedMethods).isSubset(of: supportedMethods))
  }

  func testTrustConfiguration_WhenBuilt_ThenEnforcesStatusListTokenTrust() {
    XCTAssertEqual(makeSUT().trustConfiguration.statusTrustPolicy, .enforce)
  }

  func testTrustConfiguration_WhenBuilt_ThenEnforcesRegistrationCertificateTrustForPresentationAndIssuance() {
    let trustConfiguration = makeSUT().trustConfiguration

    XCTAssertEqual(trustConfiguration.wrprcVpTrustPolicy, .enforce)
    XCTAssertEqual(trustConfiguration.wrprcVciTrustPolicy, .enforce)
  }

  func testTrustConfiguration_WhenBuilt_ThenEnforcesReaderCertificateTrust() {
    XCTAssertEqual(makeSUT().trustConfiguration.readerTrustPolicy, .enforce)
  }

  func testTrustConfiguration_WhenBuilt_ThenEnforcesIssuerTrustForEveryPIDType() {
    let trustConfiguration = makeSUT().trustConfiguration

    for docType in ["eu.europa.ec.eudi.pid.1", "urn:eudi:pid:1", "urn:eudi:pid:de:1"] {
      XCTAssertEqual(trustConfiguration.policy(for: docType), .enforce, docType)
    }
  }

  func testTrustConfiguration_WhenBuilt_ThenOnlyWarnsOnUntrustedSignersOfOtherCredentials() {
    let trustConfiguration = makeSUT().trustConfiguration

    XCTAssertEqual(trustConfiguration.defaultPolicy, .warning)
    for docType in ["org.iso.18013.5.1.mDL", "eu.europa.ec.eudi.iban.1", "urn:eudi:ehic:1"] {
      XCTAssertEqual(trustConfiguration.policy(for: docType), .warning, docType)
    }
  }

  func testIssuerTrust_WhenNoPIDAnchorIsBundled_ThenRejectsEveryPIDChain() async throws {
    let trustConfiguration = WalletKitConfigImpl.makeTrustConfiguration(
      anchorsPerContext: Self.anchors(access: [Self.testCA], registration: [Self.testCA]),
      pidAnchors: []
    )
    for docType in WalletKitConfigImpl.pidDocTypes {
      let (trusted, _) = await trustConfiguration.issuerTrustManager(for: docType).validateCertTrustPath(chain: [Self.testLeaf])
      XCTAssertFalse(trusted, "\(docType) must not be trusted without a PID Provider CA")
      XCTAssertEqual(trustConfiguration.policy(for: docType), .enforce, docType)
    }
  }

  // The test leaf has no CRL distribution point, so `.crlOnly` stops a matched chain at the revocation step.
  // Reaching that step shows the bundled CA anchored the chain; the PID check must not get there.
  func testIssuerTrust_WhenAChainIsAnchoredInABundledCA_ThenOnlyTheReaderContextEvaluatesItAgainstThatCA() async throws {
    let trustConfiguration = WalletKitConfigImpl.makeTrustConfiguration(
      anchorsPerContext: Self.anchors(access: [Self.testCA], registration: [Self.testCA]),
      pidAnchors: []
    )
    let issuerTrust = trustConfiguration.issuerTrustManager(for: DocumentTypeIdentifier.mDocPid.rawValue)

    let (_, readerReason) = await trustConfiguration.accessTrustManager.validateCertTrustPath(chain: [Self.testLeaf])
    let (trustedAsPID, pidReason) = await issuerTrust.validateCertTrustPath(chain: [Self.testLeaf])

    XCTAssertTrue(readerReason?.contains("Revocation check failed") == true, readerReason ?? "")
    XCTAssertFalse(trustedAsPID)
    XCTAssertFalse(pidReason?.contains("Revocation check failed") == true, pidReason ?? "")
  }

  // The CRL fixture leaf has no QCStatement, so it is trusted only because the PID check does not need the PID QCType.
  func testIssuerTrust_WhenAPIDChainIsNotRevoked_ThenItIsTrustedWithoutQCType() async throws {
    let fetchedURLs = URLRecorder()
    let trustConfiguration = try makeCRLCheckedPIDTrust(fetchedURLs)
    let leaf = try crlFixture("crl-test-valid-leaf")

    for docType in WalletKitConfigImpl.pidDocTypes {
      let (trusted, reason) = await trustConfiguration.issuerTrustManager(for: docType).validateCertTrustPath(chain: [leaf])
      XCTAssertTrue(trusted, "\(docType): \(reason ?? "")")
    }
    XCTAssertEqual(fetchedURLs.urls.first, URL(string: "https://crl.example.test/ca.crl"))
  }

  func testIssuerTrust_WhenAPIDChainIsRevoked_ThenItIsRejected() async throws {
    let issuerTrust = try makeCRLCheckedPIDTrust().issuerTrustManager(for: DocumentTypeIdentifier.sdJwtPid.rawValue)

    let (trusted, reason) = await issuerTrust.validateCertTrustPath(chain: [try crlFixture("crl-test-revoked-leaf")])

    XCTAssertFalse(trusted)
    XCTAssertTrue(reason?.contains("revoked") == true, reason ?? "")
  }

  func testIssuerTrust_WhenAPIDSignerHasNoCRLDistributionPoint_ThenItIsRejected() async throws {
    let trustConfiguration = WalletKitConfigImpl.makeTrustConfiguration(
      anchorsPerContext: Self.anchors(),
      pidAnchors: [Self.testCA]
    )
    let issuerTrust = trustConfiguration.issuerTrustManager(for: DocumentTypeIdentifier.mDocPid.rawValue)

    let (trusted, reason) = await issuerTrust.validateCertTrustPath(chain: [Self.testLeaf])

    XCTAssertFalse(trusted)
    XCTAssertTrue(reason?.contains("Revocation check failed") == true, reason ?? "")
  }

  func testAppTransportSecurity_WhenBuilt_ThenAllowsHttpOnlyForThePIDCRLHosts() throws {
    let plistURL = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
      .deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("Wallet/Wallet.plist")
    let plist = try XCTUnwrap(NSDictionary(contentsOf: plistURL) as? [String: Any])
    let ats = try XCTUnwrap(plist["NSAppTransportSecurity"] as? [String: Any])
    let domains = try XCTUnwrap(ats["NSExceptionDomains"] as? [String: [String: Bool]])

    XCTAssertNil(ats["NSAllowsArbitraryLoads"])
    XCTAssertEqual(Set(domains.keys), ["crl.d-trust.net", "crl.pid-provider.bundesdruckerei.de"])
    for (host, exception) in domains {
      XCTAssertEqual(exception, ["NSExceptionAllowsInsecureHTTPLoads": true, "NSIncludesSubdomains": false], host)
    }
  }

  private func crlFixture(_ name: String, _ ext: String = "der") throws -> Data {
    try Data(contentsOf: XCTUnwrap(Bundle.module.url(forResource: name, withExtension: ext)))
  }

  private func makeCRLCheckedPIDTrust(_ fetchedURLs: URLRecorder = URLRecorder()) throws -> TrustConfiguration {
    let crl = try crlFixture("crl-test-ca", "crl")
    let thisUpdate = try CertificateRevocationList(der: Array(crl)).thisUpdate
    return WalletKitConfigImpl.makeTrustConfiguration(
      anchorsPerContext: Self.anchors(),
      pidAnchors: [try crlFixture("crl-test-ca")],
      crlChecker: CRLRevocationChecker(
        fetch: { url in
          fetchedURLs.append(url)
          return crl
        },
        now: { thisUpdate.addingTimeInterval(60) }
      )
    )
  }

  func testIssuerTrust_WhenACredentialIsNotAPID_ThenItIsNotCheckedAgainstThePIDCA() async throws {
    let trustConfiguration = WalletKitConfigImpl.makeTrustConfiguration(
      anchorsPerContext: Self.anchors(),
      pidAnchors: [Self.testCA]
    )
    let issuerTrust = trustConfiguration.issuerTrustManager(for: "org.iso.18013.5.1.mDL")

    let (trusted, reason) = await issuerTrust.validateCertTrustPath(chain: [Self.testLeaf])

    XCTAssertFalse(trusted, reason ?? "")
  }

  func testAnchorsPerContext_WhenBuilt_ThenAccessAnchorsOnlyWRPAC() {
    let anchors = Self.anchors(access: [Self.accessCA], registration: [Self.registrationCA])

    XCTAssertEqual(anchors[.wrpac], [Self.accessCA])
    for context in EtsiContextType.allCases where context != .wrpac {
      XCTAssertFalse(anchors[context]?.contains(Self.accessCA) == true, "\(context) must not trust access CAs")
    }
  }

  func testAnchorsPerContext_WhenBuilt_ThenRegistrationAnchorsWRPRCAndItsStatus() {
    let anchors = Self.anchors(access: [Self.accessCA], registration: [Self.registrationCA])

    XCTAssertEqual(anchors[.wrprc], [Self.registrationCA])
    XCTAssertEqual(anchors[.wrprcStatus], [Self.registrationCA])
    for context in EtsiContextType.allCases where ![EtsiContextType.wrprc, .wrprcStatus].contains(context) {
      XCTAssertFalse(anchors[context]?.contains(Self.registrationCA) == true, "\(context) must not trust registration CAs")
    }
  }

  func testAnchorsPerContext_WhenBuilt_ThenLeavesOtherContextsUnconfigured() {
    let anchors = Self.anchors(access: [Self.accessCA], registration: [Self.registrationCA])

    XCTAssertEqual(Set(anchors.keys), [.wrpac, .wrprc, .wrprcStatus])
  }

  func testAnchorsPerContext_WhenFoldersAreEmpty_ThenReaderContextsStayConfiguredWithNoAnchors() {
    let anchors = Self.anchors()

    for context in [EtsiContextType.wrpac, .wrprc, .wrprcStatus] {
      XCTAssertEqual(anchors[context], [], "\(context)")
    }
  }

  func testCertificateLoaders_WhenBundleHasPurposeFolders_ThenEachLoadsOnlyItsOwnFolder() throws {
    let bundle = try makeCertificatesBundle(files: [
      "Wallet/Certificates/access/access-ca.der": Self.accessCA,
      "Wallet/Certificates/registration/registration-ca.der": Self.registrationCA,
      "Wallet/Certificates/pid/pid-ca.der": Self.pidCA,
      "Wallet/Certificates/Pinning/pin.der": Self.pinningCertificate,
      "Wallet/Certificates/flattened.der": Self.strayCertificate
    ])

    XCTAssertEqual(WalletKitConfigImpl.accessCertificates(in: bundle), [Self.accessCA])
    XCTAssertEqual(WalletKitConfigImpl.registrationCertificates(in: bundle), [Self.registrationCA])
    XCTAssertEqual(WalletKitConfigImpl.pidCertificates(in: bundle), [Self.pidCA])
  }

  func testCertificateLoaders_WhenBundleHasNoPurposeFolders_ThenReturnEmpty() throws {
    let bundle = try makeCertificatesBundle(files: [
      "Wallet/Certificates/flattened.der": Self.strayCertificate
    ])

    XCTAssertEqual(WalletKitConfigImpl.accessCertificates(in: bundle), [])
    XCTAssertEqual(WalletKitConfigImpl.registrationCertificates(in: bundle), [])
    XCTAssertEqual(WalletKitConfigImpl.pidCertificates(in: bundle), [])
  }

  func testTrustConfiguration_WhenReadRepeatedly_ThenReturnsTheSameStoredInstance() throws {
    let sut = makeSUT()

    let first = try XCTUnwrap(Self.statusCacheScope(of: sut.trustConfiguration))
    let second = try XCTUnwrap(Self.statusCacheScope(of: sut.trustConfiguration))

    XCTAssertEqual(first, second)
  }

  func testErrorDispatchPolicy_WhenDevOrSandbox_ThenDispatchesToAllClients() {
    XCTAssertEqual(WalletKitConfigImpl.errorDispatchPolicy(for: .DEV), .allClients)
    XCTAssertEqual(WalletKitConfigImpl.errorDispatchPolicy(for: .SANDBOX), .allClients)
  }

  func testErrorDispatchPolicy_WhenStagingOrProd_ThenDispatchesOnlyToAuthenticatedClients() {
    XCTAssertEqual(WalletKitConfigImpl.errorDispatchPolicy(for: .STAGING), .onlyAuthenticatedClients)
    XCTAssertEqual(WalletKitConfigImpl.errorDispatchPolicy(for: .PROD), .onlyAuthenticatedClients)
  }

  private static let approvedAlgorithms = ["ECDH-ES"]
  private static let approvedMethods = ["A256GCM", "A128GCM"]

  private static let accessCA = Data("access-ca".utf8)
  private static let registrationCA = Data("registration-ca".utf8)
  private static let pidCA = Data("pid-ca".utf8)
  private static let pinningCertificate = Data("pinning".utf8)
  private static let strayCertificate = Data("stray".utf8)

  // Throwaway P-256 CA ("Test Access CA") and a leaf it signed ("Test PID Signer"), valid until 2036.
  private static let testCA = Data(base64Encoded: [
    "MIIBmjCCAUCgAwIBAgIUGyss41s8Oyoue2dmM//4WibQJGowCgYIKoZIzj0EAwIwGTEXMBUGA1UEAwwOVGVzdCBBY2Nlc3MgQ0EwHhcNMjYxMjAxMTA0NzQ5WhcNMzYxMTI4MTA0NzQ5WjAZMRcwFQYDVQQDDA5UZXN0IEFjY2VzcyBDQTBZMBMGByqGSM49AgEGCCqG",
    "SM49AwEHA0IABAGoIeoST5am9+ULW1RAyTVRNNsL6YvYAnGQZAnMSPJmX4I3mZ7xAGHvKJSh73oY0kmCYCHStEfKi6ne77vOtj+jZjBkMB0GA1UdDgQWBBSYtdvrxhi73McsK3YQArCvjfFz0zAfBgNVHSMEGDAWgBSYtdvrxhi73McsK3YQArCvjfFz0zASBgNVHRMB",
    "Af8ECDAGAQH/AgEAMA4GA1UdDwEB/wQEAwIBBjAKBggqhkjOPQQDAgNIADBFAiAMNMqJXq7Y4zFcz44gltdGPpbWKaOsT+utMvzjrt419AIhAPB6zbtL7Km+n1K4OsUoxeyr/BbCLzCRtN5LL18PR8BD"
  ].joined())!
  private static let testLeaf = Data(base64Encoded: [
    "MIIBlTCCATugAwIBAgIUDE0am7IwaeTo2zXZPHZn6Fb4UNcwCgYIKoZIzj0EAwIwGTEXMBUGA1UEAwwOVGVzdCBBY2Nlc3MgQ0EwHhcNMjYxMjAxMTA0NzQ5WhcNMzYxMDA5MTA0NzQ5WjAaMRgwFgYDVQQDDA9UZXN0IFBJRCBTaWduZXIwWTATBgcqhkjOPQIBBggq",
    "hkjOPQMBBwNCAARZFKLeGm9XcOoxUN4/lv4vkwMBm908tjkyz9XFRu0pv3ZPeHMD0tDmRFf6Pc7UwTOOGF8L7Qb5T70fZkJdIE31o2AwXjAMBgNVHRMBAf8EAjAAMA4GA1UdDwEB/wQEAwIHgDAdBgNVHQ4EFgQUE9srs4B5Zr9ECfoSNZ3bDBPCm50wHwYDVR0jBBgw",
    "FoAUmLXb68YYu9zHLCt2EAKwr43xc9MwCgYIKoZIzj0EAwIDSAAwRQIhAOrlpAF2mOEcs7Wgba/rDFxK/PoypWsnQNgAvs6gWb8+AiAW2seSwNt9eAqrGQ6IfLHKO7wFYFvgCBmKFwrEY0fqLw=="
  ].joined())!

  private static func anchors(access: [Data] = [], registration: [Data] = []) -> [EtsiContextType: [Data]] {
    WalletKitConfigImpl.anchorsPerContext(access: access, registration: registration)
  }

  // `statusCacheScope` is a UUID the kit creates with each TrustConfiguration and uses to scope its status cache.
  private static func statusCacheScope(of trustConfiguration: TrustConfiguration) -> UUID? {
    Mirror(reflecting: trustConfiguration).descendant("statusCacheScope") as? UUID
  }

  private func makeCertificatesBundle(files: [String: Data]) throws -> Bundle {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    addTeardownBlock { try? FileManager.default.removeItem(at: root) }
    for (path, data) in files {
      let url = root.appendingPathComponent(path)
      try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
      try data.write(to: url)
    }
    return try XCTUnwrap(Bundle(url: root))
  }

  private func makeSUT(
    configLogic: MockConfigLogic = MockConfigLogic(),
    certificatesBundle: Bundle = .main
  ) -> WalletKitConfigImpl {
    WalletKitConfigImpl(
      configLogic: configLogic,
      walletKitAttestationProvider: WalletAttestationProviderImpl(
        wiaIssuanceService: MockWIAIssuanceService(),
        secureEnclaveController: MockSecureEnclaveController()
      ),
      vciRedirectURI: "eudi-openid4ci://authorize",
      certificatesBundle: certificatesBundle
    )
  }
}

private final class URLRecorder: @unchecked Sendable {
  private let lock = NSLock()
  private var recorded: [URL] = []

  var urls: [URL] { lock.withLock { recorded } }

  func append(_ url: URL) {
    lock.withLock { recorded.append(url) }
  }
}
