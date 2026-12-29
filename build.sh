#!/usr/bin/env bash
# Build Clair for Apple Silicon macOS from the pinned ungoogled-chromium release.
#
# Adapted from ungoogled-chromium-macos's build.sh (BSD-3-Clause).
# The same stages run locally and in GitHub Actions, so CI can resume a build
# that is split across several jobs.

set -euo pipefail

usage() {
  cat <<'EOF'
Usage: ./build.sh [-c] [-d] [-k] [-j JOBS] [-s SDK_PATH] [-t SECONDS] [STAGE...]

Stages (run in the order given; default: all):
  fetch      Retrieve the Chromium source into build/src
  prepare    Prune binaries, apply all patches, add the crates in
             engine/crates.ini, copy engine/overlay/, rebrand UI strings,
             replace the icon and logos, apply domain substitution and
             unpack platform toolchains.
  update     Bring a tree prepared with -k up to date with Clair's patches
             in place, so ninja rebuilds only what changed. Falls back to
             "fetch prepare" when the tree can't be updated in place.
  configure  Write args.gn, bootstrap GN, build bindgen and Crubit's
             cc_bindings_from_rs, and run gn gen
  compile    Run ninja for Clair. With -t, stop after SECONDS and record
             build/compile_status as "running" so a later run can resume.
  all        fetch prepare configure compile

Options:
  -c           Patch-only mode, for any host: "./build.sh -c fetch prepare"
               shows that every patch, the overlay and the logos apply. It
               leaves out what needs a Mac, the platform toolchains and the
               compiling of the icon, so the tree can't be configured or
               compiled. Allows only the fetch and prepare stages.
  -d           Use the Chromium source archive instead of cloning
  -k           Keep a clone of the tree from before Clair's patches in
               build/base, so a later "update" can work in place (APFS only)
  -j JOBS      Run at most JOBS ninja jobs in parallel during compile
  -s SDK_PATH  Use this macOS SDK instead of the Xcode default. Its major
               version must be the one in engine/macos-sdk-major.
  -t SECONDS   Time limit for the compile stage
  -h           Show this help
EOF
}

_root_dir="$(cd "$(dirname "$0")" && pwd -P)"
_src_dir="$_root_dir/build/src"
_out_dir="$_src_dir/out/Default"
_main_repo="$_root_dir/ungoogled-chromium"
_engine_dir="$_root_dir/engine"
_status_file="$_root_dir/build/compile_status"
_prepared_stamp="$_src_dir/.clair_prepared"
# What prepare leaves in place of .clair_prepared in the patch-only mode (-c):
# a patched tree with no toolchains and Chromium's own app icon.
_patch_only_stamp="$_src_dir/.clair_patch_only"
# In-place updates: build/base is an APFS clone of build/src from before
# Clair's patches, base_key names the inputs it was made from, and layer_files
# lists the files Clair's patches and substitutions touched in build/src.
_base_dir="$_root_dir/build/base"
_next_dir="$_root_dir/build/next"
_base_key_file="$_root_dir/build/base_key"
_layer_file="$_root_dir/build/layer_files"
_layer_stamp="$_root_dir/build/layer_stamp"
_updating_file="$_root_dir/build/updating"
_sync_tree="$_engine_dir/steps/sync_tree.py"
# Bump when the steps that make the base change (pruning, ungoogled-chromium's
# patches, the toolchains), so existing bases are replaced.
_base_format=1

_check_only=false
_clone=true
_keep_base=false
_sdk_path=""
_time_limit=""
_ninja_jobs=()
while getopts ':cdkj:s:t:h' option; do
  case "$option" in
    c) _check_only=true ;;
    d) _clone=false ;;
    k) _keep_base=true ;;
    j)
      if [[ ! "$OPTARG" =~ ^[1-9][0-9]*$ ]]; then
        echo "Invalid job count: $OPTARG" >&2
        exit 1
      fi
      _ninja_jobs=(-j "$OPTARG")
      ;;
    s)
      if [[ ! -d "$OPTARG" || ! -f "$OPTARG/SDKSettings.json" ]]; then
        echo "Invalid macOS SDK directory: $OPTARG" >&2
        exit 1
      fi
      _sdk_path="$(cd "$OPTARG" && pwd -P)"
      ;;
    t) _time_limit="$OPTARG" ;;
    h) usage; exit 0 ;;
    *) usage >&2; exit 1 ;;
  esac
done
shift "$((OPTIND - 1))"

if $_check_only; then
  # The patch-only mode runs on any host (ci.yml's Patch check runs it on
  # Linux), and stops before anything that needs a Mac.
  if $_keep_base; then
    echo "-c can't be combined with -k: a patch-only tree is never updated in place." >&2
    exit 1
  fi
  if [[ $# -eq 0 ]]; then
    echo "-c needs its stages: ./build.sh -c fetch prepare" >&2
    exit 1
  fi
  for stage in "$@"; do
    if [[ "$stage" != fetch && "$stage" != prepare ]]; then
      echo "-c allows only the fetch and prepare stages, not $stage." >&2
      exit 1
    fi
  done
elif [[ "$(uname -m)" != "arm64" ]]; then
  echo "Clair builds only on Apple Silicon (arm64) Macs. \"./build.sh -c fetch prepare\" applies the patches on any host." >&2
  exit 1
fi

if [[ -n "$_sdk_path" ]]; then
  # build_bindgen.py asks xcrun for the SDK; SDKROOT controls that selection.
  export SDKROOT="$_sdk_path"
fi

_timeout_bin="$(command -v gtimeout || command -v timeout || true)"

# The key of the inputs that make the base: everything before Clair's patches.
base_key() {
  {
    echo "format $_base_format"
    echo "clone $_clone"
    echo "ungoogled-chromium $(git -C "$_main_repo" rev-parse HEAD)"
    cd "$_engine_dir" && shasum -a 256 downloads*.ini retrieve_and_unpack_resource.py
  } | shasum -a 256 | cut -c 1-16
}

clear_base() {
  rm -rf "$_base_dir" "$_next_dir"
  rm -f "$_base_key_file" "$_layer_file" "$_layer_stamp" "$_updating_file"
}

# Says which patch applies the series: the first on PATH, GNU's or Apple's.
print_patch_tool() {
  echo "patch: $(command -v patch || echo "not found") ($(patch --version 2>/dev/null | head -n 1))"
}

# Clair's layer: its patch series, its Rust crates, the overlay, UI string
# rebranding, the icon and logos, and domain substitution, applied to the tree
# in $1.
apply_layer() {
  local tree="$1"
  # Without fuzz, so a patch whose context has changed fails. Upstream's own
  # series keeps patch's defaults, since upstream tests it with them. Every
  # patch is tried: patch-no-fuzz.sh records the ones that don't apply and
  # leaves the tree as it was for them, and the build stops here, naming them
  # all, before the overlay is copied.
  local failed_list="$_root_dir/build/clair_patch_failures"
  : >"$failed_list"
  print_patch_tool
  CLAIR_PATCH_FAILURES="$failed_list" PATCH_BIN="$_engine_dir/steps/patch-no-fuzz.sh" \
    python3 "$_main_repo/utils/patches.py" apply "$tree" "$_engine_dir/patches"
  if [[ -s "$failed_list" ]]; then
    echo "These patches in engine/patches/series don't apply (a skipped patch can make a later one fail, so fix them from the top):" >&2
    local failed_patch
    while IFS= read -r failed_patch; do
      echo "clair-patch-failed: $failed_patch"
    done <"$failed_list"
    rm -f "$failed_list"
    exit 1
  fi
  rm -f "$failed_list"
  # The Rust crates Clair's code needs that Chromium's tree lacks. They're part
  # of the layer, not of the base, so a change to them updates the tree in
  # place. The overlay has their BUILD.gn files.
  python3 "$_engine_dir/steps/add-crates.py" "$_main_repo/utils" \
    "$_root_dir/build/download_cache" "$_engine_dir/crates.ini" "$tree"
  # Add Clair's new source files. Fails and names the file if one would shadow
  # a file that Chromium or a patch already has.
  "$_engine_dir/steps/apply-overlay.sh" "$tree" "$_engine_dir/overlay"
  # The native layer's contract (native/ClairHost.h) and the ungoogled-chromium
  # version, for the hook's overlay files in chrome/browser/clair/.
  "$_engine_dir/steps/install-native-contract.sh" "$tree" "$_root_dir"
  # Rebrand Chrome/Chromium as Clair in UI strings and their translations.
  python3 "$_engine_dir/steps/name_substitution.py" --sub -t "$tree"
  # Replace Chromium's app icon and product logos with Clair's. Fails and names
  # the path if a destination no longer exists in this Chromium version. The
  # patch-only mode checks every destination and copies the logos, but leaves
  # Chromium's app icon: compiling Clair's needs Xcode.
  local icon_options=()
  if $_check_only; then
    icon_options=(--no-compile)
  fi
  "$_engine_dir/steps/replace-icon-resources.sh" ${icon_options[@]+"${icon_options[@]}"} "$tree"
  # Leaves out the files that name the Chrome Web Store. Fails and names a file
  # that is no longer in ungoogled-chromium's list.
  local substitution_list="$_root_dir/build/domain_substitution.list"
  "$_engine_dir/steps/filter-domain-substitution.sh" \
    "$_main_repo/domain_substitution.list" \
    "$_engine_dir/steps/domain_substitution_exclude.list" \
    "$substitution_list"
  python3 "$_main_repo/utils/domain_substitution.py" apply \
    -r "$_main_repo/domain_regex.list" \
    -f "$substitution_list" \
    "$tree"
  rm -f "$substitution_list"
}

# Marks the time before a layer is applied, so record_layer can find the files
# it touched.
stamp_layer() {
  touch "$_layer_stamp"
  sleep 1
}

record_layer() {
  python3 "$_sync_tree" record --stamp "$_layer_stamp" --patches "$_engine_dir/patches" "$1"
}

stage_fetch() {
  rm -f "$_status_file"
  clear_base
  mkdir -p "$_root_dir/build/download_cache"
  if $_clone; then
    # Reuses an existing clone only when it is unmodified, so a patched tree is
    # always replaced by clean source.
    "$_engine_dir/retrieve_and_unpack_resource.py" -g arm64
  else
    # Unpacking over a patched tree would leave patch leftovers behind.
    rm -rf "$_src_dir"
    "$_engine_dir/retrieve_and_unpack_resource.py" -d -g arm64
  fi
}

stage_prepare() {
  if [[ -e "$_prepared_stamp" || -e "$_patch_only_stamp" ]]; then
    echo "build/src is already patched. Run the fetch stage again to start from clean source." >&2
    exit 1
  fi
  rm -rf "$_src_dir/out"
  mkdir -p "$_out_dir"

  clear_base

  python3 "$_main_repo/utils/prune_binaries.py" "$_src_dir" "$_main_repo/pruning.list"
  # Applies ungoogled-chromium's series, which stops at the first patch that
  # does not apply and names it, then (in apply_layer) Clair's engine/patches/series,
  # which names every patch that does not apply.
  print_patch_tool
  python3 "$_main_repo/utils/patches.py" apply "$_src_dir" "$_main_repo/patches"
  # The platform toolchains are macOS binaries that no patch touches, and
  # retrieve_and_unpack_resource.py unpacks them on a Mac only, so the
  # patch-only mode leaves them out.
  if ! $_check_only; then
    mkdir -p "$_src_dir/third_party/llvm-build/Release+Asserts"
    mkdir -p "$_src_dir/third_party/rust-toolchain/bin"
    "$_engine_dir/retrieve_and_unpack_resource.py" -p arm64
  fi
  # Old versions of the downloads stay in the cache otherwise.
  python3 "$_engine_dir/steps/prune-download-cache.py" "$_main_repo/utils" \
    "$_root_dir/build/download_cache" "$_main_repo/downloads.ini" "$_engine_dir/downloads-arm64.ini" \
    "$_engine_dir/crates.ini"

  if $_keep_base; then
    if python3 "$_sync_tree" clone "$_src_dir" "$_base_dir"; then
      base_key > "$_base_key_file"
    else
      echo "Can't clone build/src on this volume; later updates will start from fresh source." >&2
      _keep_base=false
    fi
  fi
  stamp_layer
  apply_layer "$_src_dir"
  if $_keep_base; then
    record_layer "$_src_dir" > "$_layer_file"
  fi

  if $_check_only; then
    touch "$_patch_only_stamp"
    echo "Every patch, the overlay and the logos apply. The tree is patch-only: it has no toolchains and Chromium's own app icon."
  else
    touch "$_prepared_stamp"
  fi
}

# A tree prepared with -c has no toolchains, so it can't be configured or
# compiled.
require_full_tree() {
  if [[ -e "$_patch_only_stamp" ]]; then
    echo "build/src was prepared in the patch-only mode (-c). Run \"./build.sh fetch prepare\" to build from it." >&2
    exit 1
  fi
}

stage_update() {
  local reason="" recorded current
  if [[ ! -e "$_prepared_stamp" ]]; then
    reason="build/src is not a prepared tree"
  elif [[ ! -d "$_base_dir" || ! -f "$_layer_file" || ! -f "$_base_key_file" ]]; then
    reason="the workspace has no base tree"
  elif [[ -e "$_updating_file" ]]; then
    reason="an earlier update did not finish"
  else
    recorded="$(head -c 64 "$_base_key_file" | tr -d '\n')"
    current="$(base_key)"
    if [[ ! "$recorded" =~ ^[0-9a-f]{16}$ ]]; then
      reason="build/base_key is not a base key (it may be corrupted)"
    elif [[ "$recorded" != "$current" ]]; then
      reason="build/base was made from other inputs (base key $recorded, now $current): the ungoogled-chromium commit, downloads*.ini, retrieve_and_unpack_resource.py or the base format changed"
    fi
  fi
  if [[ -n "$reason" ]]; then
    echo "Can't update build/src in place: $reason. Starting from fresh source."
    _keep_base=true
    stage_fetch
    stage_prepare
    return
  fi

  echo "Updating build/src in place"
  rm -rf "$_next_dir"
  python3 "$_sync_tree" clone "$_base_dir" "$_next_dir"
  stamp_layer
  # A patch that doesn't apply stops here, before build/src changes.
  apply_layer "$_next_dir"
  record_layer "$_next_dir" > "$_layer_file.new"
  rm -f "$_status_file"
  # Until the sync finishes, build/src is in an unknown state, and the next
  # update starts from fresh source.
  touch "$_updating_file"
  # Domain substitution keeps file times, so the layer lists don't name the
  # files it changes. Its list goes in too, so a file that joins or leaves the
  # substitution (engine/steps/domain_substitution_exclude.list) is updated.
  python3 "$_sync_tree" sync "$_next_dir" "$_src_dir" "$_layer_file" "$_layer_file.new" \
    "$_main_repo/domain_substitution.list"
  mv "$_layer_file.new" "$_layer_file"
  rm -f "$_updating_file"
  rm -rf "$_next_dir"
}

# retrieve_and_unpack_resource.py links the unpacked toolchains with absolute
# paths. When the workspace moves (the runner's folder is renamed or moved),
# those links dangle: point each one at the same file in this workspace.
relink_toolchains() {
  local link target rel
  while IFS= read -r link; do
    target="$(readlink "$link")"
    if [[ "$target" != /* || -e "$link" || "$target" != */build/src/* ]]; then
      continue
    fi
    rel="${target#*/build/src/}"
    if [[ -e "$_src_dir/$rel" ]]; then
      echo "Relinking $link to $_src_dir/$rel (was $target)"
      ln -sfn "$_src_dir/$rel" "$link"
    fi
  done < <(find "$_src_dir/third_party/rust-toolchain" "$_src_dir/third_party/llvm-build" \
    -type l 2>/dev/null || true)
}

stage_configure() {
  require_full_tree
  relink_toolchains
  # The engine key covers engine/macos-sdk-major, so an engine is always compiled
  # with an SDK of that major version.
  local sdk_major sdk_version
  sdk_major="$(tr -d '[:space:]' < "$_engine_dir/macos-sdk-major")"
  if [[ -n "$_sdk_path" ]]; then
    sdk_version="$(/usr/libexec/PlistBuddy -c 'Print :Version' "$_sdk_path/SDKSettings.plist" 2>/dev/null || true)"
  else
    sdk_version="$(xcrun --sdk macosx --show-sdk-version 2>/dev/null || true)"
  fi
  if [[ ! "$sdk_major" =~ ^[0-9]+$ || "${sdk_version%%.*}" != "$sdk_major" ]]; then
    echo "The engine builds with a macOS $sdk_major SDK (engine/macos-sdk-major), not ${sdk_version:-an unknown SDK}." >&2
    exit 1
  fi
  # mac_sdk_path is a symlink with a fixed name, so ninja doesn't see an SDK
  # change. Objects compiled with another SDK are deleted instead of mixed in.
  local sdk_link="$_out_dir/sdk/selected_macos_sdk"
  if [[ -f "$_out_dir/args.gn" && "$(readlink "$sdk_link" 2>/dev/null || true)" != "$_sdk_path" ]]; then
    echo "The macOS SDK changed; deleting out/Default to compile everything again."
    rm -rf "$_out_dir"
  fi
  local fresh_out=false
  if [[ ! -f "$_out_dir/args.gn" ]]; then
    fresh_out=true
  fi

  mkdir -p "$_out_dir"
  {
    cat "$_main_repo/flags.gn" "$_engine_dir/flags.macos.gn" "$_engine_dir/flags.clair.gn"
    echo 'target_cpu = "arm64"'
    if [[ -n "$_sdk_path" ]]; then
      echo 'mac_sdk_path = "//out/Default/sdk/selected_macos_sdk"'
    fi
  } > "$_out_dir/args.gn.new"
  # Rewritten only when it changes, so an unchanged configuration doesn't
  # make ninja regenerate the build files.
  if cmp -s "$_out_dir/args.gn.new" "$_out_dir/args.gn"; then
    rm "$_out_dir/args.gn.new"
  else
    mv "$_out_dir/args.gn.new" "$_out_dir/args.gn"
  fi

  if [[ -n "$_sdk_path" ]]; then
    # Chromium's sdk_inputs action requires its SDK path inside root_build_dir.
    mkdir -p "$_out_dir/sdk"
    ln -sfn "$_sdk_path" "$sdk_link"
  fi

  cd "$_src_dir"

  # Use Homebrew's esbuild in place of the prebuilt binary removed by pruning.
  # Its module is read and installed with the tree's own Node and npm, the
  # [nodejs] download in engine/downloads-arm64.ini, so the build needs no
  # Node on PATH.
  local esbuild_version esbuild_module node_bin
  esbuild_version="$(esbuild --version)"
  esbuild_module="$_root_dir/build/esbuild-node/node_modules/esbuild"
  node_bin="$_src_dir/third_party/node/mac_arm64/node-darwin-arm64/bin"
  if [[ ! -f "$esbuild_module/package.json" ]] ||
      [[ "$("$node_bin/node" -p 'require(process.argv[1]).version' "$esbuild_module/package.json")" != "$esbuild_version" ]]; then
    PATH="$node_bin:$PATH" "$node_bin/npm" install --prefix "$_root_dir/build/esbuild-node" --no-save --package-lock=false \
      --no-bin-links --ignore-scripts --omit=optional --no-audit --no-fund "esbuild@$esbuild_version"
  fi
  rm -rf third_party/devtools-frontend/src/node_modules/esbuild
  ln -s "$esbuild_module" third_party/devtools-frontend/src/node_modules/esbuild

  # GN and bindgen are built for a new out/Default only: bindgen is an input
  # of the bindgen actions, so a new copy would rerun them all.
  # Since Chromium 159, GN's bootstrap fetches its own clang with Google's
  # cipd unless CXX names a compiler; build GN with Xcode's, as before.
  if $fresh_out || [[ ! -x out/Default/gn ]]; then
    CXX=clang++ ./tools/gn/bootstrap/bootstrap.py -o out/Default/gn --skip-generate-buildfiles
  fi
  if $fresh_out || [[ ! -x third_party/rust-toolchain/bin/bindgen ]]; then
    ./tools/rust/build_bindgen.py --skip-test
  fi
  # Crubit's cc_bindings_from_rs (rust_crubit_root in engine/flags.macos.gn), built
  # with the tree's Rust toolchain (from ungoogled-chromium-macos's
  # build_crubit.sh). It links librustc_driver and libLLVM from rustc/lib.
  local rust_dir="third_party/rust-toolchain"
  local crubit_root="$rust_dir/crubit"
  if $fresh_out || [[ ! -x "$crubit_root/bin/cc_bindings_from_rs" ]]; then
    CARGO_HOME="$_src_dir/out/crubit/cargo_home" \
    RUSTC="$_src_dir/$rust_dir/bin/rustc" \
    RUSTFLAGS="-Clink-args=-Wl,-rpath,@loader_path/../../rustc/lib" \
      "$rust_dir/bin/cargo" build --release --locked \
        -p cc_bindings_from_rs --bin cc_bindings_from_rs \
        --manifest-path "$crubit_root/lib/third_party/crubit/Cargo.toml" \
        --target-dir "$_src_dir/out/crubit"
    mkdir -p "$crubit_root/bin"
    cp "$_src_dir/out/crubit/release/cc_bindings_from_rs" "$crubit_root/bin/"
    # Fails when its runtime libraries can't be found.
    "$crubit_root/bin/cc_bindings_from_rs" --help >/dev/null
  fi
  ./out/Default/gn gen out/Default --fail-on-unused-args
}

stage_compile() {
  require_full_tree
  relink_toolchains
  cd "$_src_dir"
  echo running > "$_status_file"

  if [[ -z "$_time_limit" ]]; then
    ninja ${_ninja_jobs[@]+"${_ninja_jobs[@]}"} -C out/Default chrome chromedriver
  else
    if [[ -z "$_timeout_bin" ]]; then
      echo "-t needs GNU timeout (brew install coreutils)." >&2
      exit 1
    fi
    local code=0
    "$_timeout_bin" -k 7m -s SIGTERM "${_time_limit}s" ninja ${_ninja_jobs[@]+"${_ninja_jobs[@]}"} -C out/Default chrome chromedriver || code=$?
    if [[ "$code" -eq 124 ]]; then
      echo "Time limit reached; the build can be resumed with the compile stage."
      return 0
    fi
    if [[ "$code" -ne 0 ]]; then
      exit "$code"
    fi
  fi

  echo finished > "$_status_file"
}

if [[ $# -eq 0 ]]; then
  set -- all
fi

for stage in "$@"; do
  case "$stage" in
    fetch) stage_fetch ;;
    prepare) stage_prepare ;;
    update) stage_update ;;
    configure) stage_configure ;;
    compile) stage_compile ;;
    all) stage_fetch; stage_prepare; stage_configure; stage_compile ;;
    *) echo "Unknown stage: $stage" >&2; usage >&2; exit 1 ;;
  esac
done
