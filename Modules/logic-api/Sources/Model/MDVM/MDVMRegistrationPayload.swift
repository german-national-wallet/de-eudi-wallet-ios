//
//  MDVMRegistrationPayload.swift
//  logic-api
//

import Foundation

public struct MDVMRegistrationPayload: Encodable, Equatable {
  public let wiDeviceClass: MDVMDeviceClass
  public let wiMDVMAuthPubk: String
  public let papDeviceCheckAttestation: String
  public let papDeviceCheckAssertion: String
  public let wiRASPSymkKid: String?
  public let wiRASPResponse: String?

  enum CodingKeys: String, CodingKey {
    case wiDeviceClass = "wi_device_class"
    case wiMDVMAuthPubk = "wi_mdvm_auth_pubk"
    case papDeviceCheckAttestation = "pap_devicecheck_attestation"
    case papDeviceCheckAssertion = "pap_devicecheck_assertion"
    case wiRASPSymkKid = "wi_rasp_symk_kid"
    case wiRASPResponse = "wi_rasp_response"
  }

  public init(
    wiDeviceClass: MDVMDeviceClass,
    wiMDVMAuthPubk: String,
    papDeviceCheckAttestation: String,
    papDeviceCheckAssertion: String,
    wiRASPSymkKid: String? = nil,
    wiRASPResponse: String? = nil
  ) {
    self.wiDeviceClass = wiDeviceClass
    self.wiMDVMAuthPubk = wiMDVMAuthPubk
    self.papDeviceCheckAttestation = papDeviceCheckAttestation
    self.papDeviceCheckAssertion = papDeviceCheckAssertion
    self.wiRASPSymkKid = wiRASPSymkKid
    self.wiRASPResponse = wiRASPResponse
  }
}
