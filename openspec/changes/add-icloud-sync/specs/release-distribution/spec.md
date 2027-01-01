# Spec Delta

## ADDED Requirements

### Requirement: Releases can use iCloud
Each release's `Clair.app` SHALL be signed for Clair's iCloud container and for push notifications, with the provisioning profile that allows both embedded. A package built without the profile, as every local and test one is, SHALL carry none of those entitlements and SHALL launch.

#### Scenario: A release
- **WHEN** a released Clair is installed on a Mac signed in to iCloud
- **THEN** it launches, and "Sync with iCloud" can be turned on

#### Scenario: An ad hoc package
- **WHEN** Clair is packaged without a signing identity
- **THEN** it launches, and its signature has no iCloud or push entitlement

## MODIFIED Requirements

### Requirement: Credentials checked before packaging
The release process SHALL check its signing and notarization credentials before packaging. It SHALL stop when the Developer ID identity is missing, the certificate has expired, Apple rejects the App Store Connect API key, or the provisioning profile is missing, has expired, is for another app, doesn't allow Clair's iCloud container and push notifications, or doesn't list the signing certificate. It SHALL warn when the certificate has fewer than 30 days left.

#### Scenario: Expired certificate
- **WHEN** a release reaches packaging with an expired Developer ID certificate
- **THEN** it stops before packaging, with an error saying the certificate expired and how to replace it

#### Scenario: Certificate close to expiry
- **WHEN** a release reaches packaging with a certificate that has 20 days left
- **THEN** it warns about the expiry and continues

#### Scenario: Rejected API key
- **WHEN** a release reaches packaging with an App Store Connect API key that Apple rejects
- **THEN** it stops before packaging, with an error naming the API key secrets

#### Scenario: A renewed certificate with the old profile
- **WHEN** the certificate's secret was updated and the profile still lists only the earlier certificate
- **THEN** the release stops before packaging, with an error saying to make a profile with the new certificate and which secret to update

#### Scenario: A profile for another app
- **WHEN** the profile's App ID isn't `com.clairbrowser.clair`
- **THEN** the release stops before packaging, with an error naming both IDs
