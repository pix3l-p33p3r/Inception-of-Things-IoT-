#!/usr/bin/env bash
set -euo pipefail

# Prepare the host: VirtualBox, Vagrant, Docker, kubectl, k3d, VM storage.
# Everything that does not need root goes into ${IOT_HOME}/bin.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
IOT_HOME="${IOT_HOME:-${HOME}/.iot}"
VAGRANT_VERSION=2.4.9
export IOT_BIN="${IOT_HOME}/bin"
export PATH="${IOT_BIN}:${PATH}"
mkdir -p "${IOT_BIN}"

SUDO=""
if [ "$(id -u)" -ne 0 ]; then
  SUDO="sudo"
fi

"${ROOT}/p3/scripts/install.sh"

# VirtualBox and Vagrant are for p1/p2. They cannot run inside the bonus VM.
if ! command -v VBoxManage >/dev/null 2>&1; then
  ${SUDO} apt-get update
  ${SUDO} apt-get install -y virtualbox
fi

if ! command -v vagrant >/dev/null 2>&1; then
  command -v unzip >/dev/null 2>&1 || ${SUDO} apt-get install -y unzip
  tmp="$(mktemp -d)"
  zip="vagrant_${VAGRANT_VERSION}_linux_amd64.zip"
  url="https://releases.hashicorp.com/vagrant/${VAGRANT_VERSION}"
  curl -fsSL -o "${tmp}/${zip}" "${url}/${zip}"
  curl -fsSL "${url}/vagrant_${VAGRANT_VERSION}_SHA256SUMS" | grep " ${zip}\$" >"${tmp}/sums"
  (cd "${tmp}" && sha256sum -c sums)
  unzip -oq "${tmp}/${zip}" vagrant -d "${IOT_BIN}"
  rm -rf "${tmp}"
fi

# Move VirtualBox VMs out of a small home directory (42 machines).
case "${IOT_HOME}" in
  /goinfre/*)
    if VBoxManage list systemproperties | grep -q "^Default machine folder: *${HOME}/"; then
      mkdir -p "${IOT_HOME}/vms"
      VBoxManage setproperty machinefolder "${IOT_HOME}/vms"
      echo "VirtualBox machine folder is now ${IOT_HOME}/vms"
    fi
    ;;
esac

vagrant --version
