// Starts the nightly quality checks: Cloudflare's Cron Trigger
// (cloudflare.config.ts) runs this Worker, and it asks GitHub to start
// quality.yml on main, as `gh workflow run quality.yml -f report_issue=true`
// would. GitHub's own schedule started the repository's runs hours late, so the
// clock is here.
//
// It acts as a GitHub App installed on clairbrowser/clair with Actions read
// and write and nothing else, so no person's token is involved and nothing
// expires. Its two secrets are the App's client ID and private key (README.md).

const api = "https://api.github.com";
const owner = "clairbrowser";
const repository = "clair";

// github(path, token[, body]): a GET, or a POST when there is a body. Throws
// on a refusal, which marks the invocation as failed in the Worker's logs.
async function github(path, token, body) {
  const response = await fetch(`${api}${path}`, {
    method: body === undefined ? "GET" : "POST",
    headers: {
      Accept: "application/vnd.github+json",
      Authorization: `Bearer ${token}`,
      "Content-Type": "application/json",
      // GitHub refuses a request without one.
      "User-Agent": "clair-nightly-quality",
      "X-GitHub-Api-Version": "2022-11-28",
    },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const text = await response.text();
  if (!response.ok) {
    throw new Error(`GitHub answered ${response.status} to ${path}: ${text}`);
  }
  return text ? JSON.parse(text) : null;
}

function base64url(bytes) {
  return btoa(String.fromCharCode(...bytes))
    .replaceAll("+", "-")
    .replaceAll("/", "_")
    .replaceAll("=", "");
}

function encoded(value) {
  return base64url(new TextEncoder().encode(JSON.stringify(value)));
}

// appToken(clientID, privateKey): the short-lived token that proves the
// request comes from the App, signed with its private key.
async function appToken(clientID, privateKey) {
  // GitHub hands the key out as PKCS#1, which Web Crypto can't read.
  if (!privateKey.includes("BEGIN PRIVATE KEY")) {
    throw new Error("The App's private key must be PKCS#8: convert it with openssl (README.md).");
  }
  const der = Uint8Array.from(atob(privateKey.replace(/-----[^-]+-----|\s/g, "")), (character) =>
    character.charCodeAt(0),
  );
  const algorithm = { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" };
  const key = await crypto.subtle.importKey("pkcs8", der, algorithm, false, ["sign"]);
  // A minute back for a clock that runs ahead of GitHub's, and five to live.
  const now = Math.floor(Date.now() / 1000);
  const unsigned = `${encoded({ alg: "RS256", typ: "JWT" })}.${encoded({ iat: now - 60, exp: now + 300, iss: clientID })}`;
  const signature = await crypto.subtle.sign(algorithm, key, new TextEncoder().encode(unsigned));
  return `${unsigned}.${base64url(new Uint8Array(signature))}`;
}

export default {
  async scheduled(_controller, env) {
    const app = await appToken(env.NIGHTLY_QUALITY_APP_CLIENT_ID, env.NIGHTLY_QUALITY_APP_PRIVATE_KEY);
    const installation = await github(`/repos/${owner}/${repository}/installation`, app);
    // An hour's token, for this repository's Actions only.
    const { token } = await github(`/app/installations/${installation.id}/access_tokens`, app, {
      repositories: [repository],
      permissions: { actions: "write" },
    });
    // report_issue makes the run report to the quality-failure issue.
    await github(`/repos/${owner}/${repository}/actions/workflows/quality.yml/dispatches`, token, {
      ref: "main",
      inputs: { report_issue: "true" },
    });
    console.log("Started the quality checks on main.");
  },
};
