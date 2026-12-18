//
//  DashboardCredentialClaimsTests.swift
//  feature-dashboard
//
//  Created by Pankaj Sachdeva on 30.11.26.
//

import XCTest
import logic_core
@testable import feature_dashboard

final class DashboardCredentialClaimsTests: XCTestCase {

  func testDisplayable_WhenStringValueIsEmpty_ThenShowsTheClaimValue() {
    let claims = DashboardCredentialClaims.displayable([
      .init(name: "nationality", dataValue: .string("DE"), stringValue: "")
    ])

    XCTAssertEqual(claims.map(\.value), ["DE"])
  }

  func testDisplayable_WhenStringValueIsSet_ThenPrefersIt() {
    let claims = DashboardCredentialClaims.displayable([
      .init(name: "sex", dataValue: .integer(1), stringValue: "male")
    ])

    XCTAssertEqual(claims.map(\.value), ["male"])
  }

  func testDisplayable_WhenBothValuesAreEmpty_ThenDropsTheRow() {
    let claims = DashboardCredentialClaims.displayable([
      .init(name: "given_name", dataValue: .string("John"), stringValue: "John"),
      .init(name: "empty", dataValue: .string(""), stringValue: "")
    ])

    XCTAssertEqual(claims.map(\.name), ["given_name"])
    XCTAssertFalse(claims.contains { $0.value.isEmpty || $0.value.contains("redacted") })
  }
}
