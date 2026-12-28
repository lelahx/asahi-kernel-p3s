# COPR Make-srpm entrypoint:
#   make -f .copr/Makefile srpm outdir="<output-dir>"
#
# Local test against a cached SRPM:
#   LOCAL_SRPM=/path/to/kernel-*.src.rpm make -f .copr/Makefile srpm outdir=./out

ROOT_DIR := $(abspath $(dir $(lastword $(MAKEFILE_LIST)))/..)
outdir ?= $(ROOT_DIR)/out

.PHONY: srpm
srpm:
	bash "$(ROOT_DIR)/scripts/make-srpm.sh" "$(outdir)"
