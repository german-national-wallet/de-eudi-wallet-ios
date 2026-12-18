//
//  TestConsentViewModel.swift
//  feature-presentation
//

import XCTest
import Cuckoo

import feature_common
import logic_analytics
import logic_core
import logic_ui
import logic_resources
import MdocDataModel18013
@testable import feature_presentation
@testable import feature_test

@MainActor
final class TestConsentViewModel: XCTestCase {

  fileprivate var stubInteractor: ConsentPresentationInteractorStub!
  fileprivate var recordingRouter: RecordingRouterHost!
  var pinSessionInteractor: PinSessionInteractorStub!
  var analyticsController: AnalyticsControllerStub!
  var errorHandler: MockPresentationErrorHandler!
  private var openedURLs: [URL] = []

  override func setUp() {
    stubInteractor = ConsentPresentationInteractorStub()
    pinSessionInteractor = PinSessionInteractorStub()
    analyticsController = AnalyticsControllerStub()
    errorHandler = MockPresentationErrorHandler()
    stub(errorHandler) { mock in
      when(mock.handle(any(), originator: any())).thenReturn(.dialog(.fixture(traceId: "trace-id")))
      when(mock.handle(any(), originator: any(), retryAction: any()))
        .thenReturn(.dialog(.fixture(traceId: "trace-id")))
    }
    recordingRouter = RecordingRouterHost()
    openedURLs = []
  }

  override func tearDown() {
    stubInteractor = nil
    analyticsController = nil
    errorHandler = nil
    recordingRouter = nil
    super.tearDown()
  }

  func testDoWork_WhenEngagementSucceeds_ThenPopulatesConsentItemsAndStopsLoading() async {
    let docId = "doc-pid-1"
    let requestCell = Self.makeRequestDataUiModel(
      sectionId: docId,
      credentialTitle: "PID",
      fieldKey: "first_name",
      value: "Jane",
      docId: docId
    )
    let success = OnlineAuthenticationRequestSuccessModel(
      requestDataCells: [requestCell],
      relyingParty: "Test RP",
      dataRequestInfo: "info",
      isTrusted: true
    )
    stubInteractor.deviceEngagementResult = .success(success)

    let viewModel = makeViewModel()

    await viewModel.doWork()

    XCTAssertEqual(viewModel.consentItemGroups.count, 1)
    XCTAssertEqual(viewModel.consentItemGroups.first?.credentialID, docId)
    XCTAssertEqual(viewModel.consentItemGroups.first?.credentialTitle, "PID")
    XCTAssertEqual(viewModel.consentItems.count, 1)
    XCTAssertEqual(viewModel.consentItems.first?.docId, docId)
    XCTAssertFalse(viewModel.viewState.isLoading)
    XCTAssertTrue(viewModel.viewState.initialized)
    XCTAssertTrue(viewModel.viewState.isTrusted)
    XCTAssertEqual(viewModel.viewState.items.count, 1)
  }

  func testDoWork_WhenSummaryAvailable_ThenGroupCarriesCardData() async {
    let docId = "doc-pid-1"
    stubInteractor.deviceEngagementResult = .success(Self.makeSuccess(docId: docId))
    stubInteractor.credentialSummary = PresentationCredentialSummary(
      issuerName: "Bundesdruckerei GmbH",
      display: nil,
      isPID: true,
      claimCount: 14
    )
    stubInteractor.pidPresentation = true

    let viewModel = makeViewModel()
    await viewModel.doWork()

    let group = viewModel.consentItemGroups.first
    XCTAssertEqual(group?.issuerName, LocalizableStringKey.pidCredentialSubline.toString)
    XCTAssertEqual(group?.isPID, true)
    XCTAssertEqual(group?.totalClaimCount, 14)
    XCTAssertTrue(viewModel.isPIDRequest)
  }

  func testDoWork_WhenEAASummary_ThenKeepsIssuerBrandingAndSkipsPin() async {
    stubInteractor.deviceEngagementResult = .success(Self.makeSuccess(docId: "doc-eaa-1"))
    stubInteractor.credentialSummary = PresentationCredentialSummary(
      issuerName: "VERS",
      display: [DisplayMetadata(name: "VERS", logo: LogoMetadata(urlString: "https://issuer.example/logo.png"))],
      isPID: false,
      claimCount: 8
    )
    stubInteractor.pidPresentation = false

    let viewModel = makeViewModel()
    await viewModel.doWork()

    let group = viewModel.consentItemGroups.first
    XCTAssertEqual(group?.issuerName, "VERS")
    XCTAssertEqual(group?.logoURL, "https://issuer.example/logo.png")
    XCTAssertFalse(viewModel.isPIDRequest)
  }

  func testDoWork_WhenNoSummaryAndNotPID_ThenUsesDefaults() async {
    stubInteractor.deviceEngagementResult = .success(Self.makeSuccess(docId: "doc-eaa-1"))
    stubInteractor.credentialSummary = nil

    let viewModel = makeViewModel()
    await viewModel.doWork()

    let group = viewModel.consentItemGroups.first
    XCTAssertEqual(group?.issuerName, "")
    XCTAssertEqual(group?.isPID, false)
    XCTAssertNil(group?.totalClaimCount)
  }

  func testDoWork_WhenQueryHasNoClaims_ThenShowsTheCardWithNoRowsAndAllowsSharing() async {
    stubInteractor.deviceEngagementResult = .success(
      OnlineAuthenticationRequestSuccessModel(
        requestDataCells: [
          RequestDataUiModel(section: .init(id: "sd-pid", title: "PID", listItems: []), claimlessFormat: .sdjwt)
        ],
        relyingParty: "Test RP",
        dataRequestInfo: "info",
        isTrusted: true
      )
    )
    stubInteractor.credentialSummary = PresentationCredentialSummary(issuerName: "", display: nil, isPID: true, claimCount: 12)

    let viewModel = makeViewModel()
    await viewModel.doWork()

    let group = viewModel.consentItemGroups.first
    XCTAssertEqual(viewModel.consentItemGroups.map(\.credentialID), ["sd-pid"])
    XCTAssertEqual(group?.items.isEmpty, true)
    XCTAssertEqual(group?.totalClaimCount, 12)
    XCTAssertTrue(viewModel.viewState.allowShare)
  }

  func testDoWork_WhenMdocRequestsNestedElements_ThenShowsOneRowPerTopLevelElement() async {
    let docId = "doc-mdl-1"
    let isoNamespace = "org.iso.18013.5.1"
    let deNamespace = "org.iso.18013.5.1.DE"
    let isoPrivileges = Self.makeDrivingPrivileges(namespace: isoNamespace, categories: ["A", "B"])
    let dePrivileges = Self.makeDrivingPrivileges(namespace: deNamespace, categories: ["C"])
    let familyName = DocClaim(
      name: "family_name",
      path: [isoNamespace, "family_name"],
      dataValue: .string("Mustermann"),
      stringValue: "Mustermann",
      namespace: isoNamespace
    )
    let requestCell = RequestDataUiModel(
      section: .init(
        id: docId,
        title: "mDL",
        listItems: [
          Self.makeMdocLeaf(docId: docId, namespace: isoNamespace, path: familyName.path, value: "Mustermann"),
          Self.makeMdocGroup(docId: docId, privileges: isoPrivileges),
          Self.makeMdocGroup(docId: docId, privileges: dePrivileges)
        ]
      ),
      mdocElements: [familyName, isoPrivileges, dePrivileges]
    )
    stubInteractor.deviceEngagementResult = .success(
      OnlineAuthenticationRequestSuccessModel(
        requestDataCells: [requestCell],
        relyingParty: "Test RP",
        dataRequestInfo: "info",
        isTrusted: true
      )
    )
    stubInteractor.credentialSummary = PresentationCredentialSummary(
      issuerName: "",
      display: nil,
      isPID: false,
      claimCount: 20,
      claimLabels: Self.makeClaimLabels([([isoNamespace, "driving_privileges"], "Fahrberechtigungen")])
    )

    let viewModel = makeViewModel()
    await viewModel.doWork()

    let items = viewModel.consentItemGroups.first?.items ?? []
    XCTAssertEqual(items.count, 3)
    XCTAssertEqual(items.map(\.description), [
      "Mustermann",
      "vehicle_category_code: A\n\nvehicle_category_code: B",
      "vehicle_category_code: C"
    ])
    XCTAssertEqual(items[1].title, "Fahrberechtigungen")
    XCTAssertEqual(viewModel.consentItemGroups.first?.totalClaimCount, 20)
  }

  func testDoWork_WhenMdocNestedElementHasNoLabels_ThenLabelsKnownChildFieldsLikeSimpleRows() async {
    let docId = "doc-mdl-1"
    let namespace = "org.iso.18013.5.1"
    let privileges = Self.makeDrivingPrivileges(namespace: namespace, categories: ["A"], expiryDate: "2030-01-31")
    let requestCell = RequestDataUiModel(
      section: .init(id: docId, title: "mDL", listItems: [Self.makeMdocGroup(docId: docId, privileges: privileges)]),
      mdocElements: [privileges]
    )
    stubInteractor.deviceEngagementResult = .success(
      OnlineAuthenticationRequestSuccessModel(
        requestDataCells: [requestCell],
        relyingParty: "Test RP",
        dataRequestInfo: "info",
        isTrusted: true
      )
    )

    let viewModel = makeViewModel()
    await viewModel.doWork()

    let description = viewModel.consentItemGroups.first?.items.first?.description ?? ""
    XCTAssertTrue(description.contains("\(LocalizableStringKey.validInUntil.toString): "), description)
    XCTAssertFalse(description.contains("expiry_date"), description)
  }

  private static func makeSuccess(docId: String) -> OnlineAuthenticationRequestSuccessModel {
    OnlineAuthenticationRequestSuccessModel(
      requestDataCells: [
        makeRequestDataUiModel(
          sectionId: docId,
          credentialTitle: "Credential",
          fieldKey: "first_name",
          value: "Jane",
          docId: docId
        )
      ],
      relyingParty: "Test RP",
      dataRequestInfo: "info",
      isTrusted: true
    )
  }

  func testDoWork_WhenNestedNationalities_ThenUsesLeafValueInsteadOfGroupTitle() async {
    let docId = "doc-pid-1"
    let requestCell = Self.makeNestedNationalitiesRequestDataUiModel(
      sectionId: docId,
      credentialTitle: "PID",
      docId: docId
    )
    let success = OnlineAuthenticationRequestSuccessModel(
      requestDataCells: [requestCell],
      relyingParty: "Test RP",
      dataRequestInfo: "info",
      isTrusted: true
    )
    stubInteractor.deviceEngagementResult = .success(success)

    let viewModel = makeViewModel()

    await viewModel.doWork()

    XCTAssertEqual(viewModel.consentItemGroups.count, 1)
    XCTAssertEqual(viewModel.consentItems.count, 1)
    XCTAssertEqual(viewModel.consentItems.first?.docId, docId)
    XCTAssertEqual(viewModel.consentItems.first?.description, "DE")
    XCTAssertNotEqual(viewModel.consentItems.first?.description.lowercased(), "nationality")
  }

  func testDoWork_WhenEngagementFails_ThenShowsErrorDialogFromHandler() async {
    stubInteractor.deviceEngagementResult = .failure(TestNSError.generic)

    let viewModel = makeViewModel()

    await viewModel.doWork()

    XCTAssertTrue(viewModel.consentItems.isEmpty)
    XCTAssertEqual(viewModel.errorDialog?.traceId, "trace-id")
    verify(errorHandler).handle(
      any(),
      originator: equal(to: AppRoute.featureDashboardModule(.dashboard)),
      retryAction: any()
    )
    XCTAssertFalse(recordingRouter.didPush)
  }

  func testDoWork_WhenHandlerReturnsNotice_ThenPushesNoticeRoute() async {
    stubInteractor.deviceEngagementResult = .failure(TestNSError.generic)
    stub(errorHandler) { mock in
      when(mock.handle(any(), originator: any(), retryAction: any())).thenReturn(.notice(.fixture()))
    }

    let viewModel = makeViewModel()

    await viewModel.doWork()

    XCTAssertNil(viewModel.errorDialog)
    XCTAssertTrue(recordingRouter.didPush)
    if case .featurePresentationModule(.presentationErrorNotice) = recordingRouter.lastPushedRoute {
      XCTAssertTrue(true)
    } else {
      XCTFail("Expected presentationErrorNotice, got \(String(describing: recordingRouter.lastPushedRoute))")
    }
  }

  func testOnShare_WhenNonPIDAndPrepareSucceeds_ThenPushesPresentationLoader() async throws {
    let coordinator = RemoteSessionCoordinatorStub(session: Constants.mockPresentationSession)
    stubInteractor.coordinatorState = .success(coordinator)
    stubInteractor.pidPresentation = false
    stubInteractor.responsePrepareResult = .success(RequestItemsWrapper())

    let docId = "doc-mdl"
    let requestCell = Self.makeRequestDataUiModel(
      sectionId: docId,
      credentialTitle: "MDL",
      fieldKey: "family_name",
      value: "Doe",
      docId: docId
    )
    stubInteractor.deviceEngagementResult = .success(
      OnlineAuthenticationRequestSuccessModel(
        requestDataCells: [requestCell],
        relyingParty: "Verifier",
        dataRequestInfo: "",
        isTrusted: false
      )
    )

    let viewModel = makeViewModel()
    await viewModel.doWork()

    viewModel.onShare()
    try await Task.sleep(nanoseconds: 300_000_000)

    XCTAssertTrue(recordingRouter.didPush)
    if case .featurePresentationModule(let module) = recordingRouter.lastPushedRoute {
      if case .presentationLoader = module {
        XCTAssertTrue(true)
      } else {
        XCTFail("Expected presentationLoader, got \(module)")
      }
    } else {
      XCTFail("Expected presentation route")
    }
  }

  func testOnShare_WhenPIDRequest_ThenPushesPinRoute() async throws {
    let coordinator = RemoteSessionCoordinatorStub(session: Constants.mockPresentationSession)
    stubInteractor.coordinatorState = .success(coordinator)
    stubInteractor.pidPresentation = true
    stubInteractor.responsePrepareResult = .success(RequestItemsWrapper())

    let docId = DocumentTypeIdentifier.mDocPid.rawValue
    let requestCell = Self.makeRequestDataUiModel(
      sectionId: "section-1",
      credentialTitle: "PID",
      fieldKey: "last_name",
      value: "Smith",
      docId: docId
    )
    stubInteractor.deviceEngagementResult = .success(
      OnlineAuthenticationRequestSuccessModel(
        requestDataCells: [requestCell],
        relyingParty: "Verifier",
        dataRequestInfo: "",
        isTrusted: true
      )
    )

    let viewModel = makeViewModel()
    await viewModel.doWork()

    viewModel.onShare()
    try await Task.sleep(nanoseconds: 300_000_000)

    XCTAssertTrue(recordingRouter.didPush)
    if case .featurePresentationModule(let module) = recordingRouter.lastPushedRoute {
      if case .showPinView = module {
        XCTAssertTrue(true)
      } else {
        XCTFail("Expected showPinView, got \(module)")
      }
    } else {
      XCTFail("Expected presentation route")
    }
  }

  func testOnShare_WhenPrepareFails_ThenClearsPinSession() async throws {
    let pinSessionInteractor = RecordingPinSessionInteractor()
    stubInteractor.coordinatorState = .success(
      RemoteSessionCoordinatorStub(session: Constants.mockPresentationSession)
    )
    stubInteractor.pidPresentation = true
    stubInteractor.responsePrepareResult = .failure(TestNSError.generic)
    stubInteractor.deviceEngagementResult = .success(
      OnlineAuthenticationRequestSuccessModel(
        requestDataCells: [
          Self.makeRequestDataUiModel(
            sectionId: "section-1",
            credentialTitle: "PID",
            fieldKey: "name",
            value: "X",
            docId: DocumentTypeIdentifier.mDocPid.rawValue
          )
        ],
        relyingParty: "Verifier",
        dataRequestInfo: "",
        isTrusted: false
      )
    )

    let viewModel = ConsentViewModel(
      router: recordingRouter,
      interactor: stubInteractor,
      pinSessionInteractor: pinSessionInteractor,
      analyticsController: analyticsController,
      errorHandler: errorHandler,
      originator: .featureDashboardModule(.dashboard),
      relyingParty: "RP"
    )
    await viewModel.doWork()

    viewModel.onShare()
    try await Task.sleep(nanoseconds: 300_000_000)

    XCTAssertEqual(pinSessionInteractor.clearCallCount, 1)
    XCTAssertFalse(recordingRouter.didPush)
    XCTAssertNotNil(viewModel.errorDialog)
  }

  func testOnShare_WhenPrepareFails_ThenShowsErrorDialog() async throws {
    stubInteractor.coordinatorState = .success(
      RemoteSessionCoordinatorStub(session: Constants.mockPresentationSession)
    )
    stubInteractor.pidPresentation = false
    stubInteractor.responsePrepareResult = .failure(TestNSError.generic)

    let docId = "doc-1"
    let requestCell = Self.makeRequestDataUiModel(
      sectionId: docId,
      credentialTitle: "Doc",
      fieldKey: "name",
      value: "X",
      docId: docId
    )
    stubInteractor.deviceEngagementResult = .success(
      OnlineAuthenticationRequestSuccessModel(
        requestDataCells: [requestCell],
        relyingParty: "Verifier",
        dataRequestInfo: "",
        isTrusted: false
      )
    )

    let viewModel = makeViewModel()
    await viewModel.doWork()

    viewModel.onShare()
    try await Task.sleep(nanoseconds: 300_000_000)

    XCTAssertFalse(recordingRouter.didPush)
    XCTAssertEqual(viewModel.errorDialog?.traceId, "trace-id")
    verify(errorHandler).handle(any(), originator: any(), retryAction: notNil())
  }

  func testOnNoInternetRetry_ThenRunsTheRetryOnceAndKeepsTheScreen() async {
    var retryCount = 0
    let retry = PresentationErrorDialogConfig.RetryAction { retryCount += 1 }
    stub(errorHandler) { mock in
      when(mock.handle(any(), originator: any(), retryAction: any())).thenReturn(.noInternet(retry: retry))
    }
    stubInteractor.deviceEngagementResult = .failure(TestNSError.generic)

    let viewModel = makeViewModel()
    await viewModel.doWork()

    XCTAssertTrue(viewModel.isNoInternetDialogPresented)
    XCTAssertNil(viewModel.errorDialog)

    viewModel.onNoInternetRetry()
    viewModel.onNoInternetRetry()

    XCTAssertEqual(retryCount, 1)
    XCTAssertFalse(recordingRouter.didPush)
    XCTAssertEqual(recordingRouter.popCount, 0)
  }

  func testOnNoInternetCancel_ThenGoesBackOneScreenWithoutRetrying() async {
    var retryCount = 0
    let retry = PresentationErrorDialogConfig.RetryAction { retryCount += 1 }
    stub(errorHandler) { mock in
      when(mock.handle(any(), originator: any(), retryAction: any())).thenReturn(.noInternet(retry: retry))
    }
    stubInteractor.deviceEngagementResult = .failure(TestNSError.generic)

    let viewModel = makeViewModel()
    await viewModel.doWork()

    viewModel.onNoInternetCancel()
    viewModel.onNoInternetRetry()

    XCTAssertEqual(recordingRouter.popCount, 1)
    XCTAssertEqual(retryCount, 0)
  }

  func testOnDecline_ThenSendsNothingBeforeConfirmation() async {
    let viewModel = makeViewModel()

    viewModel.onDecline()
    await Task.yield()

    XCTAssertTrue(viewModel.isConfirmationPopupVisible)
    XCTAssertEqual(stubInteractor.rejectRequestCallCount, 0)
    XCTAssertNil(recordingRouter.lastPoppedToRoute)
  }

  func testOnDecline_WhenUserConfirmsRejection_ThenSendsAccessDeniedAndPopsToOriginator() async {
    let rejectionSent = expectation(description: "access_denied sent")
    stubInteractor.onRejectRequestCalled = { rejectionSent.fulfill() }
    let viewModel = makeViewModel()

    viewModel.onDecline()
    viewModel.confirmDecline()
    await fulfillment(of: [rejectionSent], timeout: 1)

    XCTAssertEqual(stubInteractor.rejectRequestCallCount, 1)
    XCTAssertEqual(recordingRouter.lastPoppedToRoute, .featureDashboardModule(.dashboard))
    XCTAssertFalse(viewModel.isConfirmationPopupVisible)
  }

  func testConfirmDecline_WhenVerifierReturnsRedirectURI_ThenOpensItAndPopsToOriginator() async throws {
    let redirectURL = try XCTUnwrap(URL(string: "https://verifier.example/cancelled"))
    stubInteractor.rejectRedirectURL = redirectURL
    let viewModel = makeViewModel()

    viewModel.confirmDecline()
    try await waitUntil { !self.openedURLs.isEmpty }

    XCTAssertEqual(openedURLs, [redirectURL])
    XCTAssertEqual(stubInteractor.rejectRequestCallCount, 1)
    XCTAssertEqual(recordingRouter.lastPoppedToRoute, .featureDashboardModule(.dashboard))
  }

  func testConfirmDecline_WhenVerifierReturnsNoRedirectURI_ThenOpensNothing() async {
    let rejectionSent = expectation(description: "access_denied sent")
    stubInteractor.onRejectRequestCalled = { rejectionSent.fulfill() }
    let viewModel = makeViewModel()

    viewModel.confirmDecline()
    await fulfillment(of: [rejectionSent], timeout: 1)
    await Task.yield()

    XCTAssertTrue(openedURLs.isEmpty)
    XCTAssertEqual(recordingRouter.lastPoppedToRoute, .featureDashboardModule(.dashboard))
  }

  func testOnDecline_WhenUserGoesBack_ThenOpensNothing() async {
    stubInteractor.rejectRedirectURL = URL(string: "https://verifier.example/cancelled")
    let viewModel = makeViewModel()

    viewModel.onDecline()
    viewModel.onErrorDialogAction(.dismiss)
    await Task.yield()

    XCTAssertTrue(openedURLs.isEmpty)
    XCTAssertEqual(stubInteractor.rejectRequestCallCount, 0)
  }

  private func waitUntil(timeout: TimeInterval = 1, _ condition: @escaping () -> Bool) async throws {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition() {
      guard Date() < deadline else {
        XCTFail("Condition not met within \(timeout)s")
        return
      }
      try await Task.sleep(nanoseconds: 10_000_000)
    }
  }

  func testOnDecline_WhenUserGoesBack_ThenSendsNothing() async {
    let viewModel = makeViewModel()

    viewModel.onDecline()
    viewModel.onErrorDialogAction(.dismiss)
    await Task.yield()

    XCTAssertFalse(viewModel.isConfirmationPopupVisible)
    XCTAssertEqual(stubInteractor.rejectRequestCallCount, 0)
    XCTAssertNil(recordingRouter.lastPoppedToRoute)
  }

  private static func makeRequestDataUiModel(
    sectionId: String,
    credentialTitle: String,
    fieldKey: String,
    value: String,
    docId: String
  ) -> RequestDataUiModel {
    let domain = DocumentElementClaim.primitive(
      id: "claim-\(fieldKey)",
      title: fieldKey,
      documentId: docId,
      nameSpace: "ns",
      path: [fieldKey],
      type: .mdoc,
      value: .string(value),
      status: .available(isRequired: false)
    )
    let listItem: ExpandableListItem<DocumentElementClaim> = .single(
      .init(
        collapsed: ListItemData(
          mainText: .custom(value),
          overlineText: .custom(fieldKey),
          trailingContent: .checkbox(true, true, { _ in })
        ),
        domainModel: domain
      )
    )
    return RequestDataUiModel(
      section: .init(
        id: sectionId,
        title: credentialTitle,
        listItems: [listItem]
      )
    )
  }

  private static func makeDrivingPrivileges(namespace: String, categories: [String], expiryDate: String? = nil) -> DocClaim {
    let elementPath = [namespace, "driving_privileges"]
    return DocClaim(
      name: "driving_privileges",
      path: elementPath,
      dataValue: .array,
      stringValue: "",
      namespace: namespace,
      children: categories.enumerated().map { index, category in
        DocClaim(
          name: "",
          path: elementPath + [""],
          dataValue: .dictionary,
          stringValue: "",
          order: index,
          namespace: namespace,
          children: [
            DocClaim(
              name: "vehicle_category_code",
              path: elementPath + ["", "vehicle_category_code"],
              dataValue: .string(category),
              stringValue: category,
              namespace: namespace
            )
          ] + (expiryDate.map { date in
            [DocClaim(
              name: "expiry_date",
              path: elementPath + ["", "expiry_date"],
              dataValue: .string(date),
              stringValue: date,
              order: 1,
              namespace: namespace
            )]
          } ?? [])
        )
      }
    )
  }

  private static func makeMdocLeaf(
    docId: String,
    namespace: String,
    path: [String],
    value: String
  ) -> ExpandableListItem<DocumentElementClaim> {
    .single(
      .init(
        collapsed: ListItemData(mainText: .custom(value), overlineText: .custom(path.last ?? "")),
        domainModel: .primitive(
          id: UUID().uuidString,
          title: path.last ?? "",
          documentId: docId,
          nameSpace: namespace,
          path: path,
          type: .mdoc,
          value: .string(value),
          status: .available(isRequired: false)
        )
      )
    )
  }

  // As the request screen builds it: the unnamed array elements are flattened into the element's group.
  private static func makeMdocGroup(docId: String, privileges: DocClaim) -> ExpandableListItem<DocumentElementClaim> {
    .nested(
      .init(
        collapsed: ListItemData(mainText: .custom(privileges.name)),
        expanded: (privileges.children ?? []).flatMap { $0.children ?? [] }.map { leaf in
          makeMdocLeaf(docId: docId, namespace: privileges.namespace ?? "", path: leaf.path, value: leaf.stringValue)
        },
        isExpanded: false
      )
    )
  }

  private static func makeClaimLabels(_ labels: [([String], String)]) -> ClaimDisplayNames {
    ClaimDisplayNames(
      metadata: DocMetadata(
        credentialIssuerIdentifier: "https://issuer.example",
        configurationIdentifier: "mdl",
        docType: "org.iso.18013.5.1.mDL",
        display: nil,
        issuerDisplay: nil,
        claims: labels.map { path, name in
          DocClaimMetadata(display: [DisplayMetadata(name: name, localeIdentifier: "de")], isMandatory: true, claimPath: path, valueType: nil)
        },
        authorizedRequestData: nil,
        keyOptions: nil,
        credentialOptions: nil
      ),
      uiCulture: "de"
    )
  }

  private func makeViewModel() -> ConsentViewModel<RecordingRouterHost> {
    ConsentViewModel(
      router: recordingRouter,
      interactor: stubInteractor,
      pinSessionInteractor: pinSessionInteractor,
      analyticsController: analyticsController,
      errorHandler: errorHandler,
      originator: .featureDashboardModule(.dashboard),
      relyingParty: "RP",
      openURL: { [weak self] url in self?.openedURLs.append(url) }
    )
  }

  private static func makeNestedNationalitiesRequestDataUiModel(
    sectionId: String,
    credentialTitle: String,
    docId: String
  ) -> RequestDataUiModel {
    let nationalityDomain = DocumentElementClaim.primitive(
      id: "claim-nationalities-0",
      title: "nationalities",
      documentId: docId,
      nameSpace: "ns",
      path: ["claims", "nationalities", "0"],
      type: .sdjwt,
      value: .string("DE"),
      status: .available(isRequired: false)
    )

    let nationalityLeaf: ExpandableListItem<DocumentElementClaim> = .single(
      .init(
        collapsed: ListItemData(
          mainText: .custom("DE"),
          overlineText: .custom("nationalities"),
          trailingContent: .checkbox(true, true, { _ in })
        ),
        domainModel: nationalityDomain
      )
    )

    let nationalitiesGroup: ExpandableListItem<DocumentElementClaim> = .nested(
      .init(
        collapsed: ListItemData(mainText: .custom("nationalities")),
        expanded: [nationalityLeaf],
        isExpanded: false
      )
    )

    return RequestDataUiModel(
      section: .init(
        id: sectionId,
        title: credentialTitle,
        listItems: [nationalitiesGroup]
      )
    )
  }
}

// MARK: - Test doubles

private enum TestNSError {
  static let generic = NSError(domain: "ConsentViewModelTests", code: 1)
}

private final class ConsentPresentationInteractorStub: PresentationInteractor, @unchecked Sendable {

  var deviceEngagementResult: Result<OnlineAuthenticationRequestSuccessModel, Error> = .failure(TestNSError.generic)
  var responsePrepareResult: Result<RequestItemConvertible, Error> = .success(RequestItemsWrapper())
  var coordinatorState: PresentationCoordinatorPartialState = .failure(TestNSError.generic)
  var pidPresentation: Bool = false
  private(set) var rejectRequestCallCount = 0
  var onRejectRequestCalled: (() -> Void)?
  var rejectRedirectURL: URL?

  func getSessionStatePublisher() -> RemotePublisherPartialState {
    .failure(TestNSError.generic)
  }

  func getCoordinator() -> PresentationCoordinatorPartialState {
    coordinatorState
  }

  func onDeviceEngagement() async -> Result<OnlineAuthenticationRequestSuccessModel, Error> {
    deviceEngagementResult
  }

  func onResponsePrepare(requestItems: [RequestDataUiModel]) async -> Result<RequestItemConvertible, Error> {
    responsePrepareResult
  }

  func onSendResponse() async -> RemoteSentResponsePartialState {
    .failure(TestNSError.generic)
  }

  func updatePresentationCoordinator(with coordinator: RemoteSessionCoordinator) {}

  func storeDynamicIssuancePendingUrl(with url: URL) {}

  func declinePresentation() async {}

  func stopPresentation() {}

  func isPIDPresentation(documentIDs: [String]) -> Bool {
    pidPresentation
  }

  var credentialSummary: PresentationCredentialSummary?

  func getCredentialSummary(documentID: String) async -> PresentationCredentialSummary? {
    credentialSummary
  }

  func onRejectRequest() async -> URL? {
    rejectRequestCallCount += 1
    onRejectRequestCalled?()
    return rejectRedirectURL
  }
}

private final class RecordingPinSessionInteractor: PinSessionInteractor {
  private(set) var clearCallCount = 0

  func set(pin: String) async throws {}

  func clear() {
    clearCallCount += 1
  }
}

@MainActor
private final class RecordingRouterHost: RouterHost {

  private(set) var didPush = false
  private(set) var lastPushedRoute: AppRoute?
  private(set) var lastPoppedToRoute: AppRoute?
  private(set) var popCount = 0

  func push(with route: AppRoute) {
    didPush = true
    lastPushedRoute = route
  }

  func popTo(with route: AppRoute, inclusive: Bool, animated: Bool) {}

  func popTo(with route: AppRoute, inclusive: Bool) {}

  func popTo(with route: AppRoute) {
    lastPoppedToRoute = route
  }

  func pop(animated: Bool) {}

  func pop() {
    popCount += 1
  }

  func composeApplication() -> AnyView {
    EmptyView().eraseToAnyView()
  }

  func getCurrentScreen() -> AppRoute? { nil }

  func getToolbarConfig() -> UIConfig.ToolBar {
    .init(.clear)
  }

  func userIsLoggedInWithDocuments() -> Bool { true }

  func userIsLoggedInWithNoDocuments() -> Bool { false }

  func isScreenForeground(with route: AppRoute) -> Bool { false }

  func isScreenOnBackStack(with route: AppRoute) -> Bool { true }
}
