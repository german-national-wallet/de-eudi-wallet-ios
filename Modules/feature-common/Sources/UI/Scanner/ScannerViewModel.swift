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
import AVFoundation
import logic_ui
import logic_core
import logic_resources
import logic_business

@Copyable
public struct ScannerState: ViewState {

  let config: ScannerUiConfig
  let error: LocalizableStringKey?
  let showInformativeText: Bool
  let informativeTest: LocalizableStringKey
  let allowScanning: Bool

  var title: LocalizableStringKey {
    return config.flow.title
  }

  var caption: LocalizableStringKey {
    return config.flow.caption
  }
}

public final class ScannerViewModel<Router: RouterHost>: ViewModel<Router, ScannerState> {

  private let interactor: ScannerInteractor
  private let deepLinkController: DeepLinkController
  private let prefsController: PrefsController

  public init(
    config: any UIConfigType,
    router: Router,
    interactor: ScannerInteractor,
    deepLinkController: DeepLinkController,
    prefsController: PrefsController
  ) {
    guard let config = config as? ScannerUiConfig else {
      fatalError("ScannerViewModel:: Invalid configuraton")
    }
    self.interactor = interactor
    self.deepLinkController = deepLinkController
    self.prefsController = prefsController
    super.init(
      router: router,
      initialState: .init(
        config: config,
        error: nil,
        showInformativeText: false,
        informativeTest: config.flow.informativeText,
        allowScanning: true
      )
    )
  }

  func onResult(scanResult: String) {
    guard viewState.allowScanning else { return }
    setState { $0.copy(allowScanning: false) }
    Task {

      let isValid = await Task.detached { () -> Bool in
        return await self.interactor.validateForm(
          form: .init(
            inputs: [
              [
                Rule.ValidateUrl(
                  errorMessage: "",
                  shouldValidateHost: false,
                  shouldValidatePath: false
                )
              ]: scanResult
            ]
          )
        ).isValid
      }.value

      if isValid, let link = supportedLink(for: scanResult) {
        setState { $0.copy(showInformativeText: false) }
        await self.onScanResultValidated(scanResult: scanResult, action: link.action)
      } else {
        setState {
          $0.copy(
            showInformativeText: true,
            allowScanning: true
          )
        }
      }
    }
  }

  func onError() {
    setState {
      $0.copy(error: .cameraError)
    }
  }

  func onErrorClick() {
    UIApplication.shared.openAppSettings()
  }

  func onSceneActive() {
    guard viewState.error != nil,
          AVCaptureDevice.authorizationStatus(for: .video) == .authorized
    else { return }
    setState { $0.copy(error: nil) }
  }

  private func supportedLink(for scanResult: String) -> DeepLink.Executable? {
    guard let url = URL(string: scanResult),
          let link = deepLinkController.hasDeepLink(url: url)
    else { return nil }
    return switch link.action {
    case .openid4vp, .haip_vp, .credential_offer, .haip_vci: link
    case .external: nil
    }
  }

  private func onScanResultValidated(scanResult: String, action: DeepLink.Action) async {
    switch action {
    case .openid4vp, .haip_vp:
      router.push(
        with: .presentationEntry(
          presentationCoordinator: await interactor.startCrossDevicePresentation(scanResult: scanResult),
          originator: .featureDashboardModule(.dashboard),
          prefsController: prefsController
        )
      )
    case .credential_offer, .haip_vci:
      router.push(
        with: .featureIssuanceModule(
          .credentialOfferConsentView(
            config: UIConfig.Generic(
              arguments: ["uri": scanResult],
              navigationSuccessType: .popTo(.featureDashboardModule(.dashboard)),
              navigationCancelType: .pop
            )
          )
        )
      )
    case .external:
      break
    }
  }

  func pop() {
    router.pop()
  }
}
