//
//  RouterHostTests.swift
//  logic-ui
//

import XCTest
import Cuckoo
@testable import logic_ui

@MainActor
final class RouterHostTests: XCTestCase {

  private var sut: MockRouterHost!

  override func setUp() {
    super.setUp()

    sut = MockRouterHost()
  }

  override func tearDown() {
    sut = nil

    super.tearDown()
  }

  func testCancelToStart_WhenTheOverviewIsOnTheBackStack_ThenPopsToTheOverview() {
    stub(sut) { mock in
      when(mock.isScreenOnBackStack(with: any())).thenReturn(true)
      when(mock.popTo(with: any())).thenDoNothing()
    }

    sut.cancelToStart()

    let captor = ArgumentCaptor<AppRoute>()
    verify(sut).popTo(with: captor.capture())
    guard case .featureDashboardModule(.dashboard) = captor.value else {
      return XCTFail("Expected the overview to be popped to")
    }
  }

  // A wallet holding no documents starts on the add-document screen, so the overview is not on the
  // back stack and popping to it would do nothing.
  func testCancelToStart_WhenTheOverviewIsNotOnTheBackStack_ThenPopsToAddDocument() {
    stub(sut) { mock in
      when(mock.isScreenOnBackStack(with: any())).thenReturn(false)
      when(mock.popTo(with: any())).thenDoNothing()
    }

    sut.cancelToStart()

    let captor = ArgumentCaptor<AppRoute>()
    verify(sut).popTo(with: captor.capture())
    guard case .featureIssuanceModule(.issuanceAddDocument) = captor.value else {
      return XCTFail("Expected the add-document screen to be popped to")
    }
  }

  // MARK: - After the card PIN was set

  func testContinueIssuanceAfterPinChange_WhenTheOverviewIsOnTheBackStack_ThenPopsToIt() {
    stub(sut) { mock in
      when(mock.isScreenOnBackStack(with: any())).thenReturn(true)
      when(mock.popTo(with: any())).thenDoNothing()
    }

    sut.continueIssuanceAfterPinChange(issuanceVerificationInteractor: nil)

    let captor = ArgumentCaptor<AppRoute>()
    verify(sut).popTo(with: captor.capture())
    guard case .featureIssuanceModule(.issuanceProcessOverviewView) = captor.value else {
      return XCTFail("Expected the overview of the steps to be popped to")
    }
    verify(sut, never()).push(with: any())
  }

  // Started from "Do you know your card PIN?": the overview comes on top of it, as when the PIN was known.
  func testContinueIssuanceAfterPinChange_WhenStartedFromPinKnowledge_ThenShowsTheOverviewOnTopOfIt() {
    stub(sut) { mock in
      when(mock.isScreenOnBackStack(with: any())).then { route in
        if case .featureIssuanceModule(.issuanceOnboardingInstructionView) = route { return true }
        return false
      }
      when(mock.popTo(with: any())).thenDoNothing()
      when(mock.push(with: any())).thenDoNothing()
    }

    sut.continueIssuanceAfterPinChange(issuanceVerificationInteractor: nil)

    let popCaptor = ArgumentCaptor<AppRoute>()
    verify(sut).popTo(with: popCaptor.capture())
    guard case .featureIssuanceModule(.issuanceOnboardingInstructionView) = popCaptor.value else {
      return XCTFail("Expected the PIN knowledge screen to be popped to")
    }
    let pushCaptor = ArgumentCaptor<AppRoute>()
    verify(sut).push(with: pushCaptor.capture())
    guard case .featureIssuanceModule(.issuanceProcessOverviewView) = pushCaptor.value else {
      return XCTFail("Expected the overview of the steps to be shown")
    }
  }

  func testContinueIssuanceAfterPinChange_WhenNeitherIsOnTheBackStack_ThenShowsTheOverview() {
    stub(sut) { mock in
      when(mock.isScreenOnBackStack(with: any())).thenReturn(false)
      when(mock.push(with: any())).thenDoNothing()
    }

    sut.continueIssuanceAfterPinChange(issuanceVerificationInteractor: nil)

    let captor = ArgumentCaptor<AppRoute>()
    verify(sut).push(with: captor.capture())
    guard case .featureIssuanceModule(.issuanceProcessOverviewView) = captor.value else {
      return XCTFail("Expected the overview of the steps to be shown")
    }
    verify(sut, never()).popTo(with: any())
  }
}
