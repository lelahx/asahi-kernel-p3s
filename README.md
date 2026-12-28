# asahi-kernel-p3s

Packaging repository that applies Aurora Silicon's per-process 4 KiB userspace page size (`p3s` / `user4k` / `CONFIG_MM_SUBPAGE`) patchset on top of stock Fedora Asahi Remix `kernel-16k` SRPMs — keeping Fedora Asahi's stock hardware stack (`m1n1`, `asahi-audio`, `speakersafetyd`, PipeWire, Mesa/Honeykrisp, `apple-isp`, `appledrm.show_notch`).

## Layout

- `versions.env` — pinned `FEDORA_VER`, `ASAHI_KERNEL_VR`, `BUILDID`, and `AURORA_COMMIT` watermark
- `.copr/Makefile` + `scripts/make-srpm.sh` + `scripts/patch-spec.py` — fetches the base SRPM from `@asahi/kernel`, injects `linux-kernel-test.patch` and `kernel-local`, and trims `kernel.spec` to build only `kernel-16k*`
- `patches/linux-kernel-test.patch` — strictly `p3s`-scoped patchset (including KUnit/selftests/docs/`tools/aurora-userpages`, excluding unrelated Aurora kernel features)
- `config/kernel-local` — enables `CONFIG_ARM64_USER4K_EXPERIMENTAL=y` and disables `CONFIG_MM_SUBPAGE_PMD` and test harnesses
- `manifests/p3s-{added,modified}-files.txt` — 318-file manifest for incremental Aurora syncing
- `scripts/check-aurora.sh` — checks incremental `aurora-silicon/linux` PRs and ABI changes since `AURORA_COMMIT`

## Building the Patched SRPM Locally

```bash
make -f .copr/Makefile srpm outdir=./out
```

Or reuse a local copy of the base Asahi SRPM:

```bash
LOCAL_SRPM=/path/to/kernel-7.3.9-400.asahi.fc45.src.rpm make -f .copr/Makefile srpm outdir=./out
```

## Updating

### Bump to a newer Fedora Asahi kernel (`7.3.9` -> `7.3.10`, …)
1. Update `ASAHI_KERNEL_VR` in `versions.env`.
2. Verify SRPM generation with `make -f .copr/Makefile srpm outdir=./out`.

### Check for new Aurora `p3s` fixes
```bash
./scripts/check-aurora.sh
```
Review any `p3s` PRs or `tools/aurora-userpages` / `include/uapi` ABI changes since `AURORA_COMMIT`, fold them into `patches/linux-kernel-test.patch`, and update `AURORA_COMMIT` in `versions.env`.
