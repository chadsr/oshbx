# shellcheck shell=bash
# Compute driver plugin for Podman: what is Podman's alone. The rest comes from lib/oshbx/compute_driver.sh.

oshbx_driver podman

# Podman has no daemon to ask.
# A container of the sandbox image answers once the image exists, and podman info answers until then.
podman_diagnose() {
  local check=(info)
  podman image inspect "$IMAGE" >/dev/null 2>&1 && check=(run --rm --network none "$IMAGE" true)
  compute_driver_diagnose "can Podman run a container? Run 'podman ${check[*]}' to see why" podman "${check[@]}"
}
