### Release v0.6.12 (85)

**Features**

- Added improved error dialogs which now include sections with the Trace ID and the ability to copy the last 5 minutes worth of logs for submitting a diagnostic report, if the user chooses.
- Improved the explanatory text on all screens, both the original German and localized English.
- Improved the credential presentation and inspection screens, which now include issuer data as provided in the Registration certificate.
- Added new loading and transition screens, and improved existing ones.
- The Accessibility Statement is now linked from the Settings menu.
- Added an in-app QR code scanner.
- Updated "?" buttons on numerous screens to open relevant help pages in the in-app browser.

**Fixes**

- Fixed an issue where the WTE of the refresh-token key was bound to the wrong nonce.
- Fixed an issue where the minimum app version was not properly enforced.
- Fixed an issue where the NFC animations incorrectly played on a loop.
- The Reject and Close buttons did not function during Digital ID issuance.
- Fixed an issue where the `iss` parameter in the Authorization Response was not validated.
- The wallet correctly locks after account revocation.
