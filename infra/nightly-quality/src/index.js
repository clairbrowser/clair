// Starts the nightly quality checks: a Cron Trigger (cloudflare.config.ts) runs
// this Worker, and it asks GitHub to start quality.yml on main, as
// `gh workflow run quality.yml -f report_issue=true` would. GitHub's own
// schedule started the repository's runs hours late, so the clock is here.
//
// GITHUB_TOKEN is a Worker secret: a fine-grained token for clairbrowser/clair
// with Actions read and write and nothing else (../README.md).

const dispatchURL =
  "https://api.github.com/repos/clairbrowser/clair/actions/workflows/quality.yml/dispatches";

export default {
  async scheduled(_controller, env) {
    const response = await fetch(dispatchURL, {
      method: "POST",
      headers: {
        Accept: "application/vnd.github+json",
        Authorization: `Bearer ${env.GITHUB_TOKEN}`,
        "Content-Type": "application/json",
        // GitHub refuses a request without one.
        "User-Agent": "clair-nightly-quality",
        "X-GitHub-Api-Version": "2022-11-28",
      },
      // report_issue makes the run report to the quality-failure issue.
      body: JSON.stringify({ ref: "main", inputs: { report_issue: "true" } }),
    });
    // Throwing marks the invocation as failed in the Worker's logs.
    if (!response.ok) {
      throw new Error(`GitHub answered ${response.status}: ${await response.text()}`);
    }
    console.log("Started the quality checks on main.");
  },
};
