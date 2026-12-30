# shellcheck shell=bash
# Docker as the compute driver. The shared hooks come from lib/oshbx/compute_driver.sh.

docker_diagnose() { compute_driver_diagnose "is Docker running?" docker info; }
