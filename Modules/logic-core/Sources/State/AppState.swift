//
//  AppState.swift
//  logic-core
//

import Combine
import logic_api

public class AppState: ObservableObject {
  public static let shared = AppState()
  @Published public var useSimulatedEIDCard: Bool = false
  /// Set by the MDVM flows on a fixable rejection (`isUpdateRequired`), drives the update required blocking screen
  @Published public var updateRequiredError: MDVMError?
  /// Set by the MDVM flows on a non-fixable rejection (`isDeviceBlocked`), drives the device blocked screen.
  /// Not persisted: the wallet is wiped and a relaunch starts a clean onboarding where MDVM rejects the device again
  @Published public var deviceBlockedError: MDVMError?
  private init() {}
}
