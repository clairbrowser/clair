// The Worker that starts the nightly quality checks (../README.md).
import { bindings, defineConfig, triggers } from "cf/config";
import * as entrypoint from "./src/index.js" with { type: "cf-worker" };

export default defineConfig({
	worker: {
		name: "clair-nightly-quality",
		compatibilityDate: "2026-12-17",
		entrypoint,
		// No URL: only the Cron Trigger runs it.
		workersDev: false,
		previewUrls: false,
		// Each night's invocation, and GitHub's answer when it refused.
		observability: { enabled: true, logs: { enabled: true } },
		env: {
			// A fine-grained GitHub token, set with `cf workers secrets update`.
			GITHUB_TOKEN: bindings.secret(),
		},
		// In UTC: 2am in New York in winter, 3am in summer. docs/testing.md
		// has the time too.
		triggers: [triggers.scheduled({ schedule: "0 7 * * *" })],
	},
});
