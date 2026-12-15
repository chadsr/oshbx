# shellcheck shell=bash
# Compute driver plugin for Docker: builds the image chain and manages volumes.

oshbx_driver

DOCKER_STAGE_N=0
DOCKER_IMAGE_UNCHECKED=""
DOCKER_IMAGE_USER=""
DOCKER_TMP_TAGS=()
DOCKER_BUILD_CACHE=()

docker_driver_preflight() {
  command -v docker >/dev/null || die "docker not found"
  [[ -z "$CFG_TEMPLATE" ]] ||
    die "template= cannot be used with plugins/docker (remove plugins/docker to use an OpenShell template)"
  [[ -z "$CFG_FROM" ]] || docker_image_user "$CFG_FROM"
}

docker_driver_image_cleanup() {
  if [[ -n "${DOCKER_IMAGE_UNCHECKED:-}" ]]; then docker image rm "$IMAGE" >/dev/null 2>&1 || true; fi
  if ((${#DOCKER_TMP_TAGS[@]})) && command -v docker >/dev/null; then
    docker image rm "${DOCKER_TMP_TAGS[@]}" >/dev/null 2>&1 || true
  fi
  [[ -z "${CHAIN_HASHES:-}" ]] || docker_images_prune >/dev/null
}

# Print the images of former chains as they are removed.
# Never with -f: the refusal of Docker keeps the image a sandbox still runs from.
docker_images_prune() {
  local tag id
  local -a tags=()
  mapfile -t tags < <(docker image ls oshbx-base --format '{{.Tag}}' 2>/dev/null)
  for tag in "${tags[@]}"; do
    [[ "$tag" != "${CHAIN_HASHES[0]}" ]] || continue
    docker image rm "oshbx-base:$tag" >/dev/null 2>&1 || continue
    printf 'oshbx-base:%s\n' "$tag"
  done
  while IFS= read -r id; do
    docker image rm "$id" >/dev/null 2>&1 || continue
    printf '%s\n' "$id"
  done < <(docker image ls --filter dangling=true --filter label=oshbx.inputs --format '{{.ID}}' 2>/dev/null)
}

docker_driver_image_prune() {
  local img
  while IFS= read -r img; do
    log "pruned image: ${img}"
    printf '%s\n' "$img" >>"$WORK/pruned"
  done < <(docker_images_prune)
}

docker_rm_tmp_tags() {
  ((${#DOCKER_TMP_TAGS[@]})) || return 0
  docker image rm "${DOCKER_TMP_TAGS[@]}" >/dev/null 2>&1 || true
  DOCKER_TMP_TAGS=()
}

docker_stage_build() {
  local tag=$1 dir=$2 on=$3 stage
  local -a args=()
  DOCKER_STAGE_N=$((DOCKER_STAGE_N + 1))
  stage="$WORK/stage-$DOCKER_STAGE_N"
  mkdir -- "$stage"
  cp_follow "$dir" . "$stage" || die "cannot copy the files of ${dir} into the build: make them readable"
  # Layers get BASE only from oshbx, so BuildKit's check on the empty default of ARG BASE is a false positive.
  [[ -z "$on" ]] || args+=(--build-arg "BASE=$on" --build-arg "BUILDKIT_DOCKERFILE_CHECK=skip=InvalidDefaultArgInFrom")
  [[ "$tag" != "$IMAGE" ]] || args+=(--label "oshbx.inputs=$INPUTS")
  step true docker build "${DOCKER_BUILD_CACHE[@]}" "${args[@]}" -t "$tag" "$stage" || {
    docker_rm_tmp_tags
    return 1
  }
}

docker_image_user() {
  local img="${1:-$IMAGE}"
  if ! DOCKER_IMAGE_USER="$(docker image inspect -f '{{.Config.User}}' "$img" 2>/dev/null)"; then
    [[ -z "$CFG_FROM" ]] ||
      die "no local Docker image ${img}: pull it first, or remove from= from ${OSHBX_CFG}/config"
    die "no image ${img}: run 'oshbx ${TOP}' to build it"
  fi
  [[ "$DOCKER_IMAGE_USER" =~ ^[0-9]+(:[0-9]+)?$ ]] || {
    if [[ -n "$CFG_FROM" ]]; then
      die "the user of the image ${img} is '${DOCKER_IMAGE_USER:-not set}', not a number"
    fi
    DOCKER_IMAGE_UNCHECKED=1
    image_check_failed "the user of the image ${img} is '${DOCKER_IMAGE_USER:-not set}', not a number." \
      "Set USER to a number in the base or in the last layer, then run 'oshbx rebuild ${TOP}'"
  }
}

docker_driver_image_stale() {
  local built
  built="$(docker image inspect -f '{{ index .Config.Labels "oshbx.inputs" }}' "$IMAGE" 2>/dev/null)" || built=""
  [[ "$built" != "$INPUTS" ]]
}

docker_driver_image_id() {
  docker image inspect -f '{{.Id}}' "$IMAGE"
}

docker_driver_image_run() {
  docker run --rm --network none "$IMAGE" "$@"
}

docker_driver_image_build() {
  local built i tag prev base_tag n=0
  DOCKER_BUILD_CACHE=()
  chain_inputs
  built="$(docker image inspect -f '{{ index .Config.Labels "oshbx.inputs" }}' "$IMAGE" 2>/dev/null)" || built=""
  if ((REBUILD)) || [[ "$built" != "$INPUTS" ]]; then
    # Mark unchecked so cleanup removes the tag if build or check_image fails.
    DOCKER_IMAGE_UNCHECKED=1
    ((REBUILD)) && DOCKER_BUILD_CACHE=(--no-cache)
    log "image build: ${IMAGE} (inputs ${INPUTS})"
    base_tag="oshbx-base:${CHAIN_HASHES[0]}"
    prev="$base_tag"
    # Rebuild the base only when its hash changed, on --no-cache rebuild, or when it is the sole stage.
    if ((REBUILD)) || ((${#CHAIN[@]} == 1)) || ! docker image inspect "$base_tag" >/dev/null 2>&1; then
      ((${#CHAIN[@]} != 1)) || prev="$IMAGE"
      docker_stage_build "$prev" "$BASE_DIR" "" ||
        die "the base ${BASE} does not build: Docker said so above. No sandbox was created"
    fi
    for ((i = 1; i < ${#CHAIN[@]}; i++)); do
      n=$((n + 1))
      if ((i + 1 == ${#CHAIN[@]})); then tag="$IMAGE"; else
        tag="oshbx-tmp-$$-$n"
        DOCKER_TMP_TAGS+=("$tag")
      fi
      log "image build: layer ${CHAIN[$i]#*/}"
      docker_stage_build "$tag" "${CHAIN_DIRS[$i]}" "$prev" ||
        die "the layer ${CHAIN[$i]#*/} does not build: Docker said so above. No sandbox was created"
      prev="$tag"
    done
    docker_rm_tmp_tags
    check_image
    DOCKER_IMAGE_UNCHECKED=""
  fi
  docker_image_user
}

docker_volume_create() {
  docker volume create --label openshell.ai/sandbox-attachable=true \
    --label openshell.ai/sandbox-attachable-workspace=default "$1" >/dev/null
}

# Create missing volumes; synced checkout volumes are recreated fresh and persisted ones chowned to DOCKER_IMAGE_USER.
docker_driver_volumes_prepare() {
  local m p v rest owner i img="${CFG_FROM:-$IMAGE}"
  if [[ -z "$DOCKER_IMAGE_USER" ]] && ((${#OSHBX_PERSIST[@]})); then
    [[ -z "$CFG_TEMPLATE" ]] ||
      die "persisted volumes with plugins/docker require a local image to set volume ownership (cannot use template=)"
    docker_image_user "$img"
  fi
  owner="$DOCKER_IMAGE_USER"
  # shortcut: USER without a gid reuses uid as gid; set USER uid:gid in bases that need another group.
  [[ "$owner" == *:* ]] || owner="$owner:$owner"
  for m in "${OSHBX_MOUNTS[@]}"; do
    read -r v rest <<<"$m"
    docker volume inspect "$v" >/dev/null 2>&1 || docker_volume_create "$v"
  done
  for p in "${OSHBX_PERSIST[@]}"; do
    v="$SANDBOX_NAME-${p%% *}"
    if is_synced "$p" && docker volume inspect "$v" >/dev/null 2>&1; then
      # Wait for the deleted sandbox's container to release the volume.
      for ((i = 0; i < 30; i++)); do
        docker volume rm "$v" >/dev/null 2>&1 && break
        sleep 1
      done
      docker volume inspect "$v" >/dev/null 2>&1 &&
        die "cannot remove the volume ${v}, which held the checkout of a former sandbox: something still uses it." \
          "Remove that, then run oshbx again"
    fi
    docker volume inspect "$v" >/dev/null 2>&1 && continue
    docker_volume_create "$v"
    docker run --rm --user 0:0 --cap-drop ALL --cap-add CHOWN --network none --read-only \
      --security-opt no-new-privileges:true --entrypoint /bin/chown -v "$v:/v" "$img" "$owner" /v ||
      die "cannot make the volume ${v} the property of user ${owner}: is /bin/chown in the image?"
  done
}

docker_driver_volumes_rm_synced() {
  local -a v=()
  mapfile -t v < <(docker volume ls --quiet 2>/dev/null | grep -E "^${SANDBOX_NAME}-checkout(\.|$)")
  ((${#v[@]} == 0)) || docker_volumes_rm "${v[@]}"
}

# Remove every volume oshbx made whose sandbox is not named on stdin.
docker_driver_volumes_rm_orphans() {
  local -a keep=() v=()
  local name
  mapfile -t keep
  while IFS= read -r name; do
    [[ "$name" =~ ^(osb-[a-z0-9-]{1,5}-[0-9a-f]{8})- ]] || continue
    [[ " ${keep[*]} " != *" ${BASH_REMATCH[1]} "* ]] || continue
    v+=("$name")
  done < <(docker volume ls --quiet 2>/dev/null)
  ((${#v[@]} == 0)) || docker_volumes_rm "${v[@]}"
}

# A deleted sandbox's container may release its volumes a moment later.
docker_volumes_rm() {
  local -a try=("$@") left=()
  local i v
  for ((i = 0; i < 30 && ${#try[@]}; i++)); do
    left=()
    for v in "${try[@]}"; do docker volume rm "$v" >/dev/null 2>&1 || left+=("$v"); done
    try=("${left[@]}")
    if ((${#try[@]})); then sleep 1; fi
  done
  if ((${#try[@]})); then
    echo "WARNING: volumes still in use: ${try[*]}; remove them with 'docker volume rm' when nothing uses them" >&2
  fi
}

docker_driver_volumes_leftover() {
  local left
  left="$(docker volume ls --quiet 2>/dev/null | grep "^${SANDBOX_NAME}-" || true)"
  left="${left//$'\n'/ }"
  [[ -z "$left" ]] || echo "the volumes of its agents stay; remove them with 'docker volume rm' when you want" \
    "that: ${left}" >&2
}

# Pass $1 to omit synced checkouts when hashing the layout marker, since removed checkouts do not force replacement.
docker_mounts_json() {
  local m rest p ro sep=""
  printf '{"docker":{"mounts":['
  for m in "${OSHBX_MOUNTS[@]}"; do
    rest="${m% *}"
    ro=false
    [[ "${m##* }" != ro ]] || ro=true
    printf '%s{"type":"volume","source":"%s","target":"%s","read_only":%s}' "$sep" "${rest%% *}" "${rest#* }" "$ro"
    sep=,
  done
  for p in "${OSHBX_PERSIST[@]}"; do
    [[ -z "${1:-}" ]] || ! is_synced "$p" || continue
    printf '%s{"type":"volume","source":"%s-%s","target":"%s","read_only":false}' "$sep" "$SANDBOX_NAME" \
      "${p%% *}" "${p#* }"
    sep=,
  done
  printf ']}}'
}

docker_driver_marker_fragment() {
  docker_mounts_json without-the-synced
}

docker_driver_create_args() {
  printf '%s\0' --driver-config-json "$(docker_mounts_json)"
}

docker_diagnose() {
  # shellcheck disable=SC2034  # read by diagnose()
  link "docker" "is Docker running?" docker info || DIAG_FAILED=1
  if [[ -n "$CFG_TEMPLATE" ]]; then
    echo "FAIL  template: template= cannot be used with plugins/docker (remove plugins/docker to use a template)"
    # shellcheck disable=SC2034  # read by diagnose()
    DIAG_FAILED=1
    return 0
  fi
  [[ -z "$CFG_FROM" ]] || return 0
  if docker image inspect "$IMAGE" >/dev/null 2>&1; then
    echo "ok    image"
  else echo "pending image: built at the next oshbx"; fi
}
