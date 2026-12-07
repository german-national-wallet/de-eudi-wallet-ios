//
//  IssuerRegistrationInteractor.swift
//  feature-issuance
//
//  Created by Pankaj Sachdeva on 22.11.26.
//

import Foundation
import logic_core

protocol IssuerRegistrationInteractor {
  func issuerRegistration(issuerURL: String, credentialConfigurationId: String) async -> WrpRegistrationPolicy?
}

final class IssuerRegistrationInteractorImpl: IssuerRegistrationInteractor {

  private let walletController: WalletKitController

  init(walletController: WalletKitController) {
    self.walletController = walletController
  }

  func issuerRegistration(issuerURL: String, credentialConfigurationId: String) async -> WrpRegistrationPolicy? {
    await walletController.issuerRegistration(issuerURL: issuerURL, credentialConfigurationId: credentialConfigurationId)
  }
}
