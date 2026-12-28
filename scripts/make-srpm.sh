#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUTDIR="${1:?Usage: make-srpm.sh <outdir>}"

# Load versions.env
# shellcheck source=../versions.env
source "${ROOT_DIR}/versions.env"

FEDORA_VER="${FEDORA_VER:-45}"
ASAHI_KERNEL_VR="${ASAHI_KERNEL_VR:-latest}"
BUILDID="${BUILDID:-.p3s}"
AURORA_COMMIT="${AURORA_COMMIT:-unknown}"

ASAHI_COPR_URL="https://download.copr.fedorainfracloud.org/results/@asahi/kernel/fedora-${FEDORA_VER}-aarch64/"

# Ensure required tools exist when running as root inside COPR's SRPM mock chroot.
if [ "$(id -u)" -eq 0 ]; then
    missing=()
    command -v rpmbuild >/dev/null 2>&1 || missing+=(rpm-build)
    command -v rpm2cpio >/dev/null 2>&1 || missing+=(rpm)
    command -v cpio >/dev/null 2>&1 || missing+=(cpio)
    command -v python3 >/dev/null 2>&1 || missing+=(python3)
    if [ "${#missing[@]}" -gt 0 ]; then
        dnf install -y "${missing[@]}"
    fi
fi

mkdir -p "${OUTDIR}"
OUTDIR="$(cd "${OUTDIR}" && pwd)"

WORKDIR="$(mktemp -d "${TMPDIR:-/tmp}/asahi-p3s-srpm.XXXXXX")"
trap 'rm -rf "${WORKDIR}"' EXIT

mkdir -p "${WORKDIR}/rpmbuild"/{BUILD,BUILDROOT,RPMS,SOURCES,SPECS,SRPMS}
mkdir -p "${WORKDIR}/dl" "${WORKDIR}/dnf-cache"

if [ -n "${LOCAL_SRPM:-}" ]; then
    echo "==> Using local SRPM: ${LOCAL_SRPM}"
    SRPM_FILE="${LOCAL_SRPM}"
else
    if [ "${ASAHI_KERNEL_VR}" = "latest" ]; then
        PKG_SPEC="kernel"
    else
        PKG_SPEC="kernel-${ASAHI_KERNEL_VR}"
    fi
    echo "==> Downloading ${PKG_SPEC}.src.rpm from ${ASAHI_COPR_URL}"
    dnf --disablerepo='*' \
        --repofrompath="asahi-kernel,${ASAHI_COPR_URL}" \
        --setopt="cachedir=${WORKDIR}/dnf-cache" \
        --setopt="gpgcheck=0" \
        --setopt="repo_gpgcheck=0" \
        download --source --destdir="${WORKDIR}/dl" "${PKG_SPEC}"
    SRPM_FILE="$(ls -1 "${WORKDIR}"/dl/kernel-*.src.rpm | head -n 1)"
fi

if [ ! -f "${SRPM_FILE}" ]; then
    echo "ERROR: SRPM not found: ${SRPM_FILE}" >&2
    exit 1
fi

echo "==> Extracting $(basename "${SRPM_FILE}")"
(
    cd "${WORKDIR}/rpmbuild/SOURCES"
    rpm2cpio "${SRPM_FILE}" | cpio -idm --quiet
)
mv "${WORKDIR}/rpmbuild/SOURCES/kernel.spec" "${WORKDIR}/rpmbuild/SPECS/kernel.spec"

echo "==> Injecting p3s patch and kernel-local config"
cp "${ROOT_DIR}/patches/linux-kernel-test.patch" "${WORKDIR}/rpmbuild/SOURCES/linux-kernel-test.patch"
cp "${ROOT_DIR}/config/kernel-local" "${WORKDIR}/rpmbuild/SOURCES/kernel-local"

echo "==> Patching kernel.spec (buildid=${BUILDID}, 16K-only)"
python3 "${ROOT_DIR}/scripts/patch-spec.py" \
    "${WORKDIR}/rpmbuild/SPECS/kernel.spec" \
    "${BUILDID}" \
    "${AURORA_COMMIT}"

echo "==> Building patched SRPM"
rpmbuild -bs \
    --define "_topdir ${WORKDIR}/rpmbuild" \
    --define "_tmppath ${TMPDIR:-/tmp}" \
    --define "dist .fc${FEDORA_VER}" \
    "${WORKDIR}/rpmbuild/SPECS/kernel.spec"

BUILT_SRPM="$(ls -1 "${WORKDIR}"/rpmbuild/SRPMS/kernel-*.src.rpm | head -n 1)"
cp "${BUILT_SRPM}" "${OUTDIR}/"
echo "==> Done: ${OUTDIR}/$(basename "${BUILT_SRPM}")"
