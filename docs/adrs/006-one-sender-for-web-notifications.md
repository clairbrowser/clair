---
status: accepted
date: 2026-12-11
decision-makers: itsjoshpark
---

# One sender for web notifications

## Context and Problem Statement

System Settings › Notifications listed Clair twice. macOS gives an entry to every bundle that sends a notification, and Clair had two:

* `com.clairbrowser.clair`, the app. Chromium sends most web notifications from the browser process, as banners, which macOS removes after a few seconds.
* `com.clairbrowser.clair.framework.AlertNotificationService`, `Clair Helper (Alerts).app`. Chromium sends notifications that never time out from this helper, as alerts that stay until dismissed: a site's `requireInteraction` notifications, and progress notifications. An app's `NSUserNotificationAlertStyle` sets one default style for all its notifications, so stock Chromium uses a second bundle to get the alert style (`chrome/BUILD.gn`).

Each entry has its own switches, so a user who turned Clair's notifications off could still get them from the other entry.

Which bundles should send Clair's web notifications, and what becomes of notifications that ask to stay on screen?

## Decision Drivers

* Clair appears once in System Settings, and its switches there cover every notification it sends.
* The user decides how Clair's notifications look, with the controls macOS gives every app.
* A small Chromium patch that rebases easily ([ADR 002](002-how-clairs-interface-integrates-with-chromium.md)).
* No change to the app's bundle ID ("Identifiers: never change these" in `CLAUDE.md`).

## Considered Options

* Every notification from the app, as a banner
* Stock Chromium: banners from the app, alerts from the Alerts helper
* Every notification from the Alerts helper
* Give the Alerts helper the app's bundle ID

## Decision Outcome

Chosen option: "Every notification from the app, as a banner", because it is the only option that lists Clair once, under the app's own name and ID, with one small patch.

* `engine/patches/clair/single-notification-entry.patch` makes `IsAlertNotificationMac` (`chrome/browser/notifications/mac/notification_utils.cc`) return false. `NotificationPlatformBridgeMac` then sends every notification to its banner dispatcher, which runs in the browser process.
* The same patch stops `NotificationDispatcherMojo`'s constructor (`notification_dispatcher_mojo.cc`) from starting the alert dispatcher's service. Stock Chromium starts each dispatcher's service once at start-up, to ask for permission on first run, and the alert service's start launched the Alerts helper at every start-up, where it read Clair's notification settings from macOS. The banner dispatcher still starts its service, so the first-run request for permission is unchanged. With no service running, the alert dispatcher's close and query calls return at once, so nothing else starts the helper.
* Clair does not support separate persistent notifications. A `requireInteraction` notification is shown in the style the user chose for Clair. That is banners by default, so the notification times out like any other. A user who wants notifications to stay chooses the Alerts style for Clair in System Settings, and then every Clair notification stays.
* The Alerts helpers (`Clair Helper (Alerts).app` and `Clair Helper (Aperitif Alerts).app`) still ship and are signed by `package.sh`, unused. Removing them would mean patching `chrome/BUILD.gn` and the helper list Chromium launches from, for no change a user sees.
* Notifications from installed web apps are unchanged: when Chromium attributes them to an app shim, they still send from that shim, under the web app's own name, which is how macOS should list them.

### Consequences

* Good, because Clair has one entry in System Settings, and turning it off silences every web notification.
* Good, because the patch is two small hunks in two files and touches no build file.
* Good, because the helper process no longer launches, at start-up or when a site sends such a notification.
* Bad, because a site can no longer make one notification stay on screen while the rest time out. A calendar's or a call's reminder times out like any other unless the user chooses the Alerts style for all of Clair.
* Bad, because a progress notification also shows as a banner. Sites can't send these; only Chromium's own features can.
* Bad, because a Mac on which an older Clair already sent from the helper keeps that second entry until macOS prunes it. The patch stops new entries, but can't remove one macOS has already recorded.
* Bad, because alerts that an older Clair left on screen from the helper stay there until the user dismisses them: Clair no longer starts the helper that could close them.
* Neutral, because the unused helper bundles still ship.

### Confirmation

* With `tests/probe/pages/notification.html` served by `tests/probe/serve.sh` and notifications allowed for it, Clair shows both "Banner" and "Stays on screen". Both time out under the Banners style.
* No `Clair Helper (Alerts)` or `Clair Helper (Aperitif Alerts)` process starts, from Clair's launch through both notifications.
* On a Mac where Clair has never sent a notification, the usernoted database (`~/Library/Group Containers/group.com.apple.usernoted/db2/db`, table `app`) lists `com.clairbrowser.clair` and no `com.clairbrowser.clair.framework.alertnotificationservice` after that test.

## Pros and Cons of the Options

### Every notification from the app, as a banner

* Good, because there is one entry, under the app's name and ID.
* Good, because the user's choice of style in System Settings applies to every notification.
* Bad, because `requireInteraction` no longer works on its own; it depends on the style the user chose.

### Stock Chromium: banners from the app, alerts from the Alerts helper

* Good, because there is no patch, and `requireInteraction` notifications stay on screen by default.
* Bad, because Clair is listed twice, and the second entry has its own switches, which users don't expect.
* Bad, because the second entry appears only once a site sends such a notification, so it seems to come from nowhere.

### Every notification from the Alerts helper

* Good, because there is one entry, and `requireInteraction` notifications stay.
* Bad, because every notification stays on screen by default, which is noisy for chat and mail sites.
* Bad, because the entry belongs to the helper bundle, not the app, so its name and icon depend on the helper's `Info.plist` and strings, which Chromium doesn't localize (crbug.com/40751430).
* Bad, because every notification starts a helper process.
* Bad, because it still needs a patch, to send banners to the alert dispatcher.

### Give the Alerts helper the app's bundle ID

* Good, because macOS might merge the two into one entry while keeping both styles.
* Bad, because two bundles with one ID confuse Launch Services, which could then open the helper in place of the app (`scripts/run-local.sh` already unregisters the helpers it leaves behind for a similar reason).
* Bad, because the merged entry still has one style setting, so the helper's alert default would be lost or would apply to the app too.
* Bad, because it changes signing identifiers that `package.sh` and its test rely on.
