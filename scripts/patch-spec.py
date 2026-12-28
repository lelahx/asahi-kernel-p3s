#!/usr/bin/env python3
"""Patch Fedora Asahi's kernel.spec to build only kernel-16k with p3s enabled."""

import datetime
import re
import sys
from pathlib import Path


def patch_spec(spec_path: Path, buildid: str, aurora_commit: str) -> None:
    text = spec_path.read_text(encoding="utf-8")

    # 1. Set buildid (e.g. ".p3s")
    buildid_pattern = re.compile(r"^#\s*define buildid \.local\s*$", re.MULTILINE)
    if buildid_pattern.search(text):
        text = buildid_pattern.sub(f"%define buildid {buildid}", text, count=1)
    else:
        raise RuntimeError("Could not find '# define buildid .local' anchor in kernel.spec")

    # 2. Disable EFI Secure Boot signing (not used on Apple Silicon; avoids pesign failure)
    text, sign_count = re.subn(
        r"^%global signkernel 1\s*$",
        "%global signkernel 0",
        text,
        count=1,
        flags=re.MULTILINE,
    )
    if sign_count != 1:
        raise RuntimeError(f"Expected 1 '%global signkernel 1' line, found {sign_count}")

    # 3. Force 16K-only non-debug build right after Fedora's %if 0%{?fedora} defaults block.
    #    This ensures COPR's default `rpmbuild --rebuild` builds ONLY kernel-16k* without
    #    4K base, debug, debuginfo, kernel-headers, perf, tools, doc, or selftests.
    fedora_block_anchor = re.compile(
        r"(%if 0%\{\?fedora\}\n.*?%define with_verbose 1\n%endif\n)",
        re.DOTALL,
    )
    p3s_overrides = """\
# --- asahi-kernel-p3s overrides (build kernel-16k only) ---
%define with_stock 0
%define with_base 1
%define with_arm64_16k 1
%define with_arm64_64k 0
%define with_debug 0
%define with_debuginfo 0
%define with_kmap 0
%define with_realtime 0
%define with_realtime_arm64_64k 0
%define with_automotive 0
%define with_headers 0
%define with_cross_headers 0
%define with_doc 0
%define with_perf 0
%define with_libperf 0
%define with_tools 0
%define with_ynl 0
%define with_selftests 0
%define with_vdso_install 0
%define with_configchecks 0
%define with_kernel_abi_stablelists 0
# --- end asahi-kernel-p3s overrides ---
"""
    text, block_count = fedora_block_anchor.subn(r"\1\n" + p3s_overrides, text, count=1)
    if block_count != 1:
        raise RuntimeError(f"Could not locate Fedora defaults block in kernel.spec (matches={block_count})")

    # 4. Prepend a changelog note
    today = datetime.datetime.now(datetime.timezone.utc).strftime("%a %b %d %Y")
    entry = (
        f"%changelog\n"
        f"* {today} asahi-kernel-p3s <noreply@local> - p3s\n"
        f"- Apply Aurora Silicon p3s/user4k patchset (watermark {aurora_commit})\n"
        f"- Build kernel-16k only with CONFIG_ARM64_USER4K_EXPERIMENTAL=y\n\n"
    )
    text, cl_count = re.subn(r"^%changelog\s*\n", entry, text, count=1, flags=re.MULTILINE)
    if cl_count != 1:
        raise RuntimeError("Could not locate %changelog in kernel.spec")

    spec_path.write_text(text, encoding="utf-8")


def main() -> None:
    if len(sys.argv) != 4:
        print(f"Usage: {sys.argv[0]} <kernel.spec> <buildid> <aurora_commit>", file=sys.stderr)
        sys.exit(2)
    patch_spec(Path(sys.argv[1]), sys.argv[2], sys.argv[3])


if __name__ == "__main__":
    main()
