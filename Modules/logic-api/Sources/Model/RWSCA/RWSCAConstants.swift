//
//  RWSCAConstants.swift
//  logic-api
//

enum RWSCAConstants {
  enum Path {
    static let challenge = "v2/rwsca/challenge"
    static let register = "v2/rwsca/register"
    static let startPinSession = "v2/rwsca/startPinSession"
    static let initializePinAndStartPinSession = "v2/rwsca/initializePinAndStartPinSession"
    static let createKeys = "v2/rwsca/createKeys"
    static let signData = "v2/rwsca/signData"
    static let deleteAccount = "v2/rwsca/deleteAccount"
    static let wiMetaData = "v2/rwsca/wiMetaData"
  }

  enum JWEType {
    static let pinSignature = "rwsca-pin-signature+jwe"
    static let pinPublicKey = "rwsca-pin-pubk+jwe"
    static let pinSessionTokenResponse = "rwsca-pin-session-token-response+jwe"
    static let pinSessionTokenRequest = "rwsca-pin-session-token-request+jwe"
  }

  enum Header {
    static let contentType = "Content-Type"
    static let authChallenge = "auth-challenge"
    static let signatureInput = "Signature-Input"
    static let signature = "Signature"
    static let mdvmToken = "mdvm-token"
    static let rwscaAccountId = "rwsca-account-id"
    static let contentDigest = "Content-Digest"

    enum Method {
      static let post = "POST"
      static let delete = "DELETE"
    }

    enum ContentType {
      static let json = "application/json"
    }
  }

  enum Signature {
    static let nameAuthSig = "rwsca-auth-sig"
    static let namePinSig = "rwsca-pin-sig"
    static let nameResponseSig = "rwsca-resp-sig"
    static let keyID = "wi-mdvm-auth-key"
    static let keyIDPin = "wi-rwsca-pin-key"
    static let algorithm = "ecdsa-p256-sha256"
    static let registerFields = [
      "@method",
      "@path",
      "auth-challenge",
      "mdvm-token"
    ]
    static let startPinSessionFields = [
      "@method",
      "@path",
      "content-digest",
      "rwsca-account-id",
      "auth-challenge",
      "mdvm-token"
    ]
    static let initializePinAndStartPinSessionFields = [
      "@method",
      "@path",
      "content-digest",
      "rwsca-account-id",
      "auth-challenge",
      "mdvm-token"
    ]
    static let createKeysFields = [
      "@method",
      "@path",
      "content-digest",
      "rwsca-account-id",
      "auth-challenge",
      "mdvm-token"
    ]
    static let signDataFields = [
      "@method",
      "@path",
      "content-digest",
      "rwsca-account-id",
      "auth-challenge",
      "mdvm-token"
    ]
    static let deleteAccountFields = [
      "@method",
      "@path",
      "rwsca-account-id",
      "auth-challenge",
      "mdvm-token"
    ]
  }
}
