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
import Foundation
import logic_core
import logic_business
import logic_resources
import logic_ui

public struct DocumentOfferUIModel: Sendable {

  public let issuerName: String
  public let issuerLogo: URL?
  public let txCode: TxCode?
  public let uiOffers: [UIOffer]
  public let docOffers: [OfferedDocModel]
  public let registration: WrpRegistrationPolicy?

  public init(
    issuerName: String,
    issuerLogo: URL?,
    txCode: TxCode?,
    uiOffers: [UIOffer],
    docOffers: [OfferedDocModel],
    registration: WrpRegistrationPolicy? = nil
  ) {
    self.issuerName = issuerName
    self.issuerLogo = issuerLogo
    self.txCode = txCode
    self.uiOffers = uiOffers
    self.docOffers = docOffers
    self.registration = registration
  }

  public var issuerTradeName: String {
    guard let tradeName = registration?.name, !tradeName.isEmpty else { return issuerName }
    return tradeName
  }
}

public extension DocumentOfferUIModel {
  /// Background color for the offered credential, derived from the offer's display
  /// metadata (falls back to a deterministic color), mirroring the issued-document card.
  var backgroundColor: Color {
    guard let docOffer = docOffers.first else {
      return DSColor.colorPID
    }
    return DSColor.getBackgroundColorForCredential(
      display: docOffer.displayMetadata,
      id: docOffer.credentialConfigurationIdentifier
    )
  }

  var credentialLogoUrl: String? {
    docOffers.first?.credentialLogoUrl
  }
}

public extension DocumentOfferUIModel {
  struct UIOffer: Identifiable, Sendable {

    @EquatableNoop
    public var id: String
    public let listItem: ListItemData
    public let documentName: String

    public init(
      id: String = UUID().uuidString,
      listItem: ListItemData,
      documentName: String
    ) {
      self.id = id
      self.documentName = documentName
      self.listItem = listItem
    }
  }
}

public extension DocumentOfferUIModel {
  struct TxCode: Sendable {

    let isRequired: Bool
    let codeLength: Int

    public init(isRequired: Bool, codeLenght: Int) {
      self.isRequired = isRequired
      self.codeLength = codeLenght
    }
  }
}

public extension DocumentOfferUIModel {
  static func mock() -> DocumentOfferUIModel {
    return .init(
      issuerName: LocalizableStringKey.unknownIssuer.toString,
      issuerLogo: nil,
      txCode: nil,
      uiOffers: [
        .init(
          id: UUID().uuidString,
          listItem: .init(mainText: .custom("Document Name")),
          documentName: "Document Name"
        ),
        .init(
          id: UUID().uuidString,
          listItem: .init(mainText: .custom("Document Name")),
          documentName: "Document Name"
        ),
        .init(
          id: UUID().uuidString,
          listItem: .init(mainText: .custom("Document Name")),
          documentName: "Document Name"
        ),
        .init(
          id: UUID().uuidString,
          listItem: .init(mainText: .custom("Document Name")),
          documentName: "Document Name"
        ),
        .init(
          id: UUID().uuidString,
          listItem: .init(mainText: .custom("Document Name")),
          documentName: "Document Name"
        )
      ],
      docOffers: []
    )
  }
}

extension OfferedIssuanceModel {
  func transformToDocumentOfferUi() -> DocumentOfferUIModel {
    return self.docModels.transformToDocumentOfferUi(
      issuerName: self.issuerName,
      issuerLogo: self.issuerLogoUrl,
      codeRequired: self.isTxCodeRequired,
      codeLength: self.txCodeSpec?.length ?? 0,
      registration: self.wrpVciRegistrationPolicy
    )
  }
}

private extension Array where Element == OfferedDocModel {
  func transformToDocumentOfferUi(
    issuerName: String,
    issuerLogo: String?,
    codeRequired: Bool,
    codeLength: Int,
    registration: WrpRegistrationPolicy?
  ) -> DocumentOfferUIModel {

    var offers: [DocumentOfferUIModel.UIOffer] = []

    self.forEach { doc in
      offers.append(
        .init(
          listItem: .init(mainText: .custom(doc.displayName)),
          documentName: doc.displayName
        )
      )
    }

    var issuerRemoteImage: URL? {
      guard let issuerLogo = issuerLogo else { return nil }
      return URL(string: issuerLogo)
    }

    return .init(
      issuerName: issuerName,
      issuerLogo: issuerRemoteImage,
      txCode: codeRequired ? .init(isRequired: codeRequired, codeLenght: codeLength): nil,
      uiOffers: offers,
      docOffers: self,
      registration: registration
    )
  }
}
