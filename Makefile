# macOS has no nproc.
JOBS ?= $(shell nproc 2>/dev/null || sysctl -n hw.ncpu)
BATS = bats --timing --jobs "$(JOBS)" --recursive --print-output-on-failure

.PHONY: test test-integration test-cov test-image

test:
	$(BATS) tests

test-integration:
	$(BATS) integration/gateway

test-cov:
	kcov --include-path=oshbx,lib/oshbx "$(CURDIR)/coverage" $(BATS) tests

test-image:
	$(BATS) integration/image
