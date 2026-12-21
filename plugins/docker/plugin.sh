# shellcheck shell=bash
# Docker as the compute driver. The shared hooks come from lib/oshbx/compute_driver.sh.

oshbx_driver docker

# oshbx passes BASE, so BuildKit's check on its empty default is a false positive.
# shellcheck disable=SC2034  # read by lib/oshbx/compute_driver.sh
DRIVER_BUILD_ARGS=(--build-arg "BUILDKIT_DOCKERFILE_CHECK=skip=InvalidDefaultArgInFrom")

docker_diagnose() { compute_driver_diagnose "is Docker running?" docker info; }
