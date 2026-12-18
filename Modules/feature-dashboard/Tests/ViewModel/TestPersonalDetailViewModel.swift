//
//  TestPersonalDetailViewModel.swift
//  feature-dashboard
//
//  Created by Ameen Qadri on 30.03.26.
//

import XCTest
import Cuckoo
import logic_core
import logic_ui
import logic_resources
@testable import feature_dashboard
@testable import feature_test

@MainActor
final class TestPersonalDetailViewModel: XCTestCase {

  private var mockInteractor: MockDashboardInteractor!
  private var mockRouter: MockRouterHost!

  override func setUp() {
    super.setUp()
    mockInteractor = MockDashboardInteractor()
    mockRouter = MockRouterHost()
  }

  override func tearDown() {
    mockInteractor = nil
    mockRouter = nil
    super.tearDown()
  }

  func testInit_WhenDocumentHasClaims_ThenCreatesCredentialDetailItems() {
    let document = Constants.euPidModel

    let viewModel = PersonalDetailViewModel(
      router: mockRouter,
      interactor: mockInteractor,
      document: document
    )

    XCTAssertEqual(viewModel.credentialDetailItems.count, document.docClaims.count)
  }

  func testInit_WhenClaimsDoNotProvideDisplayName_ThenUsesClaimNameAsTitle() {
    let document = Constants.euPidModel

    let viewModel = PersonalDetailViewModel(
      router: mockRouter,
      interactor: mockInteractor,
      document: document
    )

    let expectedTitles = Set(document.docClaims.map(\.name))
    let actualTitles = Set(viewModel.credentialDetailItems.map(\.title))

    XCTAssertEqual(actualTitles, expectedTitles)
  }

  func testInit_WhenClaimsHaveStringValues_ThenUsesClaimStringValueAsDetail() {
    let document = Constants.euPidModel

    let viewModel = PersonalDetailViewModel(
      router: mockRouter,
      interactor: mockInteractor,
      document: document
    )

    let expectedDetails = Set(document.docClaims.map(\.stringValue))
    let actualDetails = Set(viewModel.credentialDetailItems.map(\.detail))

    XCTAssertEqual(actualDetails, expectedDetails)
  }

  func testConfigureClaimDisplay_WhenCredentialItemsAreCleared_ThenRepopulatesItems() {
    let document = Constants.euPidModel

    let viewModel = PersonalDetailViewModel(
      router: mockRouter,
      interactor: mockInteractor,
      document: document
    )
    viewModel.credentialDetailItems = []

    viewModel.configureClaimDisplay()

    XCTAssertEqual(viewModel.credentialDetailItems.count, document.docClaims.count)
  }

  func testConfigureClaimDisplay_WhenClaimIsDictionary_ThenAddsSectionHeaderFollowedByChildren() {
    var document = Constants.isoMdlModel
    document.docClaims = [
      DocClaim(name: "family_name", dataValue: .string("MUSTERMANN"), stringValue: "MUSTERMANN", order: 0),
      DocClaim(
        name: "address",
        displayName: "Adresse",
        dataValue: .dictionary,
        stringValue: "",
        order: 1,
        children: [
          DocClaim(name: "street_address", displayName: "Straße", dataValue: .string("HEIDESTRASSE 17"), stringValue: "HEIDESTRASSE 17", order: 0),
          DocClaim(name: "locality", displayName: "Stadt", dataValue: .string("BERLIN"), stringValue: "BERLIN", order: 1)
        ]
      )
    ]

    let viewModel = PersonalDetailViewModel(router: mockRouter, interactor: mockInteractor, document: document)

    XCTAssertEqual(viewModel.credentialDetailItems.map(\.title), ["family_name", "Adresse", "Straße", "Stadt"])
    XCTAssertEqual(viewModel.credentialDetailItems.map(\.isSectionHeader), [false, true, false, false])
    XCTAssertEqual(viewModel.credentialDetailItems.map(\.detail), ["MUSTERMANN", "", "HEIDESTRASSE 17", "BERLIN"])
  }

  func testConfigureClaimDisplay_WhenMdocClaimIsArrayOfMaps_ThenShowsOneRowWithKeyValueLines() {
    // mdoc shape: the kit names CBOR array elements "" and gives arrays/maps an empty stringValue.
    var document = Constants.isoMdlModel
    document.docClaims = [
      DocClaim(
        name: "driving_privileges",
        displayName: "Fahrberechtigungen",
        dataValue: .array,
        stringValue: "",
        order: 0,
        children: [
          DocClaim(
            name: "",
            dataValue: .dictionary,
            stringValue: "",
            order: 0,
            children: [
              DocClaim(name: "vehicle_category_code", dataValue: .string("B"), stringValue: "B", order: 0),
              DocClaim(name: "issue_date", dataValue: .date("2024-01-15"), stringValue: "2024-01-15", order: 1),
              DocClaim(
                name: "codes",
                dataValue: .array,
                stringValue: "",
                order: 2,
                children: [
                  DocClaim(
                    name: "",
                    dataValue: .dictionary,
                    stringValue: "",
                    order: 0,
                    children: [
                      DocClaim(name: "code", dataValue: .string("B96"), stringValue: "B96", order: 0),
                      DocClaim(name: "sign", dataValue: .string("<="), stringValue: "<=", order: 1),
                      DocClaim(name: "value", dataValue: .string("4250"), stringValue: "4250", order: 2)
                    ]
                  ),
                  DocClaim(
                    name: "",
                    dataValue: .dictionary,
                    stringValue: "",
                    order: 1,
                    children: [DocClaim(name: "code", dataValue: .string("78"), stringValue: "78", order: 0)]
                  )
                ]
              )
            ]
          ),
          DocClaim(
            name: "",
            dataValue: .dictionary,
            stringValue: "",
            order: 1,
            children: [
              DocClaim(name: "vehicle_category_code", dataValue: .string("AM"), stringValue: "AM", order: 0)
            ]
          )
        ]
      ),
      DocClaim(name: "family_name", dataValue: .string("MUSTERMANN"), stringValue: "MUSTERMANN", order: 1)
    ]

    let viewModel = PersonalDetailViewModel(router: mockRouter, interactor: mockInteractor, document: document)

    XCTAssertEqual(viewModel.credentialDetailItems.map(\.title), ["Fahrberechtigungen", "family_name"])
    XCTAssertEqual(viewModel.credentialDetailItems.map(\.isSectionHeader), [false, false])
    XCTAssertEqual(
      viewModel.credentialDetailItems.first?.detail,
      """
      vehicle_category_code: B
      issue_date: 2024-01-15
      codes:
      code: B96 <= 4250
      code: 78

      vehicle_category_code: AM
      """
    )
  }

  func testConfigureClaimDisplay_WhenRestrictionCodesSitUnderDictionary_ThenStillShowsOneLinePerCode() {
    // Same codes as above, reached through the section-header branch instead of a top-level array.
    var document = Constants.isoMdlModel
    document.docClaims = [
      DocClaim(
        name: "privilege",
        dataValue: .dictionary,
        stringValue: "",
        order: 0,
        children: [
          DocClaim(
            name: "codes",
            dataValue: .array,
            stringValue: "",
            order: 0,
            children: [
              DocClaim(
                name: "",
                dataValue: .dictionary,
                stringValue: "",
                order: 0,
                children: [
                  DocClaim(name: "code", dataValue: .string("B96"), stringValue: "B96", order: 0),
                  DocClaim(name: "sign", dataValue: .string("<="), stringValue: "<=", order: 1),
                  DocClaim(name: "value", dataValue: .string("4250"), stringValue: "4250", order: 2)
                ]
              )
            ]
          )
        ]
      )
    ]

    let viewModel = PersonalDetailViewModel(router: mockRouter, interactor: mockInteractor, document: document)

    XCTAssertEqual(viewModel.credentialDetailItems.map(\.title), ["privilege", "codes"])
    XCTAssertEqual(viewModel.credentialDetailItems.map(\.detail), ["", "code: B96 <= 4250"])
  }

  func testConfigureClaimDisplay_WhenElementHasValueFieldOutsideRestrictionCodes_ThenKeepsLabels() {
    var document = Constants.isoMdlModel
    document.docClaims = [
      DocClaim(
        name: "measurements",
        dataValue: .array,
        stringValue: "",
        order: 0,
        children: [
          DocClaim(
            name: "",
            dataValue: .dictionary,
            stringValue: "",
            order: 0,
            children: [
              DocClaim(name: "unit", dataValue: .string("kg"), stringValue: "kg", order: 0),
              DocClaim(name: "value", dataValue: .string("70"), stringValue: "70", order: 1)
            ]
          )
        ]
      )
    ]

    let viewModel = PersonalDetailViewModel(router: mockRouter, interactor: mockInteractor, document: document)

    XCTAssertEqual(viewModel.credentialDetailItems.map(\.detail), ["unit: kg\nvalue: 70"])
  }

  func testConfigureClaimDisplay_WhenNestedLeafHasNoStringValue_ThenFallsBackToDataValue() {
    var document = Constants.isoMdlModel
    document.docClaims = [
      DocClaim(
        name: "driving_privileges",
        dataValue: .array,
        stringValue: "",
        order: 0,
        children: [
          DocClaim(
            name: "",
            dataValue: .dictionary,
            stringValue: "",
            order: 0,
            children: [DocClaim(name: "vehicle_category_code", dataValue: .string("B"), stringValue: "", order: 0)]
          )
        ]
      )
    ]

    let viewModel = PersonalDetailViewModel(router: mockRouter, interactor: mockInteractor, document: document)

    XCTAssertEqual(viewModel.credentialDetailItems.map(\.detail), ["vehicle_category_code: B"])
  }

  func testConfigureClaimDisplay_WhenSdJwtClaimIsArrayOfObjects_ThenDoesNotLabelElementsWithIndexOrParentName() {
    // SD-JWT shape: elements are named by index and inherit the parent's display name.
    var document = Constants.isoMdlModel
    document.docClaims = [
      DocClaim(
        name: "driving_privileges",
        displayName: "Driving privileges",
        dataValue: .array,
        stringValue: "{vehicle_category_code: B}",
        order: 0,
        children: [
          DocClaim(
            name: "0",
            displayName: "Driving privileges",
            dataValue: .dictionary,
            stringValue: "{vehicle_category_code: B}",
            order: 0,
            children: [
              DocClaim(name: "vehicle_category_code", displayName: "Category", dataValue: .string("B"), stringValue: "B", order: 0)
            ]
          )
        ]
      )
    ]

    let viewModel = PersonalDetailViewModel(router: mockRouter, interactor: mockInteractor, document: document)

    XCTAssertEqual(viewModel.credentialDetailItems.map(\.title), ["Driving privileges"])
    XCTAssertEqual(viewModel.credentialDetailItems.map(\.detail), ["Category: B"])
  }

  func testConfigureClaimDisplay_WhenClaimIsArrayOfScalars_ThenListsEveryElement() {
    var document = Constants.euPidModel
    document.docClaims = [
      DocClaim(
        name: "nationality",
        dataValue: .array,
        stringValue: "",
        order: 0,
        children: [
          DocClaim(name: "", dataValue: .string("DE"), stringValue: "DE", order: 0),
          DocClaim(name: "", dataValue: .string("FR"), stringValue: "FR", order: 1)
        ]
      )
    ]

    let viewModel = PersonalDetailViewModel(router: mockRouter, interactor: mockInteractor, document: document)

    XCTAssertEqual(viewModel.credentialDetailItems.map(\.detail), ["DE\nFR"])
    XCTAssertEqual(viewModel.credentialDetailItems.map(\.isSectionHeader), [false])
  }

  func testApplyClaimLabels_WhenMetadataLabelsNestedMdocClaims_ThenUsesThemInsteadOfKitNames() {
    // The kit gives the privilege's `issue_date` the top-level element's label and the other children none.
    let namespace = "org.iso.18013.5.1"
    let privilegePath = [namespace, "driving_privileges", ""]
    let codePath = privilegePath + ["codes", ""]
    var document = Constants.isoMdlModel
    document.docClaims = [
      DocClaim(
        name: "driving_privileges",
        path: [namespace, "driving_privileges"],
        displayName: "Driving privileges",
        dataValue: .array,
        stringValue: "",
        order: 0,
        children: [
          DocClaim(
            name: "",
            path: privilegePath,
            dataValue: .dictionary,
            stringValue: "",
            order: 0,
            children: [
              DocClaim(name: "vehicle_category_code", path: privilegePath + ["vehicle_category_code"], dataValue: .string("B"), stringValue: "B", order: 0),
              DocClaim(name: "issue_date", path: privilegePath + ["issue_date"], displayName: "Issue date", dataValue: .string("x"), stringValue: "x", order: 1),
              DocClaim(
                name: "codes",
                path: privilegePath + ["codes"],
                dataValue: .array,
                stringValue: "",
                order: 2,
                children: [
                  DocClaim(
                    name: "",
                    path: codePath,
                    dataValue: .dictionary,
                    stringValue: "",
                    order: 0,
                    children: [DocClaim(name: "code", path: codePath + ["code"], dataValue: .string("B96"), stringValue: "B96", order: 0)]
                  )
                ]
              )
            ]
          )
        ]
      )
    ]
    let labels = ClaimDisplayNames(
      metadata: DocMetadata(
        credentialIssuerIdentifier: "https://issuer.example",
        configurationIdentifier: "mdl",
        docType: Constants.isoMdlDocType,
        display: nil,
        issuerDisplay: nil,
        claims: [
          ([namespace, "driving_privileges"], "Fahrberechtigungen"),
          ([namespace, "driving_privileges", "*", "vehicle_category_code"], "Fahrzeugklasse"),
          ([namespace, "driving_privileges", "*", "issue_date"], "Erteilt am"),
          ([namespace, "driving_privileges", "*", "codes"], "Beschränkungscodes"),
          ([namespace, "driving_privileges", "*", "codes", "*", "code"], "Code")
        ].map { path, name in
          DocClaimMetadata(display: [DisplayMetadata(name: name, localeIdentifier: "de")], isMandatory: true, claimPath: path, valueType: nil)
        },
        authorizedRequestData: nil,
        keyOptions: nil,
        credentialOptions: nil
      ),
      uiCulture: "de"
    )

    let viewModel = PersonalDetailViewModel(router: mockRouter, interactor: mockInteractor, document: document)
    viewModel.applyClaimLabels(labels)

    XCTAssertEqual(viewModel.credentialDetailItems.map(\.title), ["Fahrberechtigungen"])
    XCTAssertEqual(
      viewModel.credentialDetailItems.first?.detail,
      """
      Fahrzeugklasse: B
      Erteilt am: x
      Beschränkungscodes: Code: B96
      """
    )
  }

  func testLoadClaimLabels_WhenControllerReturnsMetadataLabels_ThenRelabelsItemsForThisDocument() async {
    let namespace = "org.iso.18013.5.1"
    var document = Constants.isoMdlModel
    document.docClaims = [
      DocClaim(name: "driving_privileges", path: [namespace, "driving_privileges"], dataValue: .string("B"), stringValue: "B", order: 0)
    ]
    let labels = ClaimDisplayNames(
      metadata: DocMetadata(
        credentialIssuerIdentifier: "https://issuer.example",
        configurationIdentifier: "mdl",
        docType: Constants.isoMdlDocType,
        display: nil,
        issuerDisplay: nil,
        claims: [
          DocClaimMetadata(
            display: [DisplayMetadata(name: "Fahrberechtigungen", localeIdentifier: "de")],
            isMandatory: true,
            claimPath: [namespace, "driving_privileges"],
            valueType: nil
          )
        ],
        authorizedRequestData: nil,
        keyOptions: nil,
        credentialOptions: nil
      ),
      uiCulture: "de"
    )
    let mockWalletKitController = MockWalletKitController()
    stub(mockWalletKitController) { mock in
      when(mock.claimDisplayNames(documentId: any())).thenReturn(labels)
    }
    stub(mockInteractor) { mock in
      when(mock.getWalletKitController()).thenReturn(mockWalletKitController)
    }
    let viewModel = PersonalDetailViewModel(router: mockRouter, interactor: mockInteractor, document: document)
    XCTAssertEqual(viewModel.credentialDetailItems.map(\.title), ["driving_privileges"])

    await viewModel.loadClaimLabels()

    XCTAssertEqual(viewModel.credentialDetailItems.map(\.title), ["Fahrberechtigungen"])
    verify(mockWalletKitController).claimDisplayNames(documentId: document.id)
  }

  func testConfigureClaimDisplay_WhenSdJwtHasIatAndExp_ThenUsesCreatedOnAndValidUntilLabels() {
    var document = Constants.euPidModel
    document.docClaims = [
      DocClaim(name: "iat", path: ["iat"], dataValue: .string("x"), stringValue: "x", order: 0),
      DocClaim(name: "exp", path: ["exp"], dataValue: .string("y"), stringValue: "y", order: 1),
      DocClaim(
        name: "membership",
        path: ["membership"],
        dataValue: .dictionary,
        stringValue: "",
        order: 2,
        children: [DocClaim(name: "exp", path: ["membership", "exp"], dataValue: .string("z"), stringValue: "z", order: 0)]
      )
    ]

    let viewModel = PersonalDetailViewModel(router: mockRouter, interactor: mockInteractor, document: document)

    XCTAssertEqual(
      viewModel.credentialDetailItems.map(\.title),
      [LocalizableStringKey.createdOn.toString, LocalizableStringKey.validInUntil.toString, "membership", "exp"]
    )
  }

  func testConfigureClaimDisplay_WhenDateHasColonOffset_ThenKeepsTheFieldInsteadOfDroppingIt() {
    let rawDate = "2024-01-15T10:00:00+02:00"
    var document = Constants.isoMdlModel
    document.docClaims = [
      DocClaim(name: "issue_date", dataValue: .string(rawDate), stringValue: rawDate, order: 0),
      DocClaim(
        name: "driving_privileges",
        dataValue: .array,
        stringValue: "",
        order: 1,
        children: [
          DocClaim(
            name: "",
            dataValue: .dictionary,
            stringValue: "",
            order: 0,
            children: [DocClaim(name: "issue_date", dataValue: .string(rawDate), stringValue: rawDate, order: 0)]
          )
        ]
      )
    ]

    let viewModel = PersonalDetailViewModel(router: mockRouter, interactor: mockInteractor, document: document)
    let details = viewModel.credentialDetailItems.map(\.detail)

    XCTAssertEqual(details.count, 2)
    XCTAssertFalse(details[0].isEmpty)
    XCTAssertTrue(details[1].hasPrefix("issue_date: "))
    XCTAssertGreaterThan(details[1].count, "issue_date: ".count)
  }

  func testTitleAndBanner_WhenPID_ThenUsePIDPersonalDataStrings() {
    let viewModel = PersonalDetailViewModel(router: mockRouter, interactor: mockInteractor, document: Constants.euPidModel)

    XCTAssertEqual(viewModel.title, .pidPersonalDataTitle)
    XCTAssertEqual(viewModel.banner, .pidPersonalDataBanner)
  }

  func testTitleAndBanner_WhenEAA_ThenUseEAADetailedDataStrings() {
    let viewModel = PersonalDetailViewModel(router: mockRouter, interactor: mockInteractor, document: Constants.isoMdlModel)

    XCTAssertEqual(viewModel.title, .eaaDetailedDataTitle)
    XCTAssertEqual(viewModel.banner, .eaaDetailedDataBanner)
  }
}
