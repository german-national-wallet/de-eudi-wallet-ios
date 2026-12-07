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
    setExpirationDate(doc)
    setIssuanceDate(createdDate: doc.createdAt)
    if isCredentialPID() {
      Task { await setRefreshTokenExpiryDate(documentId: doc.id) }
    }
  }

  func setRefreshTokenExpiryDate(documentId: String) async {
    guard let expiry = await interactor.getWalletKitController().refreshTokenExpiryDate(documentId: documentId) else {
      return
    }
    validityDate = expiry.formatDate(format: "dd.MM.yyyy")
  }
  
  private func setIssuerName(_ doc: DocClaimsDecodable) {
    if isCredentialPID() {
      self.documentName = LocalizableStringKey.dashboardCardTitle.toString
    } else {
      self.documentName = doc.display?.first?.name ?? ""
    }
  }
  
  private func setExpirationDate(_ doc: DocClaimsDecodable) {
    if let expirationDate = doc.docClaims.first(where: { $0.name == "exp" || $0.name == "expiry_date" })?.dataValue.displayString {
      if let date = Date.convertISO8601String(expirationDate) {
        validityDate = date
      } else {
        validityDate = expirationDate
      }
    } else if !isCredentialPID(), let validUntil = doc.validUntil {
      validityDate = validUntil.formatDate(format: "dd.MM.yyyy")
    }
  }
  
  func isCredentialPID() -> Bool {
    let rawValue = viewState.document.documentTypeIdentifier.rawValue
    return DocumentTypeIdentifier(rawValue: rawValue) == .mDocPid || DocumentTypeIdentifier(rawValue: rawValue) == .sdJwtPid
  }

  func deleteButtonTapped() {
    isDeleteConfirmationVisible = true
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
    } catch let error as BackendError {
      errorPopupViewModel.configure(
        backendError: error,
        onLogConsent: analyticsController.sendRecentLogs(traceID:)
      ) { [weak self] in
        self?.isErrorPopupVisible = false
      }
      isErrorPopupVisible = true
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
  
  func setIssuanceDate(createdDate: Date) {
    documentIssuanceDate = createdDate.formatDate(format: "dd.MM.yyyy")
  }
}
