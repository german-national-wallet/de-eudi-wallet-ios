//
//  ConsentViewModel.swift
//  feature-presentation
//
import Foundation
import logic_ui
import logic_core
import logic_analytics
import feature_common
import logic_resources
import feature_issuance

struct ConsentItem {
  let docId: String
  let title: String
  let description: String
}

struct ConsentItemGroup: Identifiable {
  let credentialTitle: String
  let credentialID: String
  let items: [ConsentItem]
  var issuerName: String = ""
  var display: [DisplayMetadata]?
  var isPID: Bool = false
  var totalClaimCount: Int?

  var logoURL: String? { display?.first?.logo?.urlString }

  var id: String { credentialID }
}

final class ConsentViewModel<Router: RouterHost>: PresentationRequestBaseViewModel<Router> {
  @Published var consentItems: [ConsentItem] = []
  @Published var consentItemGroups: [ConsentItemGroup] = []
  @Published var isConfirmationPopupVisible = false
  @Published var reportURL: URL?

  private let openURL: @MainActor (URL) -> Void

  private let relyingParty: String

  init(
    router: Router,
    interactor: PresentationInteractor,
    pinSessionInteractor: PinSessionInteractor,
    analyticsController: AnalyticsController,
    errorHandler: PresentationErrorHandler,
    originator: AppRoute,
    relyingParty: String,
    openURL: @escaping @MainActor (URL) -> Void = { UIApplication.shared.open($0) }
  ) {
    self.openURL = openURL
    self.relyingParty = relyingParty
    super.init(
      router: router,
      interactor: interactor,
      pinSessionInteractor: pinSessionInteractor,
      analyticsController: analyticsController,
      errorHandler: errorHandler,
      originator: originator
    )
  }
  
  override func doWork() async {
    self.onStartLoading()

    let result = await Task.detached { () -> Result<OnlineAuthenticationRequestSuccessModel, Error> in
      return await self.interactor.onDeviceEngagement()
    }.value

    switch result {
    case .success(let authenticationRequest):
      reportURL = authenticationRequest.supervisoryAuthorityURI
      var groups: [ConsentItemGroup] = []
      for requestDataCell in authenticationRequest.requestDataCells {
        let summary = await interactor.getCredentialSummary(documentID: requestDataCell.section.id)
        groups.append(ConsentItemGroup(
          credentialTitle: requestDataCell.section.title,
          credentialID: requestDataCell.section.id,
          items: makeConsentItems(for: requestDataCell, claimLabels: summary?.claimLabels ?? .empty),
          issuerName: summary?.isPID == true ? LocalizableStringKey.pidCredentialSubline.toString : summary?.issuerName ?? "",
          display: summary?.display,
          isPID: summary?.isPID ?? false,
          totalClaimCount: summary?.claimCount
        ))
      }
      consentItemGroups = groups
      consentItems = consentItemGroups.flatMap(\.items)
      
      self.onReceivedItems(
        with: authenticationRequest.requestDataCells,
        title: .requestDataTitle(
          [authenticationRequest.relyingParty]
        ),
        relyingParty: .custom(authenticationRequest.relyingParty),
        isTrusted: authenticationRequest.isTrusted
      )
      self.onPresentationDoWorkSuccess()
    case .failure(let error):
      presentError(errorHandler.handle(error, originator: getOriginator(), retryAction: .init(action: { [weak self] in
        Task { await self?.doWork() }
      })))
    }
  }
  
  override func getSuccessRoute() -> AppRoute? {
    return switch interactor.getCoordinator() {
    case .success(let remoteSessionCoordinator):
        .featurePresentationModule(
          .presentationLoader(
            relyingParty: getRelyingParty().toString,
            relyingPartyIsTrusted: getRelyingPartyIsTrusted(),
            presentationCoordinator: remoteSessionCoordinator,
            originator: getOriginator(),
            items: viewState.items.filterSelectedRows(), dataUiItems: viewState.items
          )
        )
    case .failure: nil
    }
  }
  
  override func getPinRoute() -> AppRoute? {
    return switch interactor.getCoordinator() {
    case .success(let remoteSessionCoordinator):
        .featurePresentationModule(
          .showPinView(
              config: UIConfig.Biometry(
                navigationTitle: .enterPassword,
                caption: .requestDataShareBiometryCaption,
                primaryButtonTitle: .pidPresentationWalletPinEntryPrimButton,
                quickPinOnlyCaption: .space,
                navigationSuccessType: .push(
                  .featurePresentationModule(
                    .presentationLoader(
                      relyingParty: getRelyingParty().toString,
                      relyingPartyIsTrusted: getRelyingPartyIsTrusted(),
                      presentationCoordinator: remoteSessionCoordinator,
                      originator: getOriginator(),
                      items: viewState.items.filterSelectedRows(), dataUiItems: viewState.items
                    )
                  )
                ),
                navigationErrorScreen: nil,
                navigationBackType: .pop,
                isPreAuthorization: false,
                shouldInitializeBiometricOnCreate: true,
                invalidPinTitle: .invalidQuickPin,
                pinScreenType: .verifyWalletPinFlow,
                imageIcon: Theme.shared.image.setupWalletPin,
                items: viewState.items
              ),
              presentationCoordinator: remoteSessionCoordinator
            )
        )
    case .failure: nil
    }
  }
  
  func onDecline() {
    isConfirmationPopupVisible = true
  }

  func confirmDecline() {
    analyticsController.endTrace(
      finalAttributes: [AnalyticsConstants.TraceAttribute.status: AnalyticsConstants.TraceStatus.declined],
      errorDescription: nil
    )
    Task {
      if let redirectURL = await self.interactor.onRejectRequest() {
        self.openURL(redirectURL)
      }
    }
    router.popTo(with: getPopRoute() ?? .featureDashboardModule(.dashboard))
    isConfirmationPopupVisible = false
  }

  func reportSuspicion() {
    guard let reportURL else { return }
    UIApplication.shared.open(reportURL)
  }

  override func onErrorDialogDismiss() {
    isConfirmationPopupVisible = false
  }

  override func presentError(_ presentation: PresentationErrorPresentation) {
    setState { $0.copy(isLoading: false, initialized: true) }
    super.presentError(presentation)
  }
  
  nonisolated private static func getLocalizedFieldName(_ fieldName: String) -> String {
    // Map backend field names to localization keys
    switch fieldName.lowercased() {
    case "birth_date", "birthdate", "date_of_birth":
      return LocalizableStringKey.dateOfBirth.toString
    case "first_name", "given_name", "givennames":
      return LocalizableStringKey.givenName.toString
    case "last_name", "family_name", "familyname", "surname":
      return LocalizableStringKey.familyName.toString
    case "place_of_birth", "birth_place":
      return LocalizableStringKey.placeOfBirth.toString
    case "nationality", "nationalities":
      return LocalizableStringKey.nationality.toString
    case "issuing_country", "country":
      return LocalizableStringKey.issuingCountry.toString
    case "valid_until", "expiry_date", "exp":
      return LocalizableStringKey.validInUntil.toString
    case "created_at", "iat", "issuance_date":
      return LocalizableStringKey.createdOn.toString
    case "age_in_years", "age":
      return LocalizableStringKey.ageInYears.toString
    case "birth_year":
      return LocalizableStringKey.birthYear.toString
    case "age_equal_or_over":
      return LocalizableStringKey.ageEqualOrOver.toString
    case "issuing_authority", "authority":
      return LocalizableStringKey.issuingAuthority.toString
    case "address":
      return LocalizableStringKey.address.toString
    case "title":
      return LocalizableStringKey.title.toString
    case "name":
      return LocalizableStringKey.name.toString
    case "resident_country":
      return LocalizableStringKey.eIDAttributeResidentCountry.toString
    case "resident_postal_code":
      return LocalizableStringKey.eIDAttributeResidentPostal.toString
    case "resident_city":
      return LocalizableStringKey.eIDAttributeResidentCity.toString
    case "resident_street":
      return LocalizableStringKey.eIDAttributeResidentStreet.toString
    default:
      // If no mapping found, try to use the dynamic localization system
      return LocalizableStringKey.dynamic(key: fieldName).toString
    }
  }

  // An mdoc discloses whole top-level data elements, so a nested one (e.g. mDL `driving_privileges`) is one row
  // with its value laid out as on the credential detail screen, instead of a row per leaf.
  private func makeConsentItems(for requestDataCell: RequestDataUiModel, claimLabels: ClaimDisplayNames) -> [ConsentItem] {
    let sectionId = requestDataCell.section.id
    let formatter = ClaimValueFormatter(
      claimLabels: claimLabels,
      dateFormat: "dd MMM yyyy",
      fallbackLabel: { Self.getLocalizedFieldName($0) }
    )
    return requestDataCell.section.listItems.flatMap { item -> [ConsentItem] in
      guard
        case .nested = item,
        let element = mdocElement(for: item, in: requestDataCell.mdocElements)
      else {
        return flattenConsentItems([item], sectionId: sectionId)
      }
      return [
        .init(
          docId: sectionId,
          title: claimLabels.name(for: element.path) ?? Self.getLocalizedFieldName(item.title),
          description: formatter.formattedValue(of: element)
        )
      ]
    }
  }

  private func mdocElement(for item: ExpandableListItem<DocumentElementClaim>, in elements: [DocClaim]) -> DocClaim? {
    guard let leafPath = firstLeaf(of: item)?.path else { return nil }
    return elements.first { !$0.path.isEmpty && leafPath.starts(with: $0.path) }
  }

  private func firstLeaf(of item: ExpandableListItem<DocumentElementClaim>) -> DocumentElementClaim? {
    switch item {
    case .single(let data): data.domainModel
    case .nested(let data): data.expanded.lazy.compactMap(firstLeaf).first
    }
  }

  private func flattenConsentItems<T: Sendable>(
    _ items: [ExpandableListItem<T>],
    sectionId: String, title: String = ""
  ) -> [ConsentItem] {
    items.flatMap { item -> [ConsentItem] in
      switch item {
      case .single:
        return [
          .init(
            docId: sectionId,
            title: Self.getLocalizedFieldName(item.title),
            description: item.mainText.toString
          )
        ]
      case .nested(let nested):
        return flattenConsentItems(nested.expanded, sectionId: sectionId, title: Self.getLocalizedFieldName(item.title))
      }
    }
  }
}
