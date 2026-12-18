//
//  PersonalDetailViewModel.swift
//  feature-dashboard
//
import Foundation
import logic_ui
import logic_core
import logic_resources
import logic_business
import feature_common

struct PersonalDetailState: ViewState {
  let document: DocClaimsDecodable
  let documentType: DocumentTypeIdentifier
}

final class PersonalDetailViewModel<Router: RouterHost>: ViewModel<Router, PersonalDetailState> {
  private let interactor: DashboardInteractor
  @Published var credentialDetailItems: [ListItem] = []
  private var claimLabels: ClaimDisplayNames = .empty

  init(
    router: Router,
    interactor: DashboardInteractor,
    document: DocClaimsDecodable
  ) {
    self.interactor = interactor

    let raw = document.documentTypeIdentifier.rawValue
    let docType = DocumentTypeIdentifier(rawValue: raw)

    let state = PersonalDetailState(
      document: document,
      documentType: docType
    )

    super.init(
      router: router,
      initialState: state
    )
    
    configureClaimDisplay()

  }
  
  var isPID: Bool {
    viewState.documentType.isPID
  }

  var title: LocalizableStringKey {
    isPID ? .pidPersonalDataTitle : .eaaDetailedDataTitle
  }

  var banner: LocalizableStringKey {
    isPID ? .pidPersonalDataBanner : .eaaDetailedDataBanner
  }

  func configureClaimDisplay() {
    credentialDetailItems = listItems(for: viewState.document.docClaims)
  }

  func loadClaimLabels() async {
    let labels = await interactor.getWalletKitController().claimDisplayNames(documentId: viewState.document.id)
    applyClaimLabels(labels)
  }

  func applyClaimLabels(_ labels: ClaimDisplayNames) {
    guard labels != claimLabels else { return }
    claimLabels = labels
    configureClaimDisplay()
  }

  private var formatter: ClaimValueFormatter {
    ClaimValueFormatter(claimLabels: claimLabels)
  }

  private func listItems(for claims: [DocClaim]) -> [ListItem] {
    claims.sorted { $0.order < $1.order }.flatMap { claim -> [ListItem] in
      let title = formatter.label(for: claim)
      if case .dictionary = claim.dataValue, let children = claim.children, !children.isEmpty {
        return [ListItem(title: title, detail: "", index: claim.order, isSectionHeader: true)] + listItems(for: children)
      }
      // Any other claim is one row. An array lists every element, as Android's CredentialDataTransformer does:
      // scalars one per line (e.g. `nationality: ["DE", "FR"]`), structured elements (e.g. mDL `driving_privileges`)
      // as their `key: value` lines.
      return [ListItem(title: title, detail: formatter.formattedValue(of: claim), index: claim.order)]
    }
  }

  private func convertDEToFullName(code: String) -> String {
    code.uppercased() == "DE" ? "Deutschland" : code
  }
  
  private func parseAgeEqualOrOver(_ ageEqualOrOver: String) -> String {
    let trimmed = ageEqualOrOver.trimmingCharacters(in: CharacterSet(charactersIn: "{}"))
    let pairs = trimmed.split(separator: ",")
    var result = [String]()
    for pair in pairs {
        let keyValue = pair.split(separator: ":").map { $0.trimmingCharacters(in: .whitespaces) }
        if keyValue.count == 2 {
          let value = keyValue[1]=="Y" ? LocalizableStringKey.pidIssuanceDataConsentLabelAgeEqualOrOverYes.toString.capitalized : LocalizableStringKey.pidIssuanceDataConsentLabelAgeEqualOrOverNo.toString.capitalized
          result.append("\(keyValue[0]) \(LocalizableStringKey.years.toString.capitalized): \(value)")
        }
    }
    let res = result.sorted { $0 < $1 }.joined(separator: "\n")
    return res
  }
  
  struct ListItem {
    let title: String
    let detail: String
    let index: Int
    let isSectionHeader: Bool

    init(title: String, detail: String, index: Int, isSectionHeader: Bool = false) {
      self.title = title
      self.detail = detail
      self.index = index
      self.isSectionHeader = isSectionHeader
    }
  }
}
