//
//  AppRoute+PresentationEntry.swift
//  logic-ui
//
//  Created by Ameen Qadri on 17.11.26.
//

import logic_business
import logic_core
import logic_api

public extension AppRoute {

  static func presentationEntry(
    presentationCoordinator: RemoteSessionCoordinator,
    originator: AppRoute,
    prefsController: PrefsController
  ) -> AppRoute {
    guard let lockedPinResponse = lockedWalletPinResponse(prefsController: prefsController) else {
      return .featurePresentationModule(
        .presentationRPInfo(
          presentationCoordinator: presentationCoordinator,
          originator: originator
        )
      )
    }
    return .featurePresentationModule(
      .pinRetryCounterView(
        config: UIConfig.InvalidPinRetryMessageConfig(
          mainTitle: .walletPinMultipleWrongEntry,
          retryMessage: .walletPinTryAgainIn,
          primaryButtonTitle: .walletPinForgotten,
          remoteSessionCoordinator: presentationCoordinator,
          invalidPasswordResponse: lockedPinResponse
        )
      )
    )
  }

  private static func lockedWalletPinResponse(prefsController: PrefsController) -> InvalidPasswordResponse? {
    guard let response = prefsController.getObject(forKey: .invalidPinResponse, as: InvalidPasswordResponse.self),
          response.isBlocked || response.tryAllowedAfter?.isInFuture() == true
    else { return nil }
    return response
  }
}
