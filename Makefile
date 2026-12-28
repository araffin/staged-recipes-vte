.DEFAULT_GOAL := help

UPLOAD_TARGET ?= anaconda
CPU_COUNT ?=

.PHONY: help build upload clean

help:
	@echo "make build [CPU_COUNT=N]                  Build LN conda packages"
	@echo "make upload [UPLOAD_TARGET=anaconda|prefix] Upload current recipe build"
	@echo "make clean                               Remove LN build scratch only"

build:
	CPU_COUNT="$(CPU_COUNT)" ./build_ln.sh

upload:
	./upload_ln.sh "$(UPLOAD_TARGET)"

# Keep package outputs and dependency/source caches; they may still be needed
# for local tests or upload. Remove only rattler-build's LN working directories.
clean:
	@find build_artifacts/bld -mindepth 1 -maxdepth 1 -type d \
		-name 'rattler-build_liblinks_and_nodes_*' -print -exec rm -rf -- {} +
