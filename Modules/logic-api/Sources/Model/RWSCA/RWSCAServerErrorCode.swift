//
//  RWSCAServerErrorCode.swift
//  logic-api
//

public enum RWSCAServerErrorCode {
  public static let pinAlreadyInitialized = "PIN_ALREADY_INITIALIZED"
  public static let pinNotInitialized = "PIN_NOT_INITIALIZED"
  public static let accountLocked = "ACCOUNT_LOCKED"
  public static let pinVerificationFailed = "PIN_VERIFICATION_FAILED"
  public static let accountUnknown = "ACCOUNT_UNKNOWN"
  public static let accountRevoked = "ACCOUNT_REVOKED"
  public static let authVerificationFailed = "AUTH_VERIFICATION_FAILED"
  public static let signatureVerificationFailure = "SIGNATURE_VERIFICATION_FAILURE"
  public static let malformedPinPubKey = "MALFORMED_PIN_PUB_KEY"
  public static let unknownEncryptionKid = "UNKNOWN_ENCRYPTION_KID"
}
