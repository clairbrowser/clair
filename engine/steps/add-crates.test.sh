#!/bin/bash
# Tests for engine/steps/add-crates.py, which build.sh runs to add Clair's Rust
# crates to the Chromium tree. Run directly: ./engine/steps/add-crates.test.sh
#
# ungoogled-chromium's downloads.py is replaced by a stub with the same
# interface that copies "downloads" from a folder, so the test runs without the
# submodule or the network.

set -uo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo="$(cd "$script_dir/../.." && pwd)"
add_crates="$script_dir/add-crates.py"

failures=0
workdir="$(mktemp -d)"
trap 'rm -rf "$workdir"' EXIT

check() {
  local description="$1" condition="$2"
  if [[ "$condition" == "pass" ]]; then
    echo "ok       $description"
  else
    echo "FAIL     $description"
    failures=$((failures + 1))
  fi
}

utils="$workdir/utils"
mkdir -p "$utils"
cat >"$utils/downloads.py" <<'PY'
import configparser
import hashlib
import os
import shutil
import tarfile
from pathlib import Path


class HashMismatchError(BaseException):
    pass


class DownloadInfo:
    class _Properties:
        def __init__(self, section):
            self._section = section

        def __getattr__(self, name):
            if name == 'hashes':
                value = self._section.get('sha256')
                return {'sha256': value} if value else {}
            return self._section.get(name)

    def __init__(self, ini_paths):
        self._data = configparser.ConfigParser()
        for path in ini_paths:
            self._data.read(path)

    def properties_iter(self):
        return [(name, self._Properties(self._data[name])) for name in self._data.sections()]


def retrieve_downloads(info, cache_dir, _components, show_progress):
    for name, properties in info.properties_iter():
        target = cache_dir / properties.download_filename
        if not target.exists():
            with open(os.environ['DOWNLOAD_CALLS'], 'a', encoding='utf-8') as calls:
                calls.write(name + '\n')
            shutil.copyfile(properties.url, target)


def check_downloads(info, cache_dir, _components):
    for _, properties in info.properties_iter():
        path = cache_dir / properties.download_filename
        if hashlib.sha256(path.read_bytes()).hexdigest() != properties.hashes['sha256']:
            raise HashMismatchError(path)


def unpack_downloads(info, cache_dir, _components, output_dir):
    for _, properties in info.properties_iter():
        with tarfile.open(cache_dir / properties.download_filename) as archive:
            for member in archive.getmembers():
                member.name = str(Path(member.name).relative_to(properties.strip_leading_dirs))
                archive.extract(member, output_dir / properties.output_path)
PY

# A crate as crates.io serves it: a gzipped tar of one folder, with old times.
server="$workdir/server"
mkdir -p "$server/one-1.2.3/src"
echo 'pub fn one() {}' >"$server/one-1.2.3/src/lib.rs"
echo '[package]' >"$server/one-1.2.3/Cargo.toml"
find "$server/one-1.2.3" -exec touch -t 200607240121 {} +
COPYFILE_DISABLE=1 tar -czf "$server/one-1.2.3.crate" -C "$server" one-1.2.3
hash="$(shasum -a 256 <"$server/one-1.2.3.crate" | cut -d ' ' -f 1)"

# crate_ini <file> [hash]: an INI of the one crate, with no hash line if none is given.
crate_ini() {
  cat >"$1" <<EOF2
[one]
version = 1.2.3
url = $server/one-%(version)s.crate
download_filename = one-%(version)s.crate.tar.gz
strip_leading_dirs = one-%(version)s
output_path = third_party/rust/chromium_crates_io/vendor/one-v1
EOF2
  [[ -z "${2-}" ]] || echo "sha256 = $2" >>"$1"
}
crate_ini "$workdir/crates.ini" "$hash"
crate_ini "$workdir/wrong.ini" "$(printf '0%.0s' {1..64})"
crate_ini "$workdir/unhashed.ini"

vendor=third_party/rust/chromium_crates_io/vendor
export DOWNLOAD_CALLS="$workdir/calls"
# run <tree> <ini>: sets output and status.
run() {
  mkdir -p "$workdir/$1"
  : >"$DOWNLOAD_CALLS"
  output="$(python3 "$add_crates" "$utils" "$workdir/cache" "$workdir/$2" "$workdir/$1" 2>&1)"
  status=$?
}

touch "$workdir/stamp"
sleep 1
run tree crates.ini
[[ $status -eq 0 && "$(cat "$workdir/tree/$vendor/one-v1/src/lib.rs")" == "pub fn one() {}" ]] &&
  result=pass || result=fail
check "downloads a crate and unpacks it without its top folder" "$result"
old="$(find "$workdir/tree" -type f ! -newer "$workdir/stamp")"
[[ $status -eq 0 && -z "$old" ]] && result=pass || result=fail
check "every unpacked file has a new modification time" "$result"

run cached crates.ini
[[ $status -eq 0 && ! -s "$DOWNLOAD_CALLS" && -f "$workdir/cached/$vendor/one-v1/Cargo.toml" ]] &&
  result=pass || result=fail
check "a cached crate isn't downloaded again" "$result"

echo damaged >"$workdir/cache/one-1.2.3.crate.tar.gz"
run damaged crates.ini
[[ $status -eq 0 && "$(wc -l <"$DOWNLOAD_CALLS" | tr -d ' ')" == 1 ]] && result=pass || result=fail
check "a cached crate with a wrong hash is downloaded again" "$result"

run wrong wrong.ini
[[ $status -ne 0 && "$output" == *"one-1.2.3.crate.tar.gz does not match its hash"* ]] &&
  result=pass || result=fail
check "a download with a wrong hash fails and is named" "$result"
[[ ! -e "$workdir/wrong/third_party" ]] && result=pass || result=fail
check "nothing is unpacked after a wrong hash" "$result"

run unhashed unhashed.ini
[[ $status -ne 0 && "$output" == *"unhashed.ini declares no hash for: one"* && ! -s "$DOWNLOAD_CALLS" ]] &&
  result=pass || result=fail
check "a crate with no hash is refused by name, and nothing is downloaded" "$result"

run tree crates.ini
[[ $status -ne 0 && "$output" == *"the tree already has $vendor/one-v1"* ]] && result=pass || result=fail
check "a crate the tree already has is refused" "$result"

# The repository's own list, and the build files that go with it.
problems="$(python3 - "$repo" <<'PY'
import configparser
import re
import sys
from pathlib import Path

repo = Path(sys.argv[1])
data = configparser.ConfigParser()
data.read(repo / 'engine/crates.ini')
build_files = repo / 'engine/overlay/third_party/rust'
expected = set()
for name in data.sections():
    section = data[name]
    if not re.fullmatch(r'[0-9a-f]{64}', section.get('sha256', '')):
        print(f'{name}: no sha256')
    if not section['url'].startswith('https://static.crates.io/crates/'):
        print(f'{name}: not from crates.io')
    vendored = Path(section['output_path']).name
    epoch = vendored[len(name) + 1:]
    folder = Path(name.replace('-', '_')) / epoch
    expected.add(str(folder))
    for file in ('BUILD.gn', 'README.chromium'):
        path = build_files / folder / file
        if not path.is_file():
            print(f'{name}: no {folder / file}')
            continue
        text = path.read_text(encoding='utf-8')
        if section['version'] not in text or (file == 'BUILD.gn' and f'vendor/{vendored}/' not in text):
            print(f'{name}: {folder / file} is for another version')
        if file == 'README.chromium' and not re.search(r'^License: \S', text, re.M):
            print(f'{name}: {folder / file} names no license')
        if 'License File: LICENSE\n' in text and not (path.parent / 'LICENSE').is_file():
            print(f'{name}: {folder / file} names a license file that is missing')
found = {str(path.parent.relative_to(build_files)) for path in build_files.glob('*/*/BUILD.gn')}
for extra in sorted(found - expected):
    print(f'{extra}: a BUILD.gn for a crate crates.ini lacks')
if not expected:
    print('crates.ini names no crate')
PY
)" || problems+=" the check itself failed"
[[ -z "$problems" ]] && result=pass || result=fail
check "every crate in crates.ini has a hash, and build files for its version" "$result"
[[ -z "$problems" ]] || echo "$problems"

if ((failures > 0)); then
  echo "$failures test(s) failed"
  exit 1
fi
echo "all tests passed"
