//
//  MDVMRenewalPayload.swift
//  logic-api
//

import Foundation

public struct MDVMRenewalPayload: Encodable, Equatable {
  public let wiDeviceClass: MDVMDeviceClass
  public let papDeviceCheckAssertion: String
  public let wiRASPSymkKid: String?
  public let wiRASPResponse: String?

  enum CodingKeys: String, CodingKey {
    case wiDeviceClass = "wi_device_class"
    case papDeviceCheckAssertion = "pap_devicecheck_assertion"
    case wiRASPSymkKid = "wi_rasp_symk_kid"
    case wiRASPResponse = "wi_rasp_response"
  }

  public init(
    wiDeviceClass: MDVMDeviceClass,
    papDeviceCheckAssertion: String,
    wiRASPSymkKid: String? = nil,
    wiRASPResponse: String? = nil
  ) {
    self.wiDeviceClass = wiDeviceClass
    self.papDeviceCheckAssertion = papDeviceCheckAssertion
    self.wiRASPSymkKid = wiRASPSymkKid
    self.wiRASPResponse = wiRASPResponse
  }
}
