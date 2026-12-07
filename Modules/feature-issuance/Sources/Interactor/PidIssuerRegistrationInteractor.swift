//
//  PidIssuerRegistrationInteractor.swift
//  feature-issuance
//
//  Created by Ameen Qadri on 05.11.26.
//

import Foundation
import logic_core

protocol PidIssuerRegistrationInteractor {
  func pidIssuerRegistration() async -> WrpRegistrationPolicy?
}

final class PidIssuerRegistrationInteractorImpl: PidIssuerRegistrationInteractor {

  private let walletController: WalletKitController

  init(walletController: WalletKitController) {
    self.walletController = walletController
  }

  func pidIssuerRegistration() async -> WrpRegistrationPolicy? {
    await walletController.pidIssuerRegistration()
  }
}
