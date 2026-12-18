//
//  IssuanceWorkflowUserInfoMessagesTests.swift
//  feature-issuance
//

import XCTest
import logic_resources
import logic_ui
@testable import feature_issuance

final class IssuanceWorkflowUserInfoMessagesTests: XCTestCase {

  func testUserInfoMessages_WhenTheScanStarts_ThenTellsToHoldTheTopOfThePhoneToTheID() throws {
    let expected = LocalizableStringKey.nfcSystemSheetParagraphStartTop.toString
    XCTAssertNotEqual(
      expected,
      "nfc_scanning.system_sheet_nfc.paragraph_start_top",
      "The key is missing from the string catalog, so it resolved to itself"
    )

    for flow in EidFlowType.allCases {
      let messages = try encoded(IssuanceWorkflowInteractorImpl.userInfoMessages(for: flow))
      XCTAssertEqual(messages["sessionStarted"], expected, "\(flow)")
    }
  }

  /// The SDK keeps the fields internal; its JSON is what reaches the system sheet.
  private func encoded(_ messages: some Encodable) throws -> [String: String] {
    let data = try JSONEncoder().encode(messages)
    return try JSONDecoder().decode([String: String].self, from: data)
  }
}
