# shellcheck shell=bash
# Docker as the compute driver, covering Docker's part alone. The rest comes from lib/oshbx/compute_driver.sh.

oshbx_driver docker

# Layers get BASE from oshbx and from nowhere else,
# so BuildKit's check on the empty default of ARG BASE gives a false positive.
# shellcheck disable=SC2034  # read by lib/oshbx/compute_driver.sh
DRIVER_BUILD_ARGS=(--build-arg "BUILDKIT_DOCKERFILE_CHECK=skip=InvalidDefaultArgInFrom")

docker_diagnose() { compute_driver_diagnose "is Docker running?" docker info; }
