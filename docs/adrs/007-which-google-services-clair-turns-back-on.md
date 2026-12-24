---
status: accepted
date: 2026-11-17
decision-makers: itsjoshpark
---

# Which Google services Clair turns back on

## Context and Problem Statement

ungoogled-chromium removes every Google service, the ones that protect users among them. Clair turned three back on, one change at a time: the Chrome Web Store, the store's update checks with the flags that say Google pulled an extension, and the certificate data (CRLSet and the PKI metadata component). Each was decided on its own, and each rewrote the same requirements of `chromium-engine`.

The flags showed how little choice there is. The `_malware`, `_policy_violation` and `_potentially_uws` flags exist only in the JSON update protocol that `UpdateService` speaks, not in the XML one `ExtensionDownloader` speaks; Safe Browsing's extension blocklist is compiled out; and the store's metadata service (`CWSInfoService`) runs only with Google Chrome's own API key. So the store's update check is the only way Clair can learn that an extension was pulled.

What may Clair turn back on, and how is that decided from now on?

## Decision Drivers

* Users keep the protection Chrome's users get from Google's feeds.
* Clair sends Google as little as each service needs, and no usage, activity, device or identifying data.
* Turning a service on is a product decision, not something a patch does in passing.
* The engine stays cheap to move to a new Chromium ([ADR 002](002-how-clairs-interface-integrates-with-chromium.md)).

## Considered Options

* One rule in `chromium-engine`: only the store, or a feed that protects users
* Decide each exception on its own
* Build on plain Chromium, and remove the Google traffic Clair doesn't want

## Decision Outcome

Chosen option: "One rule in `chromium-engine`", the requirement "Google services Clair turns back on". Only the store itself, or a Google feed that protects users from harm, is eligible. Google Search with its suggestions joined the list later, as the default search engine: `search-engine` says what it sends, the typed query and the profile's Google cookies among it. The change that turns one on adds it to the requirement's list and says what each request sends and why each field is needed. No service sends usage, activity, device or identifying data beyond those cookies. Convenience services (sync, translation, field trials) are outside the rule on purpose: turning one on needs a change that amends the rule.

How it is built:

* Store extensions update through `UpdateService` at Google's update service, and everything else stays on `ExtensionDownloader`.
* Revocation comes from CRLSet alone. Online checks (OCSP, or CRL fetches from each CA) contact the CA on every connection and fail open, and there is no setting to turn the CRLSet check off, as Chrome and Arc have none.
* The update-check filter in `engine/patches/clair/restore-web-store.patch` lets through only the components on the list. Chromium still registers its others (Widevine, optimization hints, origin trials), so `update_client` logs an error for each at every check: expected noise.

### Consequences

* Good, because a new feed changes one list, and the criterion is written down.
* Good, because the exceptions take about twenty hunks.
* Bad, because every running Clair contacts Google about a minute after launch and every five hours. That tells Google, by IP address, that a Chromium-based browser of this version is running. The request carries no identifier.
* Bad, because the certificate data gives Google the same levers over Clair as over Chrome: `ct_config.pb` can carry `disable_ct_enforcement`, Google's emergency switch for Certificate Transparency, and `crs.pb` can change the trusted roots between engine releases. Without the component, Certificate Transparency and the static pins switch themselves off 10 weeks after dates fixed in Chromium's source, which rebuilding Clair doesn't reset.
* Neutral, because the HSTS preload list has no component: Clair enforces the compiled-in list at any age, so a site that left the list stays HTTPS-only until the next engine.
* Neutral, because Google's other features (Lens, the doodle, Google's own New Tab page, AI mode) stay dead: they build their addresses from `{google:baseURL}` and `google_util`, which domain substitution rewrites.

### Confirmation

* `chromium-engine`'s scenarios "No Google service traffic on an idle first launch" and "Google contacted only for store extensions".
* To check that Google's update service still answers Clair's stripped requests, send one by hand: a JSON update check with only `appid`, `version`, `installsource`, the product and its version, `@os`, `arch`, `os.platform`, `os.arch`, and a random `sessionid` and `requestid`. In November 2026 it returned `"_malware":"true"` for a pulled extension as the product `chromiumcrx`, and the current CRLSet (app ID `hfnkpimlhhgieaddgfemjhofmfblmnib`, from version `0.0.0.0`) as the product `chromium`. Repeat it when flags or lists seem to stop arriving: Google could start to require a field Clair strips.

## Pros and Cons of the Options

### One rule in `chromium-engine`

* Good, because the privacy and patch-limit requirements refer to the rule and stop naming each service.
* Bad, because a feed that protects users still tells Google that Clair is running.

### Decide each exception on its own

* Bad, because the criterion stays implicit and each change rewrites the same requirements.

### Build on plain Chromium

* Good, because the services are simply there, and convenience services could follow.
* Bad, because ungoogled-chromium's 112 patches, its domain substitution and its pruning would be Clair's to maintain at every Chromium release.
* Neutral, because it is worth another look if sync or translation become wanted.
