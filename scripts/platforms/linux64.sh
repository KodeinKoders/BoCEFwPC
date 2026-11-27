# shellcheck shell=bash disable=SC2034 # the variables are read by scripts/cef-build.sh
# Linux x64, built on GitHub's ubuntu-24.04 runners.
# Sourced by scripts/cef-build.sh: see load_platform there for what a platform
# sets and may redefine.

# Without --x64-build, make_distrib.py would name the archive linux32.
ARCH_FLAG=--x64-build
OUT_CONFIG=Release_GN_x64
# gn_args.py ignores CEF_ENABLE_* on Linux: the x64 configuration is made when
# its sysroot is there (see CEF_INSTALL_SYSROOT). Set because load_platform
# requires it.
ARCH_ENV=CEF_ENABLE_AMD64
# The disk with the most room, which platform_prepare chooses in every job and
# hands to the next steps through GITHUB_ENV.
WORK="${CEF_WORK:-$HOME/cef}"

# make_distrib.py packs chrome-sandbox, which cefclient does not build.
BUILD_TARGETS=(cefclient chrome_sandbox)

# gclient_hook.py installs Chromium's Debian sysroot, which use_sysroot (true by
# default) builds against, and without which gn_args.py makes no x64
# configuration. It lives in the tree, so the next jobs have it.
export CEF_INSTALL_SYSROOT=amd64
export DEBIAN_FRONTEND=noninteractive

# Those of the official Linux x64 builds, as CEF's automated build setup gives
# them (docs/automated_build_setup.md).
platform_gn_defines() { echo "use_sysroot=true is_cfi=false"; }

platform_prepare() {
  free_disk_linux
  use_roomiest_disk
  if ! command -v zstd > /dev/null; then
    sudo apt-get update -q
    sudo apt-get install -y -q zstd
  fi
}

# Chromium's build dependencies, from its own script: every job, since each
# runs on a new runner.
platform_after_checkout() {
  sudo "$SRC/build/install-build-deps.sh" --no-prompt --no-chromeos-fonts --no-arm --no-nacl
}

# The SDKs and toolsets of the image that Chromium does not need: tens of GB on
# /. At best; a failure here only costs space.
free_disk_linux() {
  local tool
  sudo rm -rf /usr/share/dotnet /usr/local/lib/android /usr/local/share/boost \
    /usr/local/share/chromium /usr/local/share/powershell /usr/share/swift \
    /opt/ghc /usr/local/.ghcup /opt/microsoft /opt/google /opt/az \
    /usr/local/julia* /usr/local/lib/node_modules || true
  # Keeps Python, which actions/setup-python installs there.
  for tool in "${RUNNER_TOOL_CACHE:-/opt/hostedtoolcache}"/*; do
    if [[ "$(basename "$tool")" != Python ]]; then sudo rm -rf "$tool"; fi
  done
  # The swap stays: the ThinLTO link of libcef.so needs it on a 16 GB runner.
  sudo docker image prune --all --force > /dev/null 2>&1 || true
}

# The tree goes to /mnt when it has more room than /, which keeps / for the
# archive of the tree (RUNNER_TEMP) that save writes and restore reads.
use_roomiest_disk() {
  local root mnt
  root="$(df -k --output=avail / | tail -n 1)"
  mnt=0
  if mountpoint -q /mnt; then mnt="$(df -k --output=avail /mnt | tail -n 1)"; fi
  if (( mnt > root )); then WORK=/mnt/cef; else WORK="$HOME/cef"; fi
  sudo mkdir -p "$WORK"
  sudo chown "$(id -u):$(id -g)" "$WORK"
  df -h / /mnt 2> /dev/null || true
  echo "Working in $WORK"
  if [[ -n "${GITHUB_ENV:-}" ]]; then echo "CEF_WORK=$WORK" >> "$GITHUB_ENV"; fi
}
