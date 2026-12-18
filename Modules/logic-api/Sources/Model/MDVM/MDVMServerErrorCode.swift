//
//  MDVMServerErrorCode.swift
//  logic-api
//

public enum MDVMServerErrorCode {
  public static let iosAttestationFailure = "IOS_ATTESTATION_FAILURE"
  public static let revoked = "ACCOUNT_REVOKED"
  public static let accountNotFound = "ACCOUNT_NOT_FOUND"
  public static let outdatedAppVersion = "OUTDATED_APP_VERSION"
  public static let outdatedOSVersion = "OUTDATED_OS_VERSION"
  public static let outdatedPatchLevel = "OUTDATED_PATCH_LEVEL"
  public static let deviceVulnerableFixable = "DEVICE_VULNERABLE_FIXABLE"
  public static let deviceVulnerableUnfixable = "DEVICE_VULNERABLE_UNFIXABLE"
  public static let invalidBootloaderState = "INVALID_BOOTLOADER_STATE"
  public static let securityViolation = "SECURITY_VIOLATION"
  public static let challengeVerificationFailure = "CHALLENGE_VERIFICATION_FAILURE"
  public static let challengeExpired = "CHALLENGE_EXPIRED"
  public static let malformedKey = "MALFORMED_KEY"
  public static let skipIntegrityChecksNotAllowed = "SKIP_INTEGRITY_CHECKS_NOT_ALLOWED"
  public static let badRequest = "BAD_REQUEST"
  public static let signatureVerificationFailure = "SIGNATURE_VERIFICATION_FAILURE"
  public static let wrongContentDigest = "WRONG_CONTENT_DIGEST"
  public static let contentLengthExceeded = "CONTENT_LENGTH_EXCEEDED"
  public static let keyAlreadyRegistered = "KEY_ALREADY_REGISTERED"
  public static let internalServerError = "INTERNAL_SERVER_ERROR"
  public static let dbUnavailable = "DB_UNAVAILABLE"
  public static let hsmUnavailable = "HSM_UNAVAILABLE"
}
