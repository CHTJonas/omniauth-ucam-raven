# Changelog

This project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [3.0.0] - UNRELEASED

### Breaking changes

* Require OmniAuth 2.1 or later; OmniAuth 1.x is no longer supported.
* Rename the auth strategy from `ucamraven` to `ucam-raven` to match the gem name. N.B. this changes the request and callback paths to `/auth/ucam-raven` and `/auth/ucam-raven/callback`.
* Load RSA keys from a single specified directory.
* Remove email from the authentication info hash.

### Other changes

* Fix exception raised when `WLS-Response` parameter is missing from the callback request.
* Migrate from `URI::encode` to `CGI::escape`.
* Replace dead links to the Raven project pages with mirrored versions.
* Rename the default branch to `main`.
* Add a test suite.
* Run the test suite automatically with GitHub Actions on each push and pull request.
* Add gem metadata linking to the source code, changelog and bug tracker.

## [2.0.1] - 2020-06-03

* Cast the RSA key ID to an integer when verifying authentication signatures.

## [2.0.0] - 2020-05-27

* Add support for the SRCF Goose authentication service.
* Add support for multiple signing keys.
* Return an error if the authentication response is issued too far into the future from a local perspective.
* Improve compliance of the skew parameter with the WebAuth protocol.
* Raise an exception if RSA key file path and/or ID are not present.
* Improve documentation and example code.
* Bump internal dependencies.

## [1.0.1] - 2018-11-15

* No user-facing changes.
* Bump internal rack version to 2.0.6 in order to patch a DoS vulnerability (CVE-2018-16468).

## [1.0.0] - 2018-11-04

* Initial release.

[3.0.0]: https://github.com/CHTJonas/omniauth-ucam-raven/compare/v2.0.1...HEAD
[2.0.1]: https://github.com/CHTJonas/omniauth-ucam-raven/compare/v2.0.0...v2.0.1
[2.0.0]: https://github.com/CHTJonas/omniauth-ucam-raven/compare/v1.0.1...v2.0.0
[1.0.1]: https://github.com/CHTJonas/omniauth-ucam-raven/compare/v1.0.0...v1.0.1
[1.0.0]: https://github.com/CHTJonas/omniauth-ucam-raven/releases/tag/v1.0.0
