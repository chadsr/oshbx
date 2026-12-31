# shellcheck shell=bash
# The driver hooks for a plugin whose oshbx_driver sets COMPUTE_DRIVER, the command that a call runs.

# The build arguments that the driver plugin adds to the build of the chain.
DRIVER_BUILD_ARGS=()
DRIVER_IMAGE_UNCHECKED=""
DRIVER_BUILD_CACHE=()
# The hooks that a driver plugin gets from this file when it defines no hooks of its own.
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
  [[ -z "${CHAIN_HASHES:-}" ]] || compute_driver_images_prune >/dev/null
}

# Remove the images of former chains and print them. Never with -f: an image that a sandbox runs on is kept.
compute_driver_images_prune() {
  local id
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

# Stop at a line of a Dockerfile that oshbx can't write into the one Dockerfile of the chain.
# $1 is the file, $2 the line, $3 the text and $4 what to write instead.
dockerfile_refused() {
  die "oshbx can't write a line of $1 into the one Dockerfile of the chain: $2: $3." "$4"
}

# Print the Dockerfile $2 as stage $1 of the one Dockerfile, which keeps the side stages of the layers apart.
# A form that oshbx can't write this way stops before the build, at its line.

# shellcheck disable=SC2016  # ${BASE} is the text of a Dockerfile line
stage_dockerfile() {
  local i=$1 file=$2 text n ref name k j from="" stage_k=-1 stage_n=0 named="" pat
  local -a lines=() from_lines=() side=() words=()
  local from_re=$'^[[:space:]]*FROM[[:space:]]+([^[:space:]]+)'
  from_re+=$'([[:space:]]+AS[[:space:]]+([^[:space:]]+))?[[:space:]]*$'
  # Continuation lines join, and a comment between them is dropped, as a Dockerfile reads them.
  # A joined line keeps the number of its first line.
  mapfile -t lines < <(awk '
    { l = $0; sub(/[ \t\r]+$/, "", l)
      if (!cont) start = NR
      else if (l ~ /^[ \t]*#/) next
      buf = buf l
      if (buf ~ /\\$/) { buf = substr(buf, 1, length(buf) - 1); cont = 1; next }
      cont = 0; printf "%d\t%s\n", start, buf; buf = "" }
    END { if (cont) printf "%d\t%s\n", start, buf }' "$file")
  for k in "${!lines[@]}"; do
    text=${lines[k]#*$'\t'}
    [[ "$text" =~ $from_re ]] || continue
    from_lines+=("$k")
    if ((i)) && [[ "${BASH_REMATCH[1]}" != '${BASE}' && -n "${BASH_REMATCH[3]}" ]]; then
      side+=("${BASH_REMATCH[3]}")
    fi
  done
  if ((i)); then
    # The stage of a layer is its one FROM ${BASE} line.
    for k in "${from_lines[@]}"; do
      text=${lines[k]#*$'\t'}
      [[ "$text" =~ $from_re ]] && [[ "${BASH_REMATCH[1]}" == '${BASE}' ]] && {
        stage_k=$k
        stage_n=$((stage_n + 1))
      }
    done
    ((stage_n == 1)) ||
      die "oshbx can't write $file into the one Dockerfile of the chain: it has ${stage_n} FROM \${BASE} lines." \
        "Write one FROM \${BASE} line, which oshbx replaces with the stage before it"
  elif ((${#from_lines[@]})); then
    # The stage of the base is its last FROM line.
    stage_k=${from_lines[${#from_lines[@]} - 1]}
    for k in "${from_lines[@]}"; do
      text=${lines[k]#*$'\t'}
      [[ "$k" != "$stage_k" && "$text" =~ $from_re ]] && [[ -n "${BASH_REMATCH[3]}" ]] && side+=("${BASH_REMATCH[3]}")
    done
  fi
  for k in "${!lines[@]}"; do
    n=${lines[k]%%$'\t'*}
    text=${lines[k]#*$'\t'}
    if [[ "$text" =~ $from_re ]]; then
      ref=${BASH_REMATCH[1]} name=${BASH_REMATCH[3]}
      if ((k == stage_k)); then
        if [[ -n "$name" ]]; then
          # The stage keeps the name that its line gives. The empty stage of the layer comes on top of it.
          named=$name
          ((i)) && text="FROM layer-$((i - 1)) AS $name"
        elif ((i)); then
          text="FROM layer-$((i - 1)) AS layer-$i"
        else text="$text AS layer-$i"; fi
      elif [[ -n "$name" ]]; then text="FROM $ref AS layer-$i-$name"; fi
      printf '%s\n' "$text"
      continue
    fi
    if ((i)); then
      # A layer builds on the frontend of the base.
      [[ "$text" =~ ^[[:space:]]*#[[:space:]]*syntax= ]] && continue
      [[ "$text" != *'${BASE}'* ]] ||
        dockerfile_refused "$file" "$n" "$text" "Use \${BASE} in its FROM \${BASE} line alone"
    fi
    [[ "$text" =~ ^[[:space:]]*ADD[[:space:]] ]] &&
      dockerfile_refused "$file" "$n" "$text" "Write a COPY line with words"
    if [[ "$text" =~ ^[[:space:]]*COPY[[:space:]] ]]; then
      from=""
      read -r -a words <<<"$text"
      j=1
      while [[ "${words[j]:-}" == --* ]]; do
        case "${words[j]}" in
        --from)
          from=1
          ((j += 1))
          ;;
        --from=*) from=1 ;;
        --chown | --chmod) ((j += 1)) ;;
        esac
        ((j += 1))
      done
      [[ "${words[j]:-}" != '['* ]] ||
        dockerfile_refused "$file" "$n" "$text" "Write the COPY as words, not as JSON"
      if [[ -z "$from" ]]; then
        for (( ; j < ${#words[@]} - 1; j++)); do words[j]="layer-$i/${words[j]}"; done
      fi
      text="${words[*]}"
    fi
    for name in "${side[@]}"; do
      pat="(--from[[:space:]=]|[^[:alnum:]_-]from=)${name}([^[:alnum:]_-]|\$)"
      while [[ "$text" =~ $pat ]]; do
        text="${text/"${BASH_REMATCH[0]}"/"${BASH_REMATCH[1]}layer-$i-$name${BASH_REMATCH[2]}"}"
      done
    done
    printf '%s\n' "$text"
  done
  [[ -z "$named" ]] || printf 'FROM %s AS layer-%d\n' "$named" "$i"
}

# Copy every stage of the chain into $WORK/build/layer-<i>/, and write the one Dockerfile of the chain beside them.
compute_driver_chain_stage() {
  local i
  work_dir
  mkdir -- "$WORK/build"
  for i in "${!CHAIN[@]}"; do
    ((i)) && log "image build: layer ${CHAIN[$i]#*/}"
    mkdir -- "$WORK/build/layer-$i"
    cp_follow "${CHAIN_DIRS[$i]}" . "$WORK/build/layer-$i" ||
      die "cannot copy the files of ${CHAIN_DIRS[$i]} into the build: make them readable"
    # The layer of a plugin that starts sessions gets the instruction lines, which chain_inputs hashed.
    if ((i)) && [[ -n "${OSHBX_HARNESS_CMD[${CHAIN[$i]#*/}]+x}" ]]; then
      instructions_file >"$WORK/build/layer-$i/oshbx-instructions.md"
    fi
    stage_dockerfile "$i" "${CHAIN_DIRS[$i]}/Dockerfile" >>"$WORK/build/Dockerfile"
  done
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
  local built
  DRIVER_BUILD_CACHE=()
  chain_inputs
  built="$("$COMPUTE_DRIVER" image inspect -f '{{ index .Config.Labels "oshbx.inputs" }}' "$IMAGE" 2>/dev/null)" ||
    built=""
  if ((REBUILD)) || [[ "$built" != "$INPUTS" ]]; then
    # Mark the image as unchecked, so that cleanup removes the tag when build or check_image fails.
    DRIVER_IMAGE_UNCHECKED=1
    ((REBUILD)) && DRIVER_BUILD_CACHE=(--no-cache)
    log "image build: ${IMAGE} (inputs ${INPUTS})"
    compute_driver_chain_stage
    step true "$COMPUTE_DRIVER" build "${DRIVER_BUILD_CACHE[@]}" "${DRIVER_BUILD_ARGS[@]}" \
      --label "oshbx.inputs=$INPUTS" -t "$IMAGE" "$WORK/build" ||
      die "the image ${IMAGE} does not build: ${COMPUTE_DRIVER^} said so above"
    check_image
    DRIVER_IMAGE_UNCHECKED=""
  fi
}

compute_driver_volume_create() {
  "$COMPUTE_DRIVER" volume create --label openshell.ai/sandbox-attachable=true \
    --label openshell.ai/sandbox-attachable-workspace=default "$1" >/dev/null
}

# Create the volumes that plugins mount. A volume that exists is left alone, with its owner.
compute_driver_volumes_prepare() {
  local m v rest err
  for m in "${OSHBX_MOUNTS[@]}"; do
    read -r v rest <<<"$m"
    "$COMPUTE_DRIVER" volume inspect "$v" >/dev/null 2>&1 && continue
    # Podman refuses to make a volume that exists: another session can have made it after the inspect.
    err="$(compute_driver_volume_create "$v" 2>&1)" ||
      "$COMPUTE_DRIVER" volume inspect "$v" >/dev/null 2>&1 ||
      die "cannot create the volume ${v} that a plugin mounts: ${err}"
  done
}

# Print the volumes that the plugins mount, as the configuration of the driver for OpenShell. jq escapes each path.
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

# Pass a driver configuration only when a plugin mounts a volume.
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
