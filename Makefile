# macOS has no nproc.
JOBS ?= $(shell nproc 2>/dev/null || sysctl -n hw.ncpu)
# bats sleeps a second when no slot is free; twice the jobs keep the cores busy.
SUITE_JOBS ?= $(shell echo $$(($(JOBS) * 2)))
BATS = bats --timing --recursive --print-output-on-failure

.PHONY: test test-integration test-cov test-image

test:
	$(BATS) --jobs "$(SUITE_JOBS)" tests

test-integration:
	$(BATS) --jobs "$(JOBS)" integration/gateway

test-cov:
	kcov --include-path=oshbx,lib/oshbx "$(CURDIR)/coverage" $(BATS) --jobs "$(SUITE_JOBS)" tests

test-image:
	$(BATS) --jobs "$(JOBS)" integration/image
