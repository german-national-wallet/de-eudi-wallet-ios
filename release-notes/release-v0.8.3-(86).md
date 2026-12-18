### Release v0.8.3 (86)

**Features**

- The remaining number of PIN entry attempts is now displayed after an incorrect entry.
- Improved error handling and user facing error messages for potential backend errors.
- A universal link is now used as the authorization-code flow redirect URL.
- Added a 'Report to DPA' (Data Protection Authority) feature during presentation.
- PIN session token and revocation code are now encrypted in both directions.
- Updated and improved the explanatory text throughout the onboarding screens.
- Issuance and expiration dates are now properly derived and displayed in credential details.

**Fixes**

- Credentials of docType/vct PID can only be issued by certified PID provider for Germany.
- Improved error handling for an expired response URI, and honor the redirect_uri provided.
- Fixed an issue that prevented mDL issuance from succesfully completing.
- Fixed errors occuring during Transport PIN / CAN entry.
- Improved error handling during request timeouts.
- Recover from KEY_ALREADY_REGISTERED during wallet registration.
- Fixed an issue where the displayed count of disclosable claims was incorrect.
- Fixed an issue where SD-JWT technical claims were improperly displayed alongside user data claims shared.
