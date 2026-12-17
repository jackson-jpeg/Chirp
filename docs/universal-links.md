# Universal links for invites: turning them on for Release

Already in place (verified on `release-2.0.1`, nothing duplicated):

- Debug entitlements `v2/App/Chirp.entitlements` have `applinks:chirpchirps.com`.
- `site/.well-known/apple-app-site-association`: appID `2MU4PC84GZ.com.jacksonmsanger.chirpchirp` (matches `DEVELOPMENT_TEAM` and the bundle ID in `v2/project.yml`), components `/join` and `/join/`. `site-deploy/nginx.conf` serves it as `application/json`; `site-deploy/deploy.sh` validates it and checks it live.
- `ChirpApp` handles `onOpenURL` and `NSUserActivityTypeBrowsingWeb` through `Router.openInvite`, which uses `BirdhouseInvite.isInviteURL` / `parse(url:)` (ChirpCore), the same parser as the pasted-link field. `InviteTests` now also covers tapped https URLs (www, no trailing slash, wrong host or path, no key).

Release drops applinks (`v2/App/Chirp-Release.entitlements`, see `v2/project.yml` comments) because the App ID and the match AppStore profile have no Associated Domains. Signing a Release archive with applinks before that is fixed FAILS. To turn it on, in this order:

1. Jackson (Apple Developer portal): enable Associated Domains on the App ID `com.jacksonmsanger.chirpchirp`.
2. A session, with Jackson's okay for the Mac job: renew the profiles with fastlane match (AppStore, and Development for device builds) so they include Associated Domains.
3. A session: add `com.apple.developer.associated-domains` = `applinks:chirpchirps.com` to `Chirp-Release.entitlements`, then confirm `ios ship chirp` archives.
4. With Jackson's OK to deploy: the site file must be live (`site-deploy/deploy.sh`) BEFORE the app version ships; iOS fetches it at install time, so earlier installs miss it until updated.
5. Jackson on a real iPhone: tap an invite link in Messages; it must open the app, not Safari.

Unverified: the app target was not compiled here (no Swift on the VPS); a tap opening the app needs a device.
