//
//  CredentialDetailViewModel.swift
//  feature-dashboard
//
import Foundation
import logic_ui
import logic_core
import logic_resources
import feature_startup
import feature_common
import logic_business
import logic_api
import logic_analytics

@Copyable
struct UserProfileState: ViewState {
  let document: DocClaimsDecodable
}

final class CredentialDetailViewModel<Router: RouterHost>: ViewModel<Router, UserProfileState> {
  private let interactor: DashboardInteractor
  private let deepLinkController: DeepLinkController
  private let pidRevokeInteractor: PIDRevokeInteractor
  private let connectivityMonitor: NetworkConnectivityMonitor
  private let analyticsController: AnalyticsController

  @Published var documentName: String = ""
  @Published var validityDate: String = ""
  @Published var documentIssuanceDate: String = ""
  @Published var isErrorPopupVisible = false
  @Published var isDeleteConfirmationVisible = false
  @Published var noInternetDialog = NoInternetDialogState()
  var errorPopupViewModel = ConfirmationPopupViewModel()

  init(
    router: Router,
    interactor: DashboardInteractor,
    document: DocClaimsDecodable,
    deepLinkController: DeepLinkController,
    pidRevokeInteractor: PIDRevokeInteractor,
    connectivityMonitor: NetworkConnectivityMonitor,
    analyticsController: AnalyticsController
  ) {
    self.interactor = interactor
    self.deepLinkController = deepLinkController
    self.pidRevokeInteractor = pidRevokeInteractor
    self.connectivityMonitor = connectivityMonitor
    self.analyticsController = analyticsController

    super.init(
      router: router,
      initialState: .init(
        document: document
      )
    )
    setData()
  }
  
  func viewProfileDetailTapped() {
    router.push(with: .featureDashboardModule(.personalDetail(viewState.document)))
  }

  func viewIssuerDetailTapped() {
    guard !isCredentialPID() else {
      router.push(with: .featureIssuanceModule(.pidIssuerDetailsView))
      return
    }
    let doc = viewState.document
    let issuerHost = doc.credentialIssuerIdentifier.flatMap { URL(string: $0)?.host } ?? ""
    router.push(
      with: .featureIssuanceModule(
        .documentIssuerDetailsView(
          issuerURL: doc.credentialIssuerIdentifier,
          credentialConfigurationId: doc.configurationIdentifier,
          issuerName: doc.issuerName.isEmpty ? issuerHost : doc.issuerName,
          issuerLogoURL: doc.issuerLogo?.absoluteString
        )
      )
    )
  }
  
  func setData() {
    let doc = viewState.document
    setIssuerName(doc)
    Task { await loadCredentialDates() }
  }

  func loadCredentialDates() async {
    let dates = await interactor.getWalletKitController().credentialDates(for: viewState.document)
    documentIssuanceDate = dates.issuedAt?.formatDate(format: "dd.MM.yyyy") ?? ""
    validityDate = dates.expiresAt?.formatDate(format: "dd.MM.yyyy") ?? ""
  }
  
  private func setIssuerName(_ doc: DocClaimsDecodable) {
    if isCredentialPID() {
      self.documentName = LocalizableStringKey.dashboardCardTitle.toString
    } else {
      self.documentName = doc.display?.first?.name ?? ""
    }
  }
  
  func isCredentialPID() -> Bool {
    let rawValue = viewState.document.documentTypeIdentifier.rawValue
    return DocumentTypeIdentifier(rawValue: rawValue) == .mDocPid || DocumentTypeIdentifier(rawValue: rawValue) == .sdJwtPid
  }

  func deleteButtonTapped() {
    isDeleteConfirmationVisible = true
  }

  private func presentBackendErrorPopup(_ error: BackendError) {
    errorPopupViewModel.configure(
      backendError: error,
      onLogConsent: analyticsController.sendRecentLogs(traceID:)
    ) { [weak self] in
      self?.isErrorPopupVisible = false
    }
    isErrorPopupVisible = true
  }

  private func presentMDVMErrorPopup(_ error: MDVMError) {
    errorPopupViewModel.configure(
      mdvmError: error,
      onLogConsent: analyticsController.sendRecentLogs(traceID:)
    ) { [weak self] in
      self?.isErrorPopupVisible = false
    }
    isErrorPopupVisible = true
  }

  func deleteCredential() async throws {
    do {
      if isCredentialPID() {
        try await pidRevokeInteractor.deletePIDFromWallet()
      } else {
        try await interactor.deleteDocument(with: viewState.document.id)
      }
    } catch where isCredentialPID() && connectivityMonitor.isNoInternet(error) {
      noInternetDialog.present(
        retry: { [weak self] in
          Task { try await self?.deleteCredential() }
        },
        cancel: {}
      )
      return
    } catch let error as MDVMError where error.isBlocking {
      return
    } catch let error as MDVMError {
      presentMDVMErrorPopup(error)
      return
    } catch let error as BackendError {
      presentBackendErrorPopup(error)
      return
    } catch {
      errorPopupViewModel.configureDefaultError { [weak self] in
        self?.isErrorPopupVisible = false
      }
      isErrorPopupVisible = true
      return
    }

    let additionalDocs = try interactor.getAdditionalDocuments() ?? []
    let pidDoc = try interactor.getPIDDocument()
    let isWalletEmpty = additionalDocs.isEmpty && pidDoc == nil

    if isWalletEmpty {
      await resetToStartup()
    } else {
      router.pop()
    }
  }

  private func resetToStartup() async {
      await deepLinkController.setDeeplinkFlowFlag(false)
      router.popTo(with: .featureStartupModule(.startup))
  }
}
