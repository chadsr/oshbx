# macOS has no nproc.
JOBS ?= $(shell nproc 2>/dev/null || sysctl -n hw.ncpu)
export BATS_NO_PARALLELIZE_ACROSS_FILES = 1
BATS = bats --jobs "$(JOBS)" --recursive --print-output-on-failure tests

.PHONY: test test-integration test-cov test-image

test:
	$(BATS)

# Serial: the files share the image tag of oshbx and the provider of the gateway.
test-integration:
	BATS_NO_PARALLELIZE_ACROSS_FILES= bats --recursive --print-output-on-failure integration/gateway

test-cov:
	kcov --include-path=oshbx,lib/oshbx "$(CURDIR)/coverage" $(BATS)

test-image:
	BATS_NO_PARALLELIZE_ACROSS_FILES= bats --recursive --print-output-on-failure integration/image
