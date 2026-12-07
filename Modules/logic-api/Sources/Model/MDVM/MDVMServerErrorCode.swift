//
//  MDVMServerErrorCode.swift
//  logic-api
//

public enum MDVMServerErrorCode {
  public static let iosAttestationFailure = "IOS_ATTESTATION_FAILURE"
  public static let revoked = "ACCOUNT_REVOKED"
  public static let accountNotFound = "ACCOUNT_NOT_FOUND"
  public static let outdatedAppVersion = "OUTDATED_APP_VERSION"
}
