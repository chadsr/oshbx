# shellcheck shell=bash
# Docker as the compute driver. lib/oshbx/compute_driver.sh supplies the shared hooks.

docker_diagnose() { compute_driver_diagnose "is Docker running?" docker info; }
