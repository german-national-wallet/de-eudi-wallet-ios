//
//  RASPManager.swift
//  logic-rasp
//

import Foundation

public protocol RASPManager {
  func challenge(_ challenge: String) -> String?
}
