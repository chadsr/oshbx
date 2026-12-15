# shellcheck shell=bash
# The driver hooks for a plugin whose oshbx_driver sets COMPUTE_DRIVER, the command that a call runs.
# COMPUTE_DRIVER. A test fails when a core file mentions a tool by name.

# The hooks a plugin with a compute driver gets from this file, when it does not define them itself.
# shellcheck disable=SC2034  # read by oshbx_driver in lib/oshbx/plugin.sh
COMPUTE_DRIVER_HOOKS=(preflight image_cleanup image_prune image_stale image_id image_run image_build
  volumes_prepare volumes_rm_synced volumes_rm_orphans volumes_leftover marker_fragment create_args)
# Build arguments the driver plugin adds to the build of a layer.
DRIVER_BUILD_ARGS=()
DRIVER_STAGE_N=0
DRIVER_IMAGE_UNCHECKED=""
DRIVER_IMAGE_USER=""
DRIVER_TMP_TAGS=()
DRIVER_BUILD_CACHE=()

compute_driver_preflight() {
  local dir="${OSHBX_PLUGIN_DIR#"$OSHBX_CFG/"}"
  command -v "$COMPUTE_DRIVER" >/dev/null || die "${COMPUTE_DRIVER} not found"
  [[ -z "$CFG_TEMPLATE" ]] ||
    die "template= cannot be used with ${dir} (remove ${dir} to use an OpenShell template)"
  [[ -z "$CFG_FROM" ]] || compute_driver_image_user "$CFG_FROM"
}

compute_driver_image_cleanup() {
  if [[ -n "${DRIVER_IMAGE_UNCHECKED:-}" ]]; then "$COMPUTE_DRIVER" image rm "$IMAGE" >/dev/null 2>&1 || true; fi
  if ((${#DRIVER_TMP_TAGS[@]})) && command -v "$COMPUTE_DRIVER" >/dev/null; then
    "$COMPUTE_DRIVER" image rm "${DRIVER_TMP_TAGS[@]}" >/dev/null 2>&1 || true
  fi
  [[ -z "${CHAIN_HASHES:-}" ]] || compute_driver_images_prune >/dev/null
}

# Print the images of former chains while the code removes them.
# Never with -f: the refusal of the compute driver keeps the image a sandbox still runs from.
compute_driver_images_prune() {
  local tag id
  local -a tags=()
  mapfile -t tags < <("$COMPUTE_DRIVER" image ls oshbx-base --format '{{.Tag}}' 2>/dev/null)
  for tag in "${tags[@]}"; do
    [[ "$tag" != "${CHAIN_HASHES[0]}" ]] || continue
    "$COMPUTE_DRIVER" image rm "oshbx-base:$tag" >/dev/null 2>&1 || continue
    printf 'oshbx-base:%s\n' "$tag"
  done
  while IFS= read -r id; do
    "$COMPUTE_DRIVER" image rm "$id" >/dev/null 2>&1 || continue
    printf '%s\n' "$id"
  done < <("$COMPUTE_DRIVER" image ls --filter dangling=true --filter label=oshbx.inputs --format '{{.ID}}' 2>/dev/null)
}

compute_driver_image_prune() {
  local img
  while IFS= read -r img; do
    log "pruned image: ${img}"
    printf '%s\n' "$img" >>"$WORK/pruned"
  done < <(compute_driver_images_prune)
}

compute_driver_rm_tmp_tags() {
  ((${#DRIVER_TMP_TAGS[@]})) || return 0
  "$COMPUTE_DRIVER" image rm "${DRIVER_TMP_TAGS[@]}" >/dev/null 2>&1 || true
  DRIVER_TMP_TAGS=()
}

compute_driver_stage_build() {
  local tag=$1 dir=$2 on=$3 stage
  local -a args=()
  DRIVER_STAGE_N=$((DRIVER_STAGE_N + 1))
  stage="$WORK/stage-$DRIVER_STAGE_N"
  mkdir -- "$stage"
  cp_follow "$dir" . "$stage" || die "cannot copy the files of ${dir} into the build: make them readable"
  [[ -z "$on" ]] || args+=(--build-arg "BASE=$on" "${DRIVER_BUILD_ARGS[@]}")
  [[ "$tag" != "$IMAGE" ]] || args+=(--label "oshbx.inputs=$INPUTS")
  step true "$COMPUTE_DRIVER" build "${DRIVER_BUILD_CACHE[@]}" "${args[@]}" -t "$tag" "$stage" || {
    compute_driver_rm_tmp_tags
    return 1
  }
}

compute_driver_image_user() {
  local img="${1:-$IMAGE}"
  if ! DRIVER_IMAGE_USER="$("$COMPUTE_DRIVER" image inspect -f '{{.Config.User}}' "$img" 2>/dev/null)"; then
    [[ -z "$CFG_FROM" ]] ||
      die "no local ${COMPUTE_DRIVER^} image ${img}: pull it first, or remove from= from ${OSHBX_CFG}/config"
    die "no image ${img}: run 'oshbx ${TOP}' to build it"
  fi
  [[ "$DRIVER_IMAGE_USER" =~ ^[0-9]+(:[0-9]+)?$ ]] || {
    if [[ -n "$CFG_FROM" ]]; then
      die "the user of the image ${img} is '${DRIVER_IMAGE_USER:-not set}', not a number"
    fi
    DRIVER_IMAGE_UNCHECKED=1
    image_check_failed "the user of the image ${img} is '${DRIVER_IMAGE_USER:-not set}', not a number." \
      "Set USER to a number in the base or in the last layer, then run 'oshbx rebuild ${TOP}'"
  }
}

compute_driver_image_stale() {
  local built
  built="$("$COMPUTE_DRIVER" image inspect -f '{{ index .Config.Labels "oshbx.inputs" }}' "$IMAGE" 2>/dev/null)" ||
    built=""
  [[ "$built" != "$INPUTS" ]]
}

compute_driver_image_id() {
  "$COMPUTE_DRIVER" image inspect -f '{{.Id}}' "$IMAGE"
}

compute_driver_image_run() {
  "$COMPUTE_DRIVER" run --rm --network none "$IMAGE" "$@"
}

compute_driver_image_build() {
  local built i tag prev base_tag n=0
  DRIVER_BUILD_CACHE=()
  chain_inputs
  built="$("$COMPUTE_DRIVER" image inspect -f '{{ index .Config.Labels "oshbx.inputs" }}' "$IMAGE" 2>/dev/null)" ||
    built=""
  if ((REBUILD)) || [[ "$built" != "$INPUTS" ]]; then
    # Mark unchecked so cleanup removes the tag if build or check_image fails.
    DRIVER_IMAGE_UNCHECKED=1
    ((REBUILD)) && DRIVER_BUILD_CACHE=(--no-cache)
    log "image build: ${IMAGE} (inputs ${INPUTS})"
    base_tag="oshbx-base:${CHAIN_HASHES[0]}"
    prev="$base_tag"
    # Rebuild the base when its hash changed, on a --no-cache rebuild, or when the base is the one stage.
    if ((REBUILD)) || ((${#CHAIN[@]} == 1)) || ! "$COMPUTE_DRIVER" image inspect "$base_tag" >/dev/null 2>&1; then
      ((${#CHAIN[@]} != 1)) || prev="$IMAGE"
      compute_driver_stage_build "$prev" "$BASE_DIR" "" ||
        die "the base ${BASE} does not build: ${COMPUTE_DRIVER^} said so above. oshbx stops before it creates a sandbox"
    fi
    for ((i = 1; i < ${#CHAIN[@]}; i++)); do
      n=$((n + 1))
      if ((i + 1 == ${#CHAIN[@]})); then tag="$IMAGE"; else
        tag="oshbx-tmp-$$-$n"
        DRIVER_TMP_TAGS+=("$tag")
      fi
      log "image build: layer ${CHAIN[$i]#*/}"
      compute_driver_stage_build "$tag" "${CHAIN_DIRS[$i]}" "$prev" ||
        die "the layer ${CHAIN[$i]#*/} does not build: ${COMPUTE_DRIVER^} said so above." \
          "oshbx stops before it creates a sandbox"
      prev="$tag"
    done
    compute_driver_rm_tmp_tags
    check_image
    DRIVER_IMAGE_UNCHECKED=""
  fi
  compute_driver_image_user
}

compute_driver_volume_create() {
  "$COMPUTE_DRIVER" volume create --label openshell.ai/sandbox-attachable=true \
    --label openshell.ai/sandbox-attachable-workspace=default "$1" >/dev/null
}

# Create missing volumes. Recreate synced checkout volumes fresh and chown persisted ones to DRIVER_IMAGE_USER.
compute_driver_volumes_prepare() {
  local m p v rest owner i img="${CFG_FROM:-$IMAGE}" dir="${OSHBX_PLUGIN_DIR#"$OSHBX_CFG/"}"
  if [[ -z "$DRIVER_IMAGE_USER" ]] && ((${#OSHBX_PERSIST[@]})); then
    [[ -z "$CFG_TEMPLATE" ]] ||
      die "persisted volumes with ${dir} require a local image to set volume ownership (cannot use template=)"
    compute_driver_image_user "$img"
  fi
  owner="$DRIVER_IMAGE_USER"
  # USER without a gid reuses the uid as the gid (a shortcut). Set USER uid:gid in bases that need another group.
  [[ "$owner" == *:* ]] || owner="$owner:$owner"
  for m in "${OSHBX_MOUNTS[@]}"; do
    read -r v rest <<<"$m"
    "$COMPUTE_DRIVER" volume inspect "$v" >/dev/null 2>&1 || compute_driver_volume_create "$v"
  done
  for p in "${OSHBX_PERSIST[@]}"; do
    v="$SANDBOX_NAME-${p%% *}"
    if is_synced "$p" && "$COMPUTE_DRIVER" volume inspect "$v" >/dev/null 2>&1; then
      # Wait for the deleted sandbox's container to release the volume.
      for ((i = 0; i < 30; i++)); do
        "$COMPUTE_DRIVER" volume rm "$v" >/dev/null 2>&1 && break
        sleep 1
      done
      "$COMPUTE_DRIVER" volume inspect "$v" >/dev/null 2>&1 &&
        die "cannot remove the volume ${v}, which held the checkout of a former sandbox: something still uses it." \
          "Remove that, then run oshbx again"
    fi
    "$COMPUTE_DRIVER" volume inspect "$v" >/dev/null 2>&1 && continue
    compute_driver_volume_create "$v"
    "$COMPUTE_DRIVER" run --rm --user 0:0 --cap-drop ALL --cap-add CHOWN --network none --read-only \
      --security-opt no-new-privileges:true --entrypoint /bin/chown -v "$v:/v" "$img" "$owner" /v ||
      die "cannot make the volume ${v} the property of user ${owner}: is /bin/chown in the image?"
  done
}

compute_driver_volumes_rm_synced() {
  local -a v=()
  mapfile -t v < <("$COMPUTE_DRIVER" volume ls --quiet 2>/dev/null | grep -E "^${SANDBOX_NAME}-checkout(\.|$)")
  ((${#v[@]} == 0)) || compute_driver_volumes_rm "${v[@]}"
}

# Remove every volume oshbx made whose sandbox is not named on stdin.
compute_driver_volumes_rm_orphans() {
  local -a keep=() v=()
  local name
  mapfile -t keep
  while IFS= read -r name; do
    [[ "$name" =~ ^(osb-[a-z0-9-]{1,5}-[0-9a-f]{8})- ]] || continue
    [[ " ${keep[*]} " != *" ${BASH_REMATCH[1]} "* ]] || continue
    v+=("$name")
  done < <("$COMPUTE_DRIVER" volume ls --quiet 2>/dev/null)
  ((${#v[@]} == 0)) || compute_driver_volumes_rm "${v[@]}"
}

# A deleted sandbox's container may release its volumes a moment later.
compute_driver_volumes_rm() {
  local -a try=("$@") left=()
  local i v
  for ((i = 0; i < 30 && ${#try[@]}; i++)); do
    left=()
    for v in "${try[@]}"; do "$COMPUTE_DRIVER" volume rm "$v" >/dev/null 2>&1 || left+=("$v"); done
    try=("${left[@]}")
    if ((${#try[@]})); then sleep 1; fi
  done
  if ((${#try[@]})); then
    echo "WARNING: volumes still in use: ${try[*]}; remove them with '${COMPUTE_DRIVER} volume rm'" \
      "when nothing uses them" >&2
  fi
}

compute_driver_volumes_leftover() {
  local left
  left="$("$COMPUTE_DRIVER" volume ls --quiet 2>/dev/null | grep "^${SANDBOX_NAME}-" || true)"
  left="${left//$'\n'/ }"
  [[ -z "$left" ]] ||
    echo "the volumes of its agents stay; remove them with '$COMPUTE_DRIVER volume rm' when you want" \
      "that: ${left}" >&2
}

# Pass $1 to omit synced checkouts when hashing the layout marker, since removed checkouts do not force replacement.
compute_driver_mounts_json() {
  local m rest p ro sep=""
  printf '{"%s":{"mounts":[' "$COMPUTE_DRIVER"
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

compute_driver_marker_fragment() {
  compute_driver_mounts_json without-the-synced
}

compute_driver_create_args() {
  printf '%s\0' --driver-config-json "$(compute_driver_mounts_json)"
}

# The diagnose of the plugin's compute driver: $1 is the question of its link, the rest of $@ its check.
compute_driver_diagnose() {
  local dir="${OSHBX_PLUGIN_DIR#"$OSHBX_CFG/"}"
  # shellcheck disable=SC2034  # read by diagnose()
  link "$COMPUTE_DRIVER" "$1" "${@:2}" || DIAG_FAILED=1
  if [[ -n "$CFG_TEMPLATE" ]]; then
    echo "FAIL  template: template= cannot be used with ${dir} (remove ${dir} to use a template)"
    # shellcheck disable=SC2034  # read by diagnose()
    DIAG_FAILED=1
    return 0
  fi
  [[ -z "$CFG_FROM" ]] || return 0
  if "$COMPUTE_DRIVER" image inspect "$IMAGE" >/dev/null 2>&1; then
    echo "ok    image"
  else echo "pending image: built at the next oshbx"; fi
}
