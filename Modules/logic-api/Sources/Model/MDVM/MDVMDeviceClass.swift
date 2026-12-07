//
//  MDVMDeviceClass.swift
//  logic-api
//

import Foundation

public struct MDVMDeviceClass: Encodable, Equatable {
  public let systemVersion: String
  public let model: String
  public let hardwareModel: String
  public let osVersion: String
  public let appVersion: String
  public let appBuild: String

  public init(
    systemVersion: String,
    model: String,
    hardwareModel: String,
    osVersion: String,
    appVersion: String,
    appBuild: String
  ) {
    self.systemVersion = systemVersion
    self.model = model
    self.hardwareModel = hardwareModel
    self.osVersion = osVersion
    self.appVersion = appVersion
    self.appBuild = appBuild
  }
}
