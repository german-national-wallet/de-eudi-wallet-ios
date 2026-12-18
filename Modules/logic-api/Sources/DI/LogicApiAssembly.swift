/*
 * Copyright (c) 2023 European Commission
 *
 * Licensed under the EUPL, Version 1.2 or - as soon they will be approved by the European
 * Commission - subsequent versions of the EUPL (the "Licence"); You may not use this work
 * except in compliance with the Licence.
 *
 * You may obtain a copy of the Licence at:
 * https://joinup.ec.europa.eu/software/page/eupl
 *
 * Unless required by applicable law or agreed to in writing, software distributed under
 * the Licence is distributed on an "AS IS" basis, WITHOUT WARRANTIES OR CONDITIONS OF
 * ANY KIND, either express or implied. See the Licence for the specific language
 * governing permissions and limitations under the Licence.
 */
import logic_business
import Swinject

public final class LogicApiAssembly: Assembly {

  public init() {}

  public func assemble(container: Container) {
    container.register(NetworkConnectivityMonitor.self) { _ in
      NetworkConnectivityMonitorImpl()
    }
    .inObjectScope(ObjectScope.container)

    container.register(NetworkManager.self) { r in
      NetworkManagerImpl(
        baseHost: r.force(ConfigLogic.self).walletHostUrl,
        logger: r.force(Logging.self),
        connectivityMonitor: r.force(NetworkConnectivityMonitor.self),
        debugConfigController: r.force(DebugConfigController.self)
      )
    }
    .inObjectScope(ObjectScope.transient)

    container.register(MDVMRepository.self) { r in
      MDVMRepositoryImpl(
        networkManager: r.force(NetworkManager.self),
        httpSignatureService: r.force(HTTPSignatureService.self),
        secureEnclaveController: r.force(SecureEnclaveController.self),
        responseSignatureVerifier: r.force(HTTPResponseSignatureVerifier.self),
        logger: r.force(Logging.self)
      )
    }
    .inObjectScope(ObjectScope.transient)

    container.register(RWSCARepository.self) { r in RWSCARepositoryImpl(
      networkManager: r.force(NetworkManager.self),
      httpSignatureService: r.force(HTTPSignatureService.self),
      secureEnclaveController: r.force(SecureEnclaveController.self),
      responseSignatureVerifier: r.force(HTTPResponseSignatureVerifier.self),
      logger: r.force(Logging.self))
    }
    /// Singleton to hold rwsca public key in-memory during app run
    .inObjectScope(ObjectScope.container)

    container.register(HTTPSignatureService.self) { _ in
      HTTPSignatureServiceImpl()
    }
    .inObjectScope(ObjectScope.transient)

    container.register(HTTPResponseSignatureVerifier.self) { r in
      HTTPResponseSignatureVerifierImpl(
        revocationChecker: r.force(CertificateRevocationChecking.self),
        signingPolicies: r.force(ConfigLogic.self).appBuildVariant == .PROD
          ? ResponseSigningPolicy.prod
          : ResponseSigningPolicy.test,
        logger: r.force(Logging.self)
      )
    }
    .inObjectScope(ObjectScope.container)

    container.register(WalletPinRepository.self) { r in
      WalletPinRepositoryImpl(secureEnclaveController: r.force(SecureEnclaveController.self))
    }
  }
}
