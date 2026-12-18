//
//  LocalizableStringKeyAdditionsTests.swift
//  logic-ui
//
//  Created by Ameen Qadri on 27.07.26.
//

import XCTest
import logic_resources

// Verifies the localization keys added for the EAA card designs resolve to a
// real translation from the resources bundle (i.e. the enum case + manager
// mapping + xcstrings entry are all wired correctly).
final class LocalizableStringKeyAdditionsTests: XCTestCase {

  func test_buttonViewData_resolvesToTranslatedValue() {
    let value = LocalizableStringKey.buttonViewData.toString

    XCTAssertFalse(value.isEmpty, "Expected a non-empty localized value")
    XCTAssertNotEqual(
      value,
      "button_view_data",
      "Expected a translated value, not the raw key — the key is not wired to the bundle"
    )
  }

  func test_eaaIssuanceDialogCancelSecButton_resolvesToTranslatedValue() {
    let value = LocalizableStringKey.eaaIssuanceDialogCancelSecButton.toString

    XCTAssertFalse(value.isEmpty, "Expected a non-empty localized value")
    XCTAssertNotEqual(
      value,
      "eaa_issuance.dialog_cancel.sec_button",
      "Expected a translated value, not the raw key — the key is not wired to the bundle"
    )
  }

  func test_deleteEAA_resolvesToTranslatedValue() {
    let value = LocalizableStringKey.deleteEAA.toString

    XCTAssertFalse(value.isEmpty, "Expected a non-empty localized value")
    XCTAssertNotEqual(
      value,
      "eaa_inspection.eaa_details.sec_button",
      "Expected a translated value, not the raw key — the key is not wired to the bundle"
    )
  }

  func test_activitiesHowToUseButton_insertsTheAppName() {
    let appName = LocalizableStringKey.appName.toString
    let value = LocalizableStringKey.activitiesOverviewHowToUseButton([appName]).toString

    XCTAssertTrue(value.contains(appName), "Expected the app name in \(value)")
    XCTAssertFalse(value.contains("%@"), "Expected the placeholder to be filled")
  }

  func test_pidOnboardingKeys_resolveToTranslatedValues() {
    let keys: [(LocalizableStringKey, String)] = [
      (.pidNoLetterForgotInfoTitle, "pid_issuance.no_letter_forgot_info.title"),
      (.pidNoLetterForgotInfoParagraph, "pid_issuance.no_letter_forgot_info.paragraph"),
      (.pidCardPinLetterInfoTitle, "pid_issuance.card_pin_letter_info.title"),
      (.pidCardPinLetterInfoHeadline1, "pid_issuance.card_pin_letter_info.headline_1"),
      (.pidCardPinLetterInfoParagraph1, "pid_issuance.card_pin_letter_info.paragraph_1"),
      (.pidCardPinLetterInfoHeadline2, "pid_issuance.card_pin_letter_info.headline_2"),
      (.pidCardPinLetterInfoParagraph2, "pid_issuance.card_pin_letter_info.paragraph_2"),
      (.pidCardPinLetterInfoSecButton, "pid_issuance.card_pin_letter_info.sec_button"),
      (.pidIssuanceDialogCancelTitle, "pid_issuance.dialog_cancel.title"),
      (.pidIssuanceDialogCancelSubTitle, "pid_issuance.dialog_cancel.paragraph"),
      (.pidIssuanceDialogCancelPrimButton, "pid_issuance.dialog_cancel.prim_button"),
      (.pidIssuanceDialogCancelSecButton, "pid_issuance.dialog_cancel.sec_button")
    ]

    for (key, rawKey) in keys {
      let value = key.toString

      XCTAssertFalse(value.isEmpty, "Expected a non-empty localized value for \(rawKey)")
      XCTAssertNotEqual(
        value,
        rawKey,
        "Expected a translated value, not the raw key — \(rawKey) is not wired to the bundle"
      )
    }
  }

  func test_overviewTeaserKeys_resolveToTranslatedValues() {
    let keys: [(LocalizableStringKey, String)] = [
      (.initialPidTeaserTitle, "overview.initial_pid_teaser.title"),
      (.initialPidTeaserPrimaryButton, "overview.initial_pid_teaser.prim_button"),
      (.initialCredentialTeaserLabel, "overview.initial_credential_teaser.label"),
      (.initialCredentialTeaserButtonA11y, "overview.initial_credential_teaser.sec_button_a11y")
    ]

    for (key, rawKey) in keys {
      let value = key.toString

      XCTAssertFalse(value.isEmpty, "Expected a non-empty localized value for \(rawKey)")
      XCTAssertNotEqual(value, rawKey, "Expected a translated value, not the raw key for \(rawKey)")
    }
  }

  func test_pidPresentationDialogCancelKeys_resolveToTranslatedValues() {
    let keys: [(LocalizableStringKey, String)] = [
      (.pidPresentationDialogCancelTitle, "pid_presentation.dialog_cancel.title"),
      (.pidPresentationDialogCancelSubTitle, "pid_presentation.dialog_cancel.paragraph"),
      (.pidPresentationDialogCancelPrimButton, "pid_presentation.dialog_cancel.prim_button"),
      (.pidPresentationDialogCancelSecButton, "pid_presentation.dialog_cancel.sec_button")
    ]

    for (key, rawKey) in keys {
      let value = key.toString

      XCTAssertFalse(value.isEmpty, "Expected a non-empty localized value for \(rawKey)")
      XCTAssertNotEqual(value, rawKey, "Expected a translated value, not the raw key for \(rawKey)")
    }
  }

  func test_pidInspectionDialogDeleteKeys_resolveToTranslatedValues() {
    let keys: [(LocalizableStringKey, String)] = [
      (.pidInspectionDialogDeleteTitle, "pid_inspection.dialog_delete_pid.title"),
      (.pidInspectionDialogDeleteParagraph, "pid_inspection.dialog_delete_pid.paragraph"),
      (.pidInspectionDialogDeletePrimButton, "pid_inspection.dialog_delete_pid.prim_button"),
      (.pidInspectionDialogDeleteSecButton, "pid_inspection.dialog_delete_pid.sec_button")
    ]

    for (key, rawKey) in keys {
      let value = key.toString

      XCTAssertFalse(value.isEmpty, "Expected a non-empty localized value for \(rawKey)")
      XCTAssertNotEqual(value, rawKey, "Expected a translated value, not the raw key for \(rawKey)")
    }
  }

  func test_eaaPresentationKeys_resolveToTranslatedValues() {
    let keys: [(LocalizableStringKey, String)] = [
      (.eaaDataConsentShareButton, "eaa_presentation.data_consent.prim_button"),
      (.presentationLoadingEaa, "eaa_presentation.loading.title"),
      (.eaaInspectionDialogDeleteTitle, "eaa_inspection.dialog_delete_eaa.title"),
      (.eaaInspectionDialogDeleteParagraph, "eaa_inspection.dialog_delete_eaa.paragraph"),
      (.eaaInspectionDialogDeletePrimButton, "eaa_inspection.dialog_delete_eaa.prim_button"),
      (.eaaInspectionDialogDeleteSecButton, "eaa_inspection.dialog_delete_eaa.sec_button"),
      (.pidPersonalDataTitle, "pid_inspection.pid_personal_data.title"),
      (.pidPersonalDataBanner, "pid_inspection.pid_personal_data.banner"),
      (.eaaDetailedDataTitle, "eaa_inspection.eaa_detailed_data.title"),
      (.eaaDetailedDataBanner, "eaa_inspection.eaa_detailed_data.banner")
    ]

    for (key, rawKey) in keys {
      let value = key.toString

      XCTAssertFalse(value.isEmpty, "Expected a non-empty localized value for \(rawKey)")
      XCTAssertNotEqual(value, rawKey, "Expected a translated value, not the raw key for \(rawKey)")
    }
  }

  func test_handWrittenTableKey_resolvesToTranslatedValue() {
    let rawKey = "eid_setup.one_time_last_retry_intro.image_a11y"
    let value = LocalizableStringKey.eidSetupOneTimeLastRetryIntroImageA11y.toString

    XCTAssertFalse(value.isEmpty, "Expected a non-empty localized value for \(rawKey)")
    XCTAssertNotEqual(value, rawKey, "Expected a translated value from AppLocalizable, not the raw key")
  }
}
