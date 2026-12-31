# shellcheck shell=bash
# Podman as the compute driver. lib/oshbx/compute_driver.sh supplies the shared hooks.

# With no daemon to ask, run a container of the image, or podman info before the image exists.
podman_diagnose() {
  local check=(info)
  podman image inspect "$IMAGE" >/dev/null 2>&1 && check=(run --rm --network none "$IMAGE" true)
  compute_driver_diagnose "can Podman run a container? Run 'podman ${check[*]}' to see why" podman "${check[@]}"
}
