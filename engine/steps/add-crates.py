#!/usr/bin/env python3
# Copyright 2026 The Clair Authors
# You can use, redistribute, and/or modify this source code under
# the terms of the GPL-3.0 license that can be found in the LICENSE file.
"""Add the Rust crates Clair's code needs to a Chromium source tree.

    add-crates.py <ungoogled utils dir> <cache dir> <crates.ini> <chromium-src>

Downloads each crate the INI names from crates.io into the cache, checks its
hash, and unpacks it at its output path. build.sh runs it as part of Clair's
layer, before the overlay, which holds the crates' BUILD.gn files, is copied.

- Every crate must declare a hash, since the downloader checks only the hashes
  a section declares.
- A cached archive whose hash is wrong is downloaded again, once.
- An output path the tree already has fails the step: Chromium has gained the
  crate, and Clair's copy would mix with it.
- Each unpacked file gets the current time in place of the archive's. The
  in-place update (sync_tree.py) tells the layer's files by their times.
"""

import os
import subprocess
import sys
from pathlib import Path


class CrateError(Exception):
    """A crate that can't be added."""


def retrieve(downloads, info, cache_dir):
    """Downloads every crate into the cache and checks its hash."""
    refreshed = set()
    while True:
        downloads.retrieve_downloads(info, cache_dir, None, show_progress=False)
        try:
            downloads.check_downloads(info, cache_dir, None)
            return
        except downloads.HashMismatchError as error:
            archive = Path(error.args[0])
            if archive in refreshed:
                raise CrateError(f'{archive.name} does not match its hash') from error
            print(f'add-crates: {archive.name} does not match its hash; downloading it again')
            archive.unlink()
            refreshed.add(archive)


def touch_files(directory):
    """Gives every file under the directory the current time."""
    count = 0
    for root, _, files in os.walk(directory):
        for name in files:
            os.utime(os.path.join(root, name), follow_symlinks=False)
            count += 1
    return count


def add_crates(downloads, cache_dir, ini_path, tree):
    """Adds the INI's crates to the tree and returns how many there are."""
    info = downloads.DownloadInfo([ini_path])
    crates = list(info.properties_iter())
    unhashed = sorted(name for name, properties in crates if not properties.hashes)
    if unhashed:
        raise CrateError(f'{ini_path.name} declares no hash for: {", ".join(unhashed)}')
    for name, properties in crates:
        if os.path.lexists(tree / properties.output_path):
            raise CrateError(f'the tree already has {properties.output_path} (for {name})')

    cache_dir.mkdir(parents=True, exist_ok=True)
    retrieve(downloads, info, cache_dir)
    for _, properties in crates:
        # The extractor creates only the last component of an output path.
        (tree / properties.output_path).mkdir(parents=True)
    downloads.unpack_downloads(info, cache_dir, None, tree)
    for name, properties in crates:
        if not touch_files(tree / properties.output_path):
            raise CrateError(f'{name} unpacked no files')
    return len(crates)


def main(argv):
    if len(argv) != 5:
        print(f'usage: {argv[0]} <utils dir> <cache dir> <crates.ini> <chromium-src>',
              file=sys.stderr)
        return 2
    utils_dir, cache_dir, ini_path, tree = (Path(path) for path in argv[1:])
    if not ini_path.is_file():
        print(f'add-crates: not a file: {ini_path}', file=sys.stderr)
        return 1
    if not tree.is_dir():
        print(f'add-crates: Chromium source not found: {tree}', file=sys.stderr)
        return 1

    # ungoogled-chromium's downloader, which the toolchains are fetched with.
    sys.path.insert(0, str(utils_dir))
    import downloads  # pylint: disable=import-outside-toplevel

    try:
        count = add_crates(downloads, cache_dir, ini_path, tree)
    except (CrateError, OSError, subprocess.CalledProcessError) as error:
        print(f'add-crates: {error}', file=sys.stderr)
        return 1
    print(f'add-crates: added {count} crates')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
