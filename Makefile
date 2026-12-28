# macOS has no nproc.
JOBS ?= $(shell nproc 2>/dev/null || sysctl -n hw.ncpu)
# bats sleeps a second when no slot is free; twice the jobs keep the cores busy.
SUITE_JOBS ?= $(shell echo $$(($(JOBS) * 2)))
BATS = bats --timing --recursive --print-output-on-failure
# The files of the directory $1, or with SHARD=n every SHARDS-th of them: CI gives each shard a runner.
SHARDS ?= 1
shard = $(if $(SHARD),$(shell echo $(sort $(wildcard $1/*.bats)) | awk -v n=$(SHARDS) -v s=$(SHARD) \
	'{ for (i = 1; i <= NF; i++) if ((i - 1) % n + 1 == s) print $$i }'),$1)
SUITE = $(call shard,tests)

.PHONY: test test-integration test-cov test-image

test:
	$(BATS) --jobs "$(SUITE_JOBS)" $(SUITE)

test-integration:
	$(BATS) --jobs "$(JOBS)" $(call shard,integration/gateway)

test-cov:
	kcov --include-path=oshbx,lib/oshbx "$(CURDIR)/coverage" $(BATS) --jobs "$(SUITE_JOBS)" $(SUITE)

test-image:
	$(BATS) --jobs "$(JOBS)" integration/image
