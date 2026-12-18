//
//  HTTPResponseSignatureVerifierTests.swift
//  logic-api
//

import Foundation
import Security
import Testing

@testable import logic_api

struct HTTPResponseSignatureVerifierTests {

  private let challenge = "challenge-1"
  private let sessionStartPath = "/v2/rwsca/startPinSession"
  private let metadataPath = "/v2/rwsca/wiMetaData"

  @Test
  func verify_WhenSignatureIsValid_Succeeds() throws {
    try makeSUT().verify(
      Fixture.response(Fixture.sessionStart),
      label: Fixture.label, method: "POST", path: sessionStartPath, authChallenge: challenge
    )
  }

  @Test
  func verify_WhenSignedErrorResponse_Succeeds() throws {
    try makeSUT().verify(
      Fixture.response(Fixture.sessionStartError),
      label: Fixture.label, method: "POST", path: sessionStartPath, authChallenge: challenge
    )
  }

  @Test
  func verify_WhenMetadataIsFresh_Succeeds() throws {
    try makeSUT().verify(
      Fixture.response(Fixture.metadata),
      label: Fixture.label, method: "GET", path: metadataPath, authChallenge: nil
    )
  }

  @Test
  func verify_WhenMetadataIsOlderThanFiveMinutes_Throws() throws {
    let sut = try makeSUT(now: Fixture.created.addingTimeInterval(6 * 60))

    #expect(throws: BackendError.invalidResponseSignature) {
      try sut.verify(
        Fixture.response(Fixture.metadata),
        label: Fixture.label, method: "GET", path: metadataPath, authChallenge: nil
      )
    }
  }

  @Test
  func verify_WhenChallengeBoundResponseIsOlderThanFiveMinutes_Throws() throws {
    let sut = try makeSUT(now: Fixture.created.addingTimeInterval(6 * 60))

    #expect(throws: BackendError.invalidResponseSignature) {
      try sut.verify(
        Fixture.response(Fixture.sessionStart),
        label: Fixture.label, method: "POST", path: sessionStartPath, authChallenge: challenge
      )
    }
  }

  @Test
  func verify_WhenCreatedIsMoreThanFiveMinutesInTheFuture_Throws() throws {
    let sut = try makeSUT(now: Fixture.created.addingTimeInterval(-6 * 60))

    #expect(throws: BackendError.invalidResponseSignature) {
      try sut.verify(
        Fixture.response(Fixture.sessionStart),
        label: Fixture.label, method: "POST", path: sessionStartPath, authChallenge: challenge
      )
    }
  }

  @Test
  func verify_WhenSignatureIsMissing_Throws() throws {
    let response = NetworkResponse(data: Data(Fixture.sessionStart.body.utf8), headers: [:], statusCode: 200)

    #expect(throws: BackendError.invalidResponseSignature) {
      try makeSUT().verify(response, label: Fixture.label, method: "POST", path: sessionStartPath, authChallenge: challenge)
    }
  }

  @Test(arguments: [
    (502, "<html><body>Bad Gateway</body></html>"),
    (503, ""),
    (403, "Request rejected")
  ])
  func verify_WhenUnsignedGatewayErrorIsNotJSON_LeavesItToTheStatusHandling(status: Int, body: String) throws {
    let response = NetworkResponse(data: Data(body.utf8), headers: [:], statusCode: status)

    try makeSUT().verify(response, label: Fixture.label, method: "POST", path: sessionStartPath, authChallenge: challenge)
  }

  @Test(arguments: [
    (403, #"{"code":"ACCOUNT_REVOKED","description":"revoked"}"#),
    (403, #"  {"code":"ACCOUNT_REVOKED","description":"revoked"}"#),
    (500, #"{"rwsca_pin_session_token":"token"}"#)
  ])
  func verify_WhenUnsignedErrorIsJSON_Throws(status: Int, body: String) throws {
    let response = NetworkResponse(data: Data(body.utf8), headers: [:], statusCode: status)

    #expect(throws: BackendError.invalidResponseSignature) {
      try makeSUT().verify(response, label: Fixture.label, method: "POST", path: sessionStartPath, authChallenge: challenge)
    }
  }

  @Test
  func verify_WhenUnsignedErrorIsUTF16JSON_Throws() throws {
    let body = try #require(#"{"code":"ACCOUNT_REVOKED","description":"revoked"}"#.data(using: .utf16))
    let response = NetworkResponse(data: body, headers: [:], statusCode: 403)

    #expect(throws: BackendError.invalidResponseSignature) {
      try makeSUT().verify(response, label: Fixture.label, method: "POST", path: sessionStartPath, authChallenge: challenge)
    }
  }

  @Test
  func verify_WhenBodyWasChanged_Throws() throws {
    let response = Fixture.response(Fixture.sessionStart, body: #"{"rwsca_pin_session_token":"other"}"#)

    #expect(throws: BackendError.invalidResponseSignature) {
      try makeSUT().verify(response, label: Fixture.label, method: "POST", path: sessionStartPath, authChallenge: challenge)
    }
  }

  @Test
  func verify_WhenStatusWasChanged_Throws() throws {
    let response = Fixture.response(Fixture.sessionStart, status: 400)

    #expect(throws: BackendError.invalidResponseSignature) {
      try makeSUT().verify(response, label: Fixture.label, method: "POST", path: sessionStartPath, authChallenge: challenge)
    }
  }

  @Test
  func verify_WhenSignedForAnotherChallenge_Throws() throws {
    #expect(throws: BackendError.invalidResponseSignature) {
      try makeSUT().verify(
        Fixture.response(Fixture.sessionStart),
        label: Fixture.label, method: "POST", path: sessionStartPath, authChallenge: "challenge-2"
      )
    }
  }

  @Test
  func verify_WhenStatusIsNotCovered_Throws() throws {
    let response = Fixture.response(
      Fixture.sessionStart,
      signatureInput: Fixture.sessionStart.signatureInput.replacingOccurrences(of: "\"@status\" ", with: "")
    )

    #expect(throws: BackendError.invalidResponseSignature) {
      try makeSUT().verify(response, label: Fixture.label, method: "POST", path: sessionStartPath, authChallenge: challenge)
    }
  }

  @Test
  func verify_WhenAlgorithmDiffers_Throws() throws {
    let response = Fixture.response(
      Fixture.sessionStart,
      signatureInput: Fixture.sessionStart.signatureInput.replacingOccurrences(of: "ecdsa-p256-sha256", with: "ecdsa-p384-sha384")
    )

    #expect(throws: BackendError.invalidResponseSignature) {
      try makeSUT().verify(response, label: Fixture.label, method: "POST", path: sessionStartPath, authChallenge: challenge)
    }
  }

  @Test
  func verify_WhenSignatureBelongsToAnotherResponse_Throws() throws {
    let response = Fixture.response(Fixture.sessionStart, signature: Fixture.sessionStartError.signature)

    #expect(throws: BackendError.invalidResponseSignature) {
      try makeSUT().verify(response, label: Fixture.label, method: "POST", path: sessionStartPath, authChallenge: challenge)
    }
  }

  @Test
  func verify_WhenChainIsNotUnderTrustAnchor_Throws() throws {
    let sut = HTTPResponseSignatureVerifierImpl(
      trustAnchors: [try Fixture.certificate(Fixture.otherCADER)],
      revocationChecker: nil,
      signingPolicies: nil,
      now: { Fixture.created.addingTimeInterval(60) }
    )

    #expect(throws: BackendError.invalidResponseSignature) {
      try sut.verify(
        Fixture.response(Fixture.sessionStart),
        label: Fixture.label, method: "POST", path: sessionStartPath, authChallenge: challenge
      )
    }
  }

  @Test
  func verify_WhenNoTrustAnchorIsBundled_Throws() {
    let sut = HTTPResponseSignatureVerifierImpl(
      trustAnchors: [],
      revocationChecker: nil,
      signingPolicies: nil,
      now: { Fixture.created.addingTimeInterval(60) }
    )

    #expect(throws: BackendError.invalidResponseSignature) {
      try sut.verify(
        Fixture.response(Fixture.sessionStart),
        label: Fixture.label, method: "POST", path: sessionStartPath, authChallenge: challenge
      )
    }
  }

  @Test
  func verify_WhenSigningCertificateIsNotRevoked_ChecksItAgainstItsIssuer() throws {
    let revocationChecker = FakeRevocationChecker(isNotRevoked: true)

    try makeSUT(revocationChecker: revocationChecker).verify(
      Fixture.response(Fixture.sessionStart),
      label: Fixture.label, method: "POST", path: sessionStartPath, authChallenge: challenge
    )

    let leaf = try #require(Data(base64Encoded: Fixture.leafDER))
    let issuer = try #require(Data(base64Encoded: Fixture.caDER))
    #expect(revocationChecker.certificates == [leaf])
    #expect(revocationChecker.issuers == [issuer])
  }

  @Test
  func verify_WhenSigningCertificateIsRevokedOrUnknown_Throws() throws {
    let sut = try makeSUT(revocationChecker: FakeRevocationChecker(isNotRevoked: false))

    #expect(throws: BackendError.invalidResponseSignature) {
      try sut.verify(
        Fixture.response(Fixture.sessionStart),
        label: Fixture.label, method: "POST", path: sessionStartPath, authChallenge: challenge
      )
    }
  }

  @Test
  func verify_WhenSigningCertificateIsAnEndEntityWithDigitalSignature_Succeeds() throws {
    try makeSUT(trustAnchorDER: Fixture.profileCADER).verify(
      Fixture.response(Fixture.sessionStart, signature: Fixture.profileSignature, chain: Fixture.profileLeafDER),
      label: Fixture.label, method: "POST", path: sessionStartPath, authChallenge: challenge
    )
  }

  @Test(arguments: [Fixture.caLeafDER, Fixture.keyAgreementLeafDER, Fixture.noKeyUsageLeafDER])
  func verify_WhenSigningCertificateIsACAOrLacksDigitalSignature_Throws(leafDER: String) throws {
    let sut = try makeSUT(trustAnchorDER: Fixture.profileCADER)

    #expect(throws: BackendError.invalidResponseSignature) {
      try sut.verify(
        Fixture.response(Fixture.sessionStart, signature: Fixture.profileSignature, chain: leafDER),
        label: Fixture.label, method: "POST", path: sessionStartPath, authChallenge: challenge
      )
    }
  }

  @Test
  func verify_WhenSigningCertificateHasThePolicyOfItsService_Succeeds() throws {
    try makeSUT(trustAnchorDER: Fixture.profileCADER, signingPolicies: ResponseSigningPolicy.test).verify(
      Fixture.response(Fixture.sessionStart, signature: Fixture.profileSignature, chain: Fixture.rwscaPolicyLeafDER),
      label: Fixture.label, method: "POST", path: sessionStartPath, authChallenge: challenge
    )
  }

  @Test(arguments: [Fixture.wpbPolicyLeafDER, Fixture.profileLeafDER])
  func verify_WhenSigningCertificateHasAnotherServicesPolicyOrNone_Throws(leafDER: String) throws {
    let sut = try makeSUT(trustAnchorDER: Fixture.profileCADER, signingPolicies: ResponseSigningPolicy.test)

    #expect(throws: BackendError.invalidResponseSignature) {
      try sut.verify(
        Fixture.response(Fixture.sessionStart, signature: Fixture.profileSignature, chain: leafDER),
        label: Fixture.label, method: "POST", path: sessionStartPath, authChallenge: challenge
      )
    }
  }

  @Test
  func verify_WhenProdPolicyIsExpected_RejectsTheTestPolicy() throws {
    let sut = try makeSUT(trustAnchorDER: Fixture.profileCADER, signingPolicies: ResponseSigningPolicy.prod)

    #expect(throws: BackendError.invalidResponseSignature) {
      try sut.verify(
        Fixture.response(Fixture.sessionStart, signature: Fixture.profileSignature, chain: Fixture.rwscaPolicyLeafDER),
        label: Fixture.label, method: "POST", path: sessionStartPath, authChallenge: challenge
      )
    }
  }

  private func makeSUT(
    now: Date = Fixture.created.addingTimeInterval(60),
    trustAnchorDER: String = Fixture.caDER,
    revocationChecker: CertificateRevocationChecking? = nil,
    signingPolicies: [String: String]? = nil
  ) throws -> HTTPResponseSignatureVerifierImpl {
    HTTPResponseSignatureVerifierImpl(
      trustAnchors: [try Fixture.certificate(trustAnchorDER)],
      revocationChecker: revocationChecker,
      signingPolicies: signingPolicies,
      now: { now }
    )
  }
}

private final class FakeRevocationChecker: CertificateRevocationChecking {
  private let result: Bool
  private(set) var certificates: [Data] = []
  private(set) var issuers: [Data] = []

  init(isNotRevoked: Bool) {
    result = isNotRevoked
  }

  func isNotRevoked(certificate: Data, issuer: Data) -> Bool {
    certificates.append(certificate)
    issuers.append(issuer)
    return result
  }
}

/// Responses signed offline by a test CA's signing certificate (valid until 2046); no private key is committed.
private enum Fixture {

  struct SignedResponse {
    let status: Int
    let body: String
    let signatureInput: String
    let signature: String
  }

  static let label = "rwsca-resp-sig"
  static let created = Date(timeIntervalSince1970: 1_796_126_400)

  static let caDER = [
    "MIIBkTCCATegAwIBAgIUR9qe54y8q3/W+gZhnEikEgnvWdEwCgYIKoZIzj0EAwIwJTEjMCEGA1UEAwwaUmVzcG9uc2UgU2lnbmF0",
    "dXJlIFRlc3QgY2EwHhcNMjYxMTMwMTAzMjM4WhcNNDYxMTI1MTAzMjM4WjAlMSMwIQYDVQQDDBpSZXNwb25zZSBTaWduYXR1cmUg",
    "VGVzdCBjYTBZMBMGByqGSM49AgEGCCqGSM49AwEHA0IABNfPNd+4xSl6A6Vz5onrfyskntE9AZgHyfCl7dByWgNrMGAvyrHD3tZn",
    "GVSQjgajSN0pD42WJ2jeIuMVUO9KNc+jRTBDMBIGA1UdEwEB/wQIMAYBAf8CAQAwDgYDVR0PAQH/BAQDAgEGMB0GA1UdDgQWBBRe",
    "ACErD4v/BOvlf6vc38eBTsgWrDAKBggqhkjOPQQDAgNIADBFAiA0ArpHBWz7aR5sGI0T6JT3g/MtZbkC1K/yL2ISUndpJwIhAKGV",
    "DnYC17BiaZkOIxqBpXi+PXt8Lvwr/pZkmi3H7os2"
  ].joined()
  static let otherCADER = [
    "MIIBnTCCAUOgAwIBAgIUTZ3pTBWq4aWDw6AS4JK3M7aE+mQwCgYIKoZIzj0EAwIwKzEpMCcGA1UEAwwgUmVzcG9uc2UgU2lnbmF0",
    "dXJlIFRlc3Qgb3RoZXJfY2EwHhcNMjYxMTMwMTAzMjM4WhcNNDYxMTI1MTAzMjM4WjArMSkwJwYDVQQDDCBSZXNwb25zZSBTaWdu",
    "YXR1cmUgVGVzdCBvdGhlcl9jYTBZMBMGByqGSM49AgEGCCqGSM49AwEHA0IABMCYF85lsyM1JuezlG7zsOmAM+jdme0/3aL2s8AX",
    "r7I8jfFTuuumj4iFss6kJWHX57jk/qwnHLXf/5ihnfsMCKOjRTBDMBIGA1UdEwEB/wQIMAYBAf8CAQAwDgYDVR0PAQH/BAQDAgEG",
    "MB0GA1UdDgQWBBSkt5mu+DApe33CdG547i3Dn4s9OTAKBggqhkjOPQQDAgNIADBFAiEA+1+eIMSgoFygqOzRiXu2R4AhnukMjJeT",
    "oz8gdi0d/EkCIDYde2gCPBmySlRtd9H43Dc/HCfAohJ+a30XA1KQ299s"
  ].joined()
  static let leafDER = [
    "MIIBrjCCAVSgAwIBAgIUHScWwrLev1DAzcMnD2WX74I4lWMwCgYIKoZIzj0EAwIwJTEjMCEGA1UEAwwaUmVzcG9uc2UgU2lnbmF0",
    "dXJlIFRlc3QgY2EwHhcNMjYxMTMwMTAzMjM4WhcNNDYxMTI1MTAzMjM4WjAnMSUwIwYDVQQDDBxSZXNwb25zZSBTaWduYXR1cmUg",
    "VGVzdCBMZWFmMFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAE2IICGpXma0VnS/U8DfffsFtMbaRcaGZ3c9Z9UT3fbo/R0kaaie+s",
    "lOosWkKM2swMxVVK15l7jAKW+KYkvgIc0KNgMF4wDAYDVR0TAQH/BAIwADAOBgNVHQ8BAf8EBAMCB4AwHQYDVR0OBBYEFI47Vwj8",
    "jEVnR/R9A2cubCnkDkkLMB8GA1UdIwQYMBaAFF4AISsPi/8E6+V/q9zfx4FOyBasMAoGCCqGSM49BAMCA0gAMEUCIQCPMhkOFIAU",
    "/qGzO7rb46otjuz8bND+p3u2lk7mBSHGpwIgWxtXTj+zBsdICc0AMMXCPN4MelkKFmIhJLTOhuD6hLo="
  ].joined()

  // One leaf key certified four times under profileCA, so only the certificate profile differs.
  static let profileSignature = "z+GFR21pK855FtizsaQrNIwJFxQu9+lLAgKsFwoPDKzTNPseNaFy/3PCoDPBxJG6bXDAp/DHHSkbckxbwq0XBA=="
  static let profileCADER = [
    "MIIBwzCCAWigAwIBAgIUZUCJFurxUQIcrRJodzDF41yvkj4wCgYIKoZIzj0EAwIwLTErMCkGA1UEAwwiUmVzcG9uc2UgU2lnbmF0",
    "dXJlIFRlc3QgcHJvZmlsZV9jYTAeFw0yNjExMjkwMDAwMDBaFw00NjExMjUwMDAwMDBaMC0xKzApBgNVBAMMIlJlc3BvbnNlIFNp",
    "Z25hdHVyZSBUZXN0IHByb2ZpbGVfY2EwWTATBgcqhkjOPQIBBggqhkjOPQMBBwNCAARfKd2CQr1go3xzy37ds77AhRI4D5cxcbf3",
    "JT+A4AFVFZSf7CK6iuyVvvBJHKPbL4Yz7hKHJFbEJyBkeYsveLgmo2YwZDAfBgNVHSMEGDAWgBSRAb54tRKQaX3aVJVQeuNt3Tqa",
    "3jASBgNVHRMBAf8ECDAGAQH/AgEAMA4GA1UdDwEB/wQEAwIBBjAdBgNVHQ4EFgQUkQG+eLUSkGl92lSVUHrjbd06mt4wCgYIKoZI",
    "zj0EAwIDSQAwRgIhAOPora0H/FOcPo3ihhD1/ir+lo4kZX4Zx9BCN85gmEm3AiEAu8N52l9Uu5EZ+SnwtKiDTiU+VmepleuF0wOn",
    "dNGaktI="
  ].joined()
  static let profileLeafDER = [
    "MIIBqjCCAVGgAwIBAgIJAIxbVp8pp4OuMAoGCCqGSM49BAMCMC0xKzApBgNVBAMMIlJlc3BvbnNlIFNpZ25hdHVyZSBUZXN0IHBy",
    "b2ZpbGVfY2EwHhcNMjYxMTI5MDAwMDAwWhcNNDYxMTI1MDAwMDAwWjAnMSUwIwYDVQQDDBxSZXNwb25zZSBTaWduYXR1cmUgVGVz",
    "dCBnb29kMFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEA+C3UZ1LOG0fGIFA7pkKO48mhUfiqlrAPsibA+gVJNikeLtYK4kNppT5",
    "oRaXOcyE1g6cojmoaCXLbZAOujCwXqNgMF4wDAYDVR0TAQH/BAIwADAOBgNVHQ8BAf8EBAMCB4AwHQYDVR0OBBYEFA9ceqxiuQMG",
    "BRen80do/7GrXcEHMB8GA1UdIwQYMBaAFJEBvni1EpBpfdpUlVB6423dOpreMAoGCCqGSM49BAMCA0cAMEQCICvdA6a5GSTUUlaR",
    "jxG8iOH2TCrKI6g3JR5GMwnIW73jAiBGFfXzU2/havXQIJX2JioBTpP9cm9FHC5jFpAfRenpAw=="
  ].joined()
  static let caLeafDER = [
    "MIIBsTCCAVigAwIBAgIIEZBka6U35fwwCgYIKoZIzj0EAwIwLTErMCkGA1UEAwwiUmVzcG9uc2UgU2lnbmF0dXJlIFRlc3QgcHJv",
    "ZmlsZV9jYTAeFw0yNjExMjkwMDAwMDBaFw00NjExMjUwMDAwMDBaMCkxJzAlBgNVBAMMHlJlc3BvbnNlIFNpZ25hdHVyZSBUZXN0",
    "IGNhbGlrZTBZMBMGByqGSM49AgEGCCqGSM49AwEHA0IABAPgt1GdSzhtHxiBQO6ZCjuPJoVH4qpawD7ImwPoFSTYpHi7WCuJDaaU",
    "+aEWlznMhNYOnKI5qGgly22QDrowsF6jZjBkMBIGA1UdEwEB/wQIMAYBAf8CAQAwDgYDVR0PAQH/BAQDAgKEMB0GA1UdDgQWBBQP",
    "XHqsYrkDBgUXp/NHaP+xq13BBzAfBgNVHSMEGDAWgBSRAb54tRKQaX3aVJVQeuNt3Tqa3jAKBggqhkjOPQQDAgNHADBEAiBzkX1s",
    "7lGOcT/ajJeASfw+0DPMKLlUl5gnSxD5TLWDBwIgYXBI3GfL/65paHLXlxKjqtTi/2Wi1pyaQCpY99seXhI="
  ].joined()
  static let keyAgreementLeafDER = [
    "MIIBqzCCAVGgAwIBAgIIJtjd2xelngUwCgYIKoZIzj0EAwIwLTErMCkGA1UEAwwiUmVzcG9uc2UgU2lnbmF0dXJlIFRlc3QgcHJv",
    "ZmlsZV9jYTAeFw0yNjExMjkwMDAwMDBaFw00NjExMjUwMDAwMDBaMCgxJjAkBgNVBAMMHVJlc3BvbnNlIFNpZ25hdHVyZSBUZXN0",
    "IGFncmVlMFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEA+C3UZ1LOG0fGIFA7pkKO48mhUfiqlrAPsibA+gVJNikeLtYK4kNppT5",
    "oRaXOcyE1g6cojmoaCXLbZAOujCwXqNgMF4wDAYDVR0TAQH/BAIwADAOBgNVHQ8BAf8EBAMCAwgwHQYDVR0OBBYEFA9ceqxiuQMG",
    "BRen80do/7GrXcEHMB8GA1UdIwQYMBaAFJEBvni1EpBpfdpUlVB6423dOpreMAoGCCqGSM49BAMCA0gAMEUCIBjMGSGy71+O5azL",
    "dUYYwbvJ73cfqQBiuoM1gQObgHIEAiEA/HkEHyXwmyPVHk/K1zteWXpnh4IGeRITbldS0QhupYA="
  ].joined()
  static let noKeyUsageLeafDER = [
    "MIIBmzCCAUGgAwIBAgIJALvJUcLj/EPMMAoGCCqGSM49BAMCMC0xKzApBgNVBAMMIlJlc3BvbnNlIFNpZ25hdHVyZSBUZXN0IHBy",
    "b2ZpbGVfY2EwHhcNMjYxMTI5MDAwMDAwWhcNNDYxMTI1MDAwMDAwWjAnMSUwIwYDVQQDDBxSZXNwb25zZSBTaWduYXR1cmUgVGVz",
    "dCBub2t1MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEA+C3UZ1LOG0fGIFA7pkKO48mhUfiqlrAPsibA+gVJNikeLtYK4kNppT5",
    "oRaXOcyE1g6cojmoaCXLbZAOujCwXqNQME4wDAYDVR0TAQH/BAIwADAdBgNVHQ4EFgQUD1x6rGK5AwYFF6fzR2j/satdwQcwHwYD",
    "VR0jBBgwFoAUkQG+eLUSkGl92lSVUHrjbd06mt4wCgYIKoZIzj0EAwIDSAAwRQIhAMp8g+dQTGkb/gQpd8axibCZeSUylg+t19VO",
    "JLfNPtoUAiB665S/Rcb6ebhscgomotGZjoR69ovb+/UAVZl3p9Qzsg=="
  ].joined()
  // Same policy extension layout as the MDVM PKI's dev-rwscd_wi_auth certificate, with its CPS qualifier.
  static let rwscaPolicyLeafDER = [
    "MIICFDCCAbmgAwIBAgIIHFofdS69czUwCgYIKoZIzj0EAwIwLTErMCkGA1UEAwwiUmVzcG9uc2UgU2lnbmF0dXJlIFRlc3QgcHJv",
    "ZmlsZV9jYTAeFw0yNjExMjkwMDAwMDBaFw00NjExMjUwMDAwMDBaMC8xLTArBgNVBAMMJFJlc3BvbnNlIFNpZ25hdHVyZSBUZXN0",
    "IHJ3c2NhIHBvbGljeTBZMBMGByqGSM49AgEGCCqGSM49AwEHA0IABAPgt1GdSzhtHxiBQO6ZCjuPJoVH4qpawD7ImwPoFSTYpHi7",
    "WCuJDaaU+aEWlznMhNYOnKI5qGgly22QDrowsF6jgcAwgb0wDAYDVR0TAQH/BAIwADAOBgNVHQ8BAf8EBAMCB4AwXQYDVR0gBFYw",
    "VDBSBg8rBgEEAYSGZAICAAEBAQMwPzA9BggrBgEFBQcCARYxaHR0cDovL2lzc3Vlci5tZHZtLnBraS50ZXN0LmV1ZGl3Lmdvdi5k",
    "ZS9wb2xpY2llczAdBgNVHQ4EFgQUD1x6rGK5AwYFF6fzR2j/satdwQcwHwYDVR0jBBgwFoAUkQG+eLUSkGl92lSVUHrjbd06mt4w",
    "CgYIKoZIzj0EAwIDSQAwRgIhAIVu13bvUK8kbLz62rdFvfaDRz/IrhXEZiN30iNbbiSbAiEA00cEC+0vKbUpq4AmgE8pnLv5NY42",
    "OVaLBv3PC4pA1bM="
  ].joined()
  static let wpbPolicyLeafDER = [
    "MIICEjCCAbigAwIBAgIJAN7cY35mhxqKMAoGCCqGSM49BAMCMC0xKzApBgNVBAMMIlJlc3BvbnNlIFNpZ25hdHVyZSBUZXN0IHBy",
    "b2ZpbGVfY2EwHhcNMjYxMTI5MDAwMDAwWhcNNDYxMTI1MDAwMDAwWjAtMSswKQYDVQQDDCJSZXNwb25zZSBTaWduYXR1cmUgVGVz",
    "dCB3cGIgcG9saWN5MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEA+C3UZ1LOG0fGIFA7pkKO48mhUfiqlrAPsibA+gVJNikeLtY",
    "K4kNppT5oRaXOcyE1g6cojmoaCXLbZAOujCwXqOBwDCBvTAMBgNVHRMBAf8EAjAAMA4GA1UdDwEB/wQEAwIHgDBdBgNVHSAEVjBU",
    "MFIGDysGAQQBhIZkAgIAAQEBBDA/MD0GCCsGAQUFBwIBFjFodHRwOi8vaXNzdWVyLm1kdm0ucGtpLnRlc3QuZXVkaXcuZ292LmRl",
    "L3BvbGljaWVzMB0GA1UdDgQWBBQPXHqsYrkDBgUXp/NHaP+xq13BBzAfBgNVHSMEGDAWgBSRAb54tRKQaX3aVJVQeuNt3Tqa3jAK",
    "BggqhkjOPQQDAgNIADBFAiBeA8aiqviNznvAYlwfd1XRULwH8ZhWcjtJoSa4uReB1AIhAN2cM8ETfS9uDLosRO8iUO/Dqs8fsqGZ",
    "JuwPHOhUYXMA"
  ].joined()

  static let sessionStart = SignedResponse(
    status: 200,
    body: #"{"rwsca_pin_session_token":"token"}"#,
    signatureInput: #"("@status" "content-digest" "@method";req "@path";req "auth-challenge";req);created=1796126400;alg="ecdsa-p256-sha256""#,
    signature: "9e57d0+0nG0JW8+HkfgV6/KlPXpwa41SPJKcQL9TnbsJ/j4K8YfY3yJgxn1UiXpLDgkl2Nk2MbbY/pCNVPYa5Q=="
  )

  static let sessionStartError = SignedResponse(
    status: 409,
    body: #"{"code":"PIN_ALREADY_INITIALIZED"}"#,
    signatureInput: #"("@status" "content-digest" "@method";req "@path";req "auth-challenge";req);created=1796126400;alg="ecdsa-p256-sha256""#,
    signature: "vX6ggrC1sP2st/5eXudIHJE7kHXSaFZXIwB/RfWinyFE/XmGlv3+60Z2+ybSN8xoT0U1lTjXmQgJLrniE2xDYQ=="
  )

  static let metadata = SignedResponse(
    status: 200,
    body: #"{"rwsca_wi_enc_pubk":{}}"#,
    signatureInput: #"("@status" "content-digest" "@method";req "@path";req);created=1796126400;alg="ecdsa-p256-sha256""#,
    signature: "x2lQd6X3ZgHsCVUC7DOqP0cteWRyeSEQZrA9Onbv46IOFvppirpKRpF8G31b5OYUgX6OsdIWWem2d3d/CHHVPA=="
  )

  static func certificate(_ base64DER: String) throws -> SecCertificate {
    let der = try #require(Data(base64Encoded: base64DER))
    return try #require(SecCertificateCreateWithData(nil, der as CFData))
  }

  static func response(
    _ signed: SignedResponse,
    status: Int? = nil,
    body: String? = nil,
    signatureInput: String? = nil,
    signature: String? = nil,
    chain: String? = nil
  ) -> NetworkResponse {
    NetworkResponse(
      data: Data((body ?? signed.body).utf8),
      headers: [
        "content-digest": HTTPSignatureServiceImpl().createContentDigest(for: Data(signed.body.utf8)),
        "signature-input": "\(label)=\(signatureInput ?? signed.signatureInput)",
        "signature": "\(label)=:\(signature ?? signed.signature):",
        "signature-cert-chain": ":\(chain ?? leafDER):"
      ],
      statusCode: status ?? signed.status
    )
  }
}
