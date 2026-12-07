### Release v0.6.3 (84)

**Note:** All previous wallet data will be deleted when upgrading to this version.

**Features**

- The minimum supported iOS version is now 26.4.
- New dashboard design with new teaser cards for adding the PID and other credentials, and link to the credentials catalog. The separate "add credential" screen has been replaced.
- Opening the activity tab now requires device authentication.
- Activity log entries are now encrypted before they are stored.
- The Settings page now includes links to: Support/FAQ, About and Imprint, Privacy Policy and Terms and Conditions, all localized in DE or EN based on device settings.
- The wallet now enforces CRL revocation checks (with hard fail).
- Presentations are now refused when the relying party's registration certificate can't be validated.

## Fixes

- Fixed an invalid DPoP error during PID issuance.
- Fixed the wrong claim count shown during presentation.
- Fixed the wrong count shown inside the activity.
- The credential offer consent screen now shows the credential logo instead of the issuer logo from the issuer metadata.
