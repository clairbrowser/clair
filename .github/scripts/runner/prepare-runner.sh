#!/usr/bin/env bash
# Prepare a GitHub-hosted Linux runner for the patch check: free disk space
# and install the Python packages that fetching needs. The patch check fetches
# Chromium's source, about 13 GB with its git objects, and a hosted runner
# guarantees 14 GB free.
#
# It deletes preinstalled software, so it refuses to run anywhere but on a
# Linux runner in GitHub Actions.

set -euo pipefail

if [[ "$(uname -s)" != Linux || "${GITHUB_ACTIONS-}" != true ]]; then
  echo "prepare-runner: for a GitHub-hosted Linux runner only: it deletes preinstalled software." >&2
  exit 1
fi

echo "::group::Disk before cleanup"
df -h /
echo "::endgroup::"

# The largest toolchains the image ships that the patch check doesn't use.
sudo rm -rf /usr/local/lib/android /usr/share/dotnet /opt/ghc /usr/local/.ghcup \
  /opt/hostedtoolcache/CodeQL /usr/share/swift

# gclient's gsutil, which fetches the PGO profiles, needs both.
python3 -m pip install --disable-pip-version-check PySocks httplib2

echo "::group::Disk after cleanup"
df -h /
echo "::endgroup::"
