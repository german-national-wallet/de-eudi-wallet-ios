//
//  EIDAttribute.swift
//  feature-issuance
//
import Foundation
import AusweisApp2SDKWrapper
import logic_ui
import logic_resources

enum EIDAttribute: String, Equatable, Identifiable {
  case documentType // DG1
  case issuingCountry // DG2
  case validUntil // DG3
  case givenNames // DG4
  case familyName // DG5
  case artisticName // DG6
  case doctoralDegree // DG7
  case dateOfBirth // DG8
  case placeOfBirth // DG9
  case nationality // DG10
  case birthName // DG13
  case address // DG17
  case communityID // DG18
  case residencePermitI // DG19
  case residencePermitII // DG20
  
  case addressVerification
  case ageVerification
  case pseudonym
  case writeAddress
  case writeCommunityID
  case writeResidencePermitI
  case writeResidencePermitII
  case canAllowed
  case pinManagement
  
  var id: String { rawValue }
  
  var displayKey: LocalizableStringKey? {
    switch self {
    case .documentType: return .eIDAttributeDocumentType
    case .issuingCountry: return .eIDAttributeIssuingCountry
    case .validUntil: return .eIDAttributeExpireDate
    case .givenNames: return .eIDAttributeFirstNames
    case .familyName: return .eIDAttributeName
    case .artisticName: return .eIDAttributeArtistName
    case .doctoralDegree: return .eIDAttributeTitle
    case .dateOfBirth: return .eIDAttributeBirthDate
    case .placeOfBirth: return .eIDAttributePlaceOfBirth
    case .nationality: return .eIDAttributeNationality
    case .birthName: return .eIDAttributeBirthName
    case .address: return .eIDAttributeAddress
    case .communityID: return .eIDAttributeCommunityId
    case .residencePermitI: return .eIDAttributeResidencePermitI
    case .residencePermitII: return .eIDAttributeResidencePermitII
    case .addressVerification: return .eIDAttributeAddressVerification
    case .ageVerification: return .eIDAttributeAgeVerification
    case .pseudonym: return .eIDAttributePseudonym
    case .writeAddress, .writeCommunityID, .writeResidencePermitI, .writeResidencePermitII, .canAllowed, .pinManagement:
      return nil
    }
  }
  
  init(_ accessRight: AccessRight) throws {
    switch accessRight {
    case .Address: self = .address
    case .BirthName: self = .birthName
    case .FamilyName: self = .familyName
    case .GivenNames: self = .givenNames
    case .PlaceOfBirth: self = .placeOfBirth
    case .DateOfBirth: self = .dateOfBirth
    case .DoctoralDegree: self = .doctoralDegree
    case .ArtisticName: self = .artisticName
    case .Pseudonym: self = .pseudonym
    case .ValidUntil: self = .validUntil
    case .Nationality: self = .nationality
    case .IssuingCountry: self = .issuingCountry
    case .DocumentType: self = .documentType
    case .ResidencePermitI: self = .residencePermitI
    case .ResidencePermitII: self = .residencePermitII
    case .CommunityID: self = .communityID
    case .AddressVerification: self = .addressVerification
    case .AgeVerification: self = .ageVerification
    case .WriteAddress: self = .writeAddress
    case .WriteCommunityID: self = .writeCommunityID
    case .WriteResidencePermitI: self = .writeResidencePermitI
    case .WriteResidencePermitII: self = .writeResidencePermitII
    case .CanAllowed: self = .canAllowed
    case .PinManagement: self = .pinManagement
    @unknown default: throw EIDInteractionError.unexpectedReadAttribute(accessRight.rawValue)
    }
  }
}
