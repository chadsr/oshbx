# shellcheck shell=bash

openspec_checkouts() {
  local d="$TOP" cfg json src msg id path
  [[ -n "$PREFIX" ]] && d="$TOP/${PREFIX%/}"
  while :; do
    [[ -f "$d/openspec/config.yaml" || -f "$d/openspec/config.yml" ]] && break
    [[ "$d" == "$TOP" ]] && return 0
    d="$(dirname -- "$d")"
  done
  cfg="$d/openspec/config.yaml"
  [[ -f "$cfg" ]] || cfg="$d/openspec/config.yml"
  id="$(awk '/^store:/{gsub(/[" ]/, "", $2); print $2; exit}' "$cfg" | clean)"
  [[ -n "$id" ]] || return 0
  if ! command -v openspec >/dev/null; then
    echo "WARNING: openspec is not installed on the host; store ${id} (${cfg}) is not synced" >&2
    return 0
  fi
  # Keep output on failure because unknown stores still return structured JSON with a fix hint.
  json="$(cd -- "$d" && openspec context --json 2>"$WORK/stderr" 7>&- 9>&-)" || true
  if [[ -z "$json" ]]; then
    echo "WARNING: openspec printed nothing for ${cfg}; store ${id} is not synced:" \
      "$(head -n 1 "$WORK/stderr" | clean)" >&2
    return 0
  fi
  json="$(jq -c . <<<"$json" 2>/dev/null)" || true
  src="$(jq -r '.root?.source? // empty' <<<"$json")"
  if [[ "$src" != declared ]]; then
    msg="$(jq -r '[.. | objects | .message? | strings][0] // empty' <<<"$json")"
    if [[ -n "$msg" ]]; then
      echo "WARNING: the store declared in ${cfg} is not synced: $(clean <<<"$msg")" >&2
      jq -r '[.. | objects | .fix? | strings][0] | select(.) | "  fix: " + .' <<<"$json" | clean >&2
    else
      echo "WARNING: cannot read the store that ${cfg} declares; it is not synced" >&2
    fi
    return 0
  fi
  id="$(jq -r '.root?.store_id? // empty' <<<"$json")"
  path="$(jq -r '.root?.path? // empty' <<<"$json")"
  if [[ -z "$id" || -z "$path" ]]; then
    echo "WARNING: openspec names no store for ${cfg}; it is not synced" >&2
    return 0
  fi
  printf '%s\t%s\t/sandbox/openspec-store-%s\n' "$id" "$path" "$id"
}

openspec_push_clean() { sx -- rm -rf -- /sandbox/.config/openspec; }

openspec_push_post() {
  local out
  out="$(oshbx_copy_in "${XDG_CONFIG_HOME:-$HOME/.config}/openspec" openspec /sandbox/.config 2>&1)" ||
    echo "WARNING: the OpenSpec configuration of the host did not go into the sandbox:" \
      "$(clean <<<"$out" | head -n 1)" >&2
}

openspec_push_all_post() {
  local c id target out
  for c in "${CHECKOUTS[@]}"; do
    [[ "$c" == openspec$'\t'* ]] || continue
    id="${c#*$'\t'}"
    id="${id%%$'\t'*}"
    target="${c##*$'\t'}"
    if out="$(sx -- openspec store register "$target" --id "$id" --yes 2>&1)"; then
      log "openspec store: ${id} at ${target}"
    else
      echo "WARNING: openspec in the sandbox did not register store ${id}: $(clean <<<"$out")" >&2
    fi
  done
}

openspec_image_built() { oshbx_runs; }
