//
//  HTTPResponseSignatureVerifier.swift
//  logic-api
//

import CryptoKit
import Foundation
import Security
import SwiftASN1
import X509
import logic_business

public protocol HTTPResponseSignatureVerifier {
  /// Verifies the RFC 9421 response signature against the bundled trust anchors.
  func verify(
    _ response: NetworkResponse,
    label: String,
    method: String,
    path: String,
    authChallenge: String?
  ) throws
}

public protocol CertificateRevocationChecking {
  /// True only if a current CRL of `issuer` confirms that `certificate` is not revoked.
  func isNotRevoked(certificate: Data, issuer: Data) -> Bool
}

/// Policy OID of each service's response signing certificate in the MDVM PKI, by signature label.
public enum ResponseSigningPolicy {
  public static let test = [
    "mdvm-resp-sig": "1.3.6.1.4.1.66404.2.2.0.1.1.1.2",
    "rwsca-resp-sig": "1.3.6.1.4.1.66404.2.2.0.1.1.1.3",
    "wpb-resp-sig": "1.3.6.1.4.1.66404.2.2.0.1.1.1.4"
  ]
  public static let prod = [
    "mdvm-resp-sig": "1.3.6.1.4.1.66404.2.2.1.1.1.1.2",
    "rwsca-resp-sig": "1.3.6.1.4.1.66404.2.2.1.1.1.1.3",
    "wpb-resp-sig": "1.3.6.1.4.1.66404.2.2.1.1.1.1.4"
  ]
}

public struct HTTPResponseSignatureVerifierImpl: HTTPResponseSignatureVerifier {

  private enum Constants {
    static let algorithm = "ecdsa-p256-sha256"
    static let signatureCertChain = "Signature-Cert-Chain"
    static let clockTolerance: TimeInterval = 5 * 60
    static let trustAnchorSubdirectory = "Wallet/Certificates/ResponseSigning"
    static let trustAnchorFileExtension = "der"
    static let certificatePolicies: ASN1ObjectIdentifier = [2, 5, 29, 32]
  }

  private struct PolicyInformation: DERParseable {
    let identifier: ASN1ObjectIdentifier

    init(derEncoded node: ASN1Node) throws {
      identifier = try DER.sequence(node, identifier: .sequence) { nodes in
        let identifier = try ASN1ObjectIdentifier(derEncoded: &nodes)
        _ = nodes.next()
        return identifier
      }
    }
  }

  private struct VerificationFailure: Error {
    let reason: String
  }

  private struct AnyJSON: Decodable {
    init(from decoder: Decoder) throws {}
  }

  private struct SignatureParameters {
    let components: [String]
    let created: Int?
    let algorithm: String?
  }

  private let trustAnchors: [SecCertificate]
  private let revocationChecker: CertificateRevocationChecking?
  private let signingPolicies: [String: String]?
  private let logger: Logging?
  private let now: () -> Date

  public init(
    trustAnchors: [SecCertificate] = HTTPResponseSignatureVerifierImpl.bundledTrustAnchors(),
    revocationChecker: CertificateRevocationChecking?,
    signingPolicies: [String: String]?,
    logger: Logging? = nil,
    now: @escaping () -> Date = Date.init
  ) {
    self.trustAnchors = trustAnchors
    self.revocationChecker = revocationChecker
    self.signingPolicies = signingPolicies
    self.logger = logger
    self.now = now
  }

  public static func bundledTrustAnchors(bundle: Bundle = .main) -> [SecCertificate] {
    let urls = bundle.urls(
      forResourcesWithExtension: Constants.trustAnchorFileExtension,
      subdirectory: Constants.trustAnchorSubdirectory
    ) ?? []
    return urls
      .compactMap { try? Data(contentsOf: $0) }
      .compactMap { SecCertificateCreateWithData(nil, $0 as CFData) }
  }

  public func verify(
    _ response: NetworkResponse,
    label: String,
    method: String,
    path: String,
    authChallenge: String?
  ) throws {
    do {
      try verifyOrFail(response, label: label, method: method, path: path, authChallenge: authChallenge)
    } catch let failure as VerificationFailure {
      logger?.e("Response signature \(label) for \(path) is not valid: \(failure.reason)")
      throw BackendError.invalidResponseSignature
    }
  }

  private func verifyOrFail(
    _ response: NetworkResponse,
    label: String,
    method: String,
    path: String,
    authChallenge: String?
  ) throws {
    let headers = response.headers ?? [:]
    func header(_ name: String) -> String? {
      headers.first { $0.key.caseInsensitiveCompare(name) == .orderedSame }?.value
    }

    guard let status = response.statusCode else { throw VerificationFailure(reason: "no status code") }
    let body = response.data ?? Data()
    // Gateway and WAF errors aren't signed. A body JSONDecoder can't parse can't be read as a backend response.
    if !(200..<300).contains(status), (try? JSONDecoder().decode(AnyJSON.self, from: body)) == nil {
      return
    }
    guard let signatureInput = header(MDVMConstants.Header.signatureInput).flatMap({ member(label, in: $0) }),
          let signature = header(MDVMConstants.Header.signature).flatMap({ member(label, in: $0) }) else {
      throw VerificationFailure(reason: "no signature")
    }

    let parameters = try parseSignatureParameters(signatureInput)
    let expectedComponents = ["\"@status\""]
      + (body.isEmpty ? [] : ["\"content-digest\""])
      + ["\"@method\";req", "\"@path\";req"]
      + (authChallenge == nil ? [] : ["\"auth-challenge\";req"])
    guard parameters.components == expectedComponents else {
      throw VerificationFailure(reason: "unexpected components \(parameters.components)")
    }
    guard parameters.algorithm == Constants.algorithm else {
      throw VerificationFailure(reason: "unexpected algorithm")
    }
    try checkFreshness(created: parameters.created)

    var lines = ["\"@status\": \(status)"]
    if !body.isEmpty {
      guard let contentDigest = header(MDVMConstants.Header.contentDigest),
            contentDigest == HTTPSignatureServiceImpl().createContentDigest(for: body) else {
        throw VerificationFailure(reason: "content-digest does not match the body")
      }
      lines.append("\"content-digest\": \(contentDigest)")
    }
    lines.append("\"@method\";req: \(method.uppercased())")
    lines.append("\"@path\";req: \(path)")
    if let authChallenge {
      lines.append("\"auth-challenge\";req: \(authChallenge)")
    }
    lines.append("\"@signature-params\": \(signatureInput)")

    let publicKey = try trustedSigningKey(chain: header(Constants.signatureCertChain), label: label)
    guard let signatureData = byteSequence(signature),
          let ecdsaSignature = try? P256.Signing.ECDSASignature(rawRepresentation: signatureData),
          publicKey.isValidSignature(ecdsaSignature, for: Data(lines.joined(separator: "\n").utf8)) else {
      throw VerificationFailure(reason: "signature does not verify")
    }
  }

  private func checkFreshness(created: Int?) throws {
    guard let created else { throw VerificationFailure(reason: "no created parameter") }
    let age = now().timeIntervalSince(Date(timeIntervalSince1970: TimeInterval(created)))
    guard abs(age) <= Constants.clockTolerance else {
      throw VerificationFailure(reason: "created is outside the accepted window")
    }
  }

  private func trustedSigningKey(chain: String?, label: String) throws -> P256.Signing.PublicKey {
    let certificates = (chain ?? "")
      .split(separator: ",")
      .compactMap { byteSequence(String($0)) }
      .compactMap { SecCertificateCreateWithData(nil, $0 as CFData) }
    guard let leaf = certificates.first, !trustAnchors.isEmpty else {
      throw VerificationFailure(reason: "no certificate chain or trust anchor")
    }

    var trust: SecTrust?
    guard SecTrustCreateWithCertificates(certificates as CFArray, SecPolicyCreateBasicX509(), &trust) == errSecSuccess,
          let trust,
          SecTrustSetAnchorCertificates(trust, trustAnchors as CFArray) == errSecSuccess,
          SecTrustSetAnchorCertificatesOnly(trust, true) == errSecSuccess,
          SecTrustSetVerifyDate(trust, now() as CFDate) == errSecSuccess,
          SecTrustEvaluateWithError(trust, nil) else {
      throw VerificationFailure(reason: "certificate chain is not trusted")
    }
    guard allowsSigning(leaf) else {
      throw VerificationFailure(reason: "signing certificate is a CA or does not allow digitalSignature")
    }
    if let signingPolicies, !hasPolicy(signingPolicies[label], leaf) {
      throw VerificationFailure(reason: "signing certificate does not have the \(label) policy")
    }
    if let revocationChecker {
      let chain = SecTrustCopyCertificateChain(trust) as? [SecCertificate] ?? []
      guard chain.count >= 2,
            revocationChecker.isNotRevoked(
              certificate: SecCertificateCopyData(chain[0]) as Data,
              issuer: SecCertificateCopyData(chain[1]) as Data
            ) else {
        throw VerificationFailure(reason: "signing certificate is revoked or its revocation status is unknown")
      }
    }

    guard let key = SecCertificateCopyKey(leaf),
          let x963 = SecKeyCopyExternalRepresentation(key, nil) as Data?,
          let publicKey = try? P256.Signing.PublicKey(x963Representation: x963) else {
      throw VerificationFailure(reason: "signing key is not P-256")
    }
    return publicKey
  }

  // SecPolicyCreateBasicX509 checks neither, and the backend only signs with a non-CA leaf asserting digitalSignature.
  private func allowsSigning(_ leaf: SecCertificate) -> Bool {
    do {
      let extensions = try Certificate(derEncoded: Array(SecCertificateCopyData(leaf) as Data)).extensions
      if case .isCertificateAuthority = try extensions.basicConstraints { return false }
      return try extensions.keyUsage?.digitalSignature == true
    } catch {
      return false
    }
  }

  // All services sign under the same subCA, so the policy keeps one service's signature from passing for another's.
  private func hasPolicy(_ policy: String?, _ leaf: SecCertificate) -> Bool {
    guard let policy else { return false }
    do {
      let extensions = try Certificate(derEncoded: Array(SecCertificateCopyData(leaf) as Data)).extensions
      guard let policies = extensions[oid: Constants.certificatePolicies] else { return false }
      return try DER.sequence(of: PolicyInformation.self, identifier: .sequence, rootNode: DER.parse(policies.value))
        .contains { $0.identifier.description == policy }
    } catch {
      return false
    }
  }

  private func member(_ label: String, in field: String) -> String? {
    splitTopLevel(field)
      .map { $0.trimmingCharacters(in: .whitespaces) }
      .first { $0.hasPrefix("\(label)=") }
      .map { String($0.dropFirst(label.count + 1)) }
  }

  private func splitTopLevel(_ field: String) -> [String] {
    var parts: [String] = []
    var current = ""
    var depth = 0
    var isQuoted = false
    for character in field {
      if character == "\"" {
        isQuoted.toggle()
      } else if !isQuoted, character == "(" {
        depth += 1
      } else if !isQuoted, character == ")" {
        depth -= 1
      } else if !isQuoted, depth == 0, character == "," {
        parts.append(current)
        current = ""
        continue
      }
      current.append(character)
    }
    parts.append(current)
    return parts
  }

  private func parseSignatureParameters(_ signatureInput: String) throws -> SignatureParameters {
    guard signatureInput.hasPrefix("("), let close = signatureInput.firstIndex(of: ")") else {
      throw VerificationFailure(reason: "malformed Signature-Input")
    }
    let components = signatureInput[signatureInput.index(after: signatureInput.startIndex)..<close]
      .split(separator: " ")
      .map(String.init)
    var parameters: [String: String] = [:]
    for parameter in signatureInput[signatureInput.index(after: close)...].split(separator: ";") {
      let pair = parameter.split(separator: "=", maxSplits: 1).map(String.init)
      if pair.count == 2 {
        parameters[pair[0]] = pair[1].trimmingCharacters(in: CharacterSet(charactersIn: "\""))
      }
    }
    return SignatureParameters(
      components: components,
      created: parameters["created"].flatMap { Int($0) },
      algorithm: parameters["alg"]
    )
  }

  private func byteSequence(_ value: String) -> Data? {
    let trimmed = value.trimmingCharacters(in: .whitespaces)
    guard trimmed.count >= 2, trimmed.hasPrefix(":"), trimmed.hasSuffix(":") else { return nil }
    return Data(base64Encoded: String(trimmed.dropFirst().dropLast()))
  }
}
