# shellcheck shell=bash
# The driver hooks for a plugin whose oshbx_driver sets COMPUTE_DRIVER, the command a call runs.

# Build arguments the driver plugin adds to the build of a layer.
DRIVER_BUILD_ARGS=()
DRIVER_STAGE_N=0
DRIVER_IMAGE_UNCHECKED=""
DRIVER_TMP_TAGS=()
DRIVER_BUILD_CACHE=()
# The hooks a driver plugin gets from this file when it defines none of its own.
# shellcheck disable=SC2034  # read by oshbx_driver in lib/oshbx/plugin.sh
COMPUTE_DRIVER_HOOKS=(preflight image_cleanup image_prune image_stale image_id image_run image_build
  volumes_prepare marker_fragment create_args)

compute_driver_preflight() {
  local dir="${OSHBX_PLUGIN_DIR#"$OSHBX_CFG/"}"
  dir="${dir#"$OSHBX_ROOT/"}"
  command -v "$COMPUTE_DRIVER" >/dev/null || die "${COMPUTE_DRIVER} not found"
  [[ -z "$CFG_TEMPLATE" ]] ||
    die "template= cannot be used with ${dir}" \
      "(run 'oshbx plugins disable ${OSHBX_PLUGIN}' to use an OpenShell template)"
}

compute_driver_image_cleanup() {
  if [[ -n "${DRIVER_IMAGE_UNCHECKED:-}" ]]; then "$COMPUTE_DRIVER" image rm "$IMAGE" >/dev/null 2>&1 || true; fi
  if ((${#DRIVER_TMP_TAGS[@]})) && command -v "$COMPUTE_DRIVER" >/dev/null; then
    "$COMPUTE_DRIVER" image rm "${DRIVER_TMP_TAGS[@]}" >/dev/null 2>&1 || true
  fi
  [[ -z "${CHAIN_HASHES:-}" ]] || compute_driver_images_prune >/dev/null
}

# Remove the images of former chains and print them. Never with -f: an image a sandbox runs on is kept.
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
  local tag=$1 dir=$2 on=$3 plugin=${4:-} stage
  local -a args=()
  DRIVER_STAGE_N=$((DRIVER_STAGE_N + 1))
  stage="$WORK/stage-$DRIVER_STAGE_N"
  mkdir -- "$stage"
  cp_follow "$dir" . "$stage" || die "cannot copy the files of ${dir} into the build: make them readable"
  # The layer of a plugin that starts sessions gets the instruction lines, which chain_inputs hashed.
  if [[ -n "$plugin" && -n "${OSHBX_HARNESS_CMD[$plugin]+x}" ]]; then
    instructions_file >"$stage/oshbx-instructions.md"
  fi
  [[ -z "$on" ]] || args+=(--build-arg "BASE=$on" "${DRIVER_BUILD_ARGS[@]}")
  [[ "$tag" != "$IMAGE" ]] || args+=(--label "oshbx.inputs=$INPUTS")
  step true "$COMPUTE_DRIVER" build "${DRIVER_BUILD_CACHE[@]}" "${args[@]}" -t "$tag" "$stage" || {
    compute_driver_rm_tmp_tags
    return 1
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
    # Build the base when its hash changed, on a no-cache rebuild, or when it is the whole chain.
    if ((REBUILD)) || ((${#CHAIN[@]} == 1)) || ! "$COMPUTE_DRIVER" image inspect "$base_tag" >/dev/null 2>&1; then
      ((${#CHAIN[@]} != 1)) || prev="$IMAGE"
      compute_driver_stage_build "$prev" "$BASE_DIR" "" ||
        die "the base ${BASE} does not build: ${COMPUTE_DRIVER^} said so above"
    fi
    for ((i = 1; i < ${#CHAIN[@]}; i++)); do
      n=$((n + 1))
      if ((i + 1 == ${#CHAIN[@]})); then tag="$IMAGE"; else
        tag="oshbx-tmp-$$-$n"
        DRIVER_TMP_TAGS+=("$tag")
      fi
      log "image build: layer ${CHAIN[$i]#*/}"
      compute_driver_stage_build "$tag" "${CHAIN_DIRS[$i]}" "$prev" "${CHAIN[$i]#*/}" ||
        die "the layer ${CHAIN[$i]#*/} does not build: ${COMPUTE_DRIVER^} said so above"
      prev="$tag"
    done
    compute_driver_rm_tmp_tags
    check_image
    DRIVER_IMAGE_UNCHECKED=""
  fi
}

compute_driver_volume_create() {
  "$COMPUTE_DRIVER" volume create --label openshell.ai/sandbox-attachable=true \
    --label openshell.ai/sandbox-attachable-workspace=default "$1" >/dev/null
}

# Create the volumes plugins mount. One that exists is left alone, with the owner it has.
compute_driver_volumes_prepare() {
  local m v rest err
  for m in "${OSHBX_MOUNTS[@]}"; do
    read -r v rest <<<"$m"
    "$COMPUTE_DRIVER" volume inspect "$v" >/dev/null 2>&1 && continue
    # Podman refuses to create a volume that exists: another session may have made it since the inspect.
    err="$(compute_driver_volume_create "$v" 2>&1)" ||
      "$COMPUTE_DRIVER" volume inspect "$v" >/dev/null 2>&1 ||
      die "cannot create the volume ${v} that a plugin mounts: ${err}"
  done
}

# The volumes the plugins mount, as the driver's own configuration for OpenShell. jq escapes every path.
compute_driver_mounts_json() {
  local m v t ro list=""
  for m in "${OSHBX_MOUNTS[@]}"; do
    read -r v t ro <<<"$m"
    [[ "$ro" != ro ]] && ro=false || ro=true
    list+="$(jq -nc --arg v "$v" --arg t "$t" --argjson ro "$ro" \
      '{type:"volume",source:$v,target:$t,read_only:$ro}'),"
  done
  jq -nc --arg d "$COMPUTE_DRIVER" --argjson mounts "[${list%,}]" '{($d): {mounts: $mounts}}'
}

compute_driver_marker_fragment() { compute_driver_mounts_json; }

# The call passes a driver configuration only when a plugin mounts a volume.
compute_driver_create_args() {
  ((${#OSHBX_MOUNTS[@]})) || return 0
  printf '%s\0' --driver-config-json "$(compute_driver_mounts_json)"
}

# Diagnose the compute driver: $1 names the check, the rest of $@ is its command.
compute_driver_diagnose() {
  local dir="${OSHBX_PLUGIN_DIR#"$OSHBX_CFG/"}"
  dir="${dir#"$OSHBX_ROOT/"}"
  # shellcheck disable=SC2034  # set here, and read by diagnose() at the end
  link "$COMPUTE_DRIVER" "$1" "${@:2}" || DIAG_FAILED=1
  if [[ -n "$CFG_TEMPLATE" ]]; then
    echo "FAIL  template: template= cannot be used with ${dir}" \
      "(run 'oshbx plugins disable ${OSHBX_PLUGIN}' to use a template)"
    # shellcheck disable=SC2034  # set here, and read by diagnose() at the end
    DIAG_FAILED=1
    return 0
  fi
  [[ -z "$CFG_FROM" ]] || return 0
  if "$COMPUTE_DRIVER" image inspect "$IMAGE" >/dev/null 2>&1; then
    echo "ok    image"
  else echo "pending image: built at the next oshbx"; fi
}
