#!/usr/bin/env bash
set -euo pipefail

PACKAGES=(
  kernel-16k
  kernel-16k-core
  kernel-16k-modules
  kernel-16k-modules-core
  kernel-16k-modules-extra
  kernel-headers
  kernel-tools
  kernel-tools-libs
)

usage() {
  cat <<'EOF'
Usage:
  ./update-asahi-kernel.sh           # check and install latest kernel packages
  ./update-asahi-kernel.sh --check   # check only (no install)
  ./update-asahi-kernel.sh --help
EOF
}

check_updates() {
  local output rc
  set +e
  output="$(dnf -q check-update --refresh 'kernel*' 2>&1)"
  rc=$?
  set -e

  if [[ $rc -eq 100 ]]; then
    echo "Kernel updates are available:"
    echo "$output" | grep '^kernel' || true
    return 100
  fi

  if [[ $rc -eq 0 ]]; then
    echo "No kernel updates available from enabled repos."
    return 0
  fi

  echo "Failed to check updates:"
  echo "$output"
  return $rc
}

if [[ "${1:-}" == "--help" ]]; then
  usage
  exit 0
fi

if [[ "${1:-}" == "--check" ]]; then
  check_updates || [[ $? -eq 100 ]]
  exit 0
fi

if [[ $# -gt 0 ]]; then
  usage
  exit 1
fi

if ! command -v dnf >/dev/null 2>&1; then
  echo "dnf not found. This script is for Fedora/Asahi systems."
  exit 1
fi

echo "Current running kernel: $(uname -r)"
echo

check_updates || [[ $? -eq 100 ]]
echo

echo "Upgrading kernel packages with sudo..."
sudo dnf -y upgrade "${PACKAGES[@]}"
echo

running_kernel="$(uname -r)"
running_vr="${running_kernel%%.aarch64*}"
installed_latest="$(rpm -q --qf '%{VERSION}-%{RELEASE}\n' kernel-16k | sort -V | tail -n1)"

echo "Running kernel now:      $running_kernel"
echo "Newest installed kernel: ${installed_latest}.aarch64+16k"
echo

if [[ "$running_vr" == "$installed_latest" ]]; then
  echo "You are already running the newest installed kernel."
else
  echo "Reboot required to start the new kernel."
  echo "After reboot, verify with: uname -r"
fi
