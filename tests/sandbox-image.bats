#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'
setup() { common_setup; }

with_layer() {
  mkdir -p -- "$OSHBX_CFG/$1s/$2/image"
  # shellcheck disable=SC2016  # the stub runs this
  printf 'ARG BASE\nFROM ${BASE}\n' >"$OSHBX_CFG/$1s/$2/image/Dockerfile"
  : >"$OSHBX_CFG/$1s/$2/image/$2-marker"
  # A plugin of the configuration folder that is on remains trusted, as its user agreed.
  [[ "$1" != plugin ]] || { [[ ! -f "$OSHBX_STATE_DIR/trust/$2" ]] || trust "$2"; }
}
second_base() {
  : >"$OSHBX_CFG/bases/alpine/alpine-marker"
  cp -R -- "$OSHBX_CFG/bases/alpine" "$OSHBX_CFG/bases/other"
  mv -- "$OSHBX_CFG/bases/other/alpine-marker" "$OSHBX_CFG/bases/other/other-marker"
}
four_stages() {
  ready proj
  plugins_off a
  stub_harness claude
  stub_harness opencode
  with_layer plugin claude
  with_layer plugin opencode
  write_plugin mise </dev/null
  write_plugin pass </dev/null
  with_layer plugin mise
  printf 'harness=claude\n' >>"$OSHBX_CFG/config"
}
builds() { grep -E '^docker build -' "$MOCK_LOG"; }
tag_of() { sed -E 's/.* -t ([^[:space:]]+) [^[:space:]]+$/\1/' <<<"$1"; }
built_once() {
  ready proj a
  # The lines of config that follow the directory: base=alpine, in a test that changes the copy of the base.
  [[ ${#} -le 1 ]] || printf '%s\n' "${@:2}" >>"$OSHBX_CFG/config"
  with_layer plugin a
  harness_binary a 'true'
  run oshbx "$1"
  assert_success
}

@test "sandbox-image: The chain of layers (Plugins in name order): the chain is the base, claude, mise, opencode, and its result is oshbx-sandbox" {
  local d="$BATS_TEST_TMPDIR/proj"
  four_stages
  run oshbx "$d" rebuild
  assert_success
  run grep -E '^docker build context: .*-marker$' "$MOCK_LOG"
  assert_output "$(printf 'docker build context: layer-1/claude-marker\ndocker build context: layer-2/mise-marker\ndocker build context: layer-3/opencode-marker')"
  run builds
  assert_equal 1 "${#lines[@]}"
  assert_matches "${lines[0]}" ' --label oshbx.inputs=[0-9a-f]{12} -t oshbx-sandbox '
}

@test "sandbox-image: The chain of layers (A layer of the base's drop-ins): the image/ of bases/<base>.d builds right after the base" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  plugins_off a
  stub_harness claude
  write_plugin pass </dev/null
  with_layer plugin claude
  with_layer base alpine.d
  run oshbx "$d" rebuild
  assert_success
  assert_output --partial '==> image build: layer alpine.d'
  run grep -E '^docker build context: .*-marker$' "$MOCK_LOG"
  assert_output "$(printf 'docker build context: layer-1/alpine.d-marker\ndocker build context: layer-2/claude-marker')"
  run builds
  assert_equal 1 "${#lines[@]}"
  assert_equal oshbx-sandbox "$(tag_of "${lines[0]}")"
}

@test "sandbox-image: The chain of layers (A layer of a plugin's drop-ins): the image/ of the drop-in directory of a plugin builds right after the layer of the plugin" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  plugins_off a
  stub_harness claude
  write_plugin mise </dev/null
  with_layer plugin claude
  with_layer plugin claude.d
  trust claude
  with_layer plugin mise
  run oshbx "$d" rebuild
  assert_success
  run grep -E '^docker build context: .*-marker$' "$MOCK_LOG"
  assert_output "$(printf 'docker build context: layer-1/claude-marker\ndocker build context: layer-2/claude.d-marker\ndocker build context: layer-3/mise-marker')"
}

@test "sandbox-image: One build for the chain (One build): the driver builds once, and the Dockerfile has the stages of the chain in order" {
  local d="$BATS_TEST_TMPDIR/proj"
  four_stages
  run oshbx "$d" rebuild
  assert_success
  run builds
  assert_equal 1 "${#lines[@]}"
  assert_matches "${lines[0]}" '^docker build --no-cache --label oshbx.inputs=[0-9a-f]{12} -t oshbx-sandbox [^[:space:]]+$'
  run sed -n 's/^docker build Dockerfile: \(FROM .* AS layer-[0-9]*\)$/\1/p' "$MOCK_LOG"
  assert_line --index 0 --regexp '^FROM [^ ]+ AS layer-0$'
  assert_line --index 1 'FROM layer-0 AS layer-1'
  assert_line --index 2 'FROM layer-1 AS layer-2'
  assert_line --index 3 'FROM layer-2 AS layer-3'
  assert_equal 4 "${#lines[@]}"
}

@test "sandbox-image: One build for the chain (A layer that names its stage): a FROM \${BASE} AS final line keeps its name as a side stage" {
  local d="$BATS_TEST_TMPDIR/proj" layer="$OSHBX_CFG/plugins/mine/image"
  ready proj
  write_plugin mine </dev/null
  with_layer plugin mine
  # shellcheck disable=SC2016  # the stub runs this
  printf 'ARG BASE\nFROM ${BASE} AS final\nCOPY mine-marker /mine\n' >"$layer/Dockerfile"
  trust mine
  run oshbx "$d" rebuild
  assert_success
  run grep -E '^docker build Dockerfile: (FROM (layer-0|final)|COPY layer-1/)' "$MOCK_LOG"
  assert_output "$(printf 'docker build Dockerfile: FROM layer-0 AS final\ndocker build Dockerfile: COPY layer-1/mine-marker /mine\ndocker build Dockerfile: FROM final AS layer-1')"
}

# The layers of the plugins one and two, each with a package stage and a profile.sh of its own.
two_layers() {
  local name
  for name in one two; do
    write_plugin "$name" </dev/null
    with_layer plugin "$name"
    printf 'x\n' >"$OSHBX_CFG/plugins/$name/image/profile.sh"
    # shellcheck disable=SC2016  # the stub runs this
    printf 'ARG BASE\nFROM node:22 AS package\nCOPY package.json /package/\nRUN --mount=from=package,source=/package,target=/src cat /src/package.json\nFROM ${BASE}\nCOPY --from=package /out /out\nCOPY --from package /out /out2\nCOPY profile.sh /etc/profile.d/%s.sh\n' \
      "$name" >"$OSHBX_CFG/plugins/$name/image/Dockerfile"
    trust "$name"
  done
}

@test "sandbox-image: A layer keeps its own stages and files (Two layers with a package stage): the Dockerfile renames the stages and what refers to them" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  two_layers
  run oshbx "$d" rebuild
  assert_success
  run grep -E '^docker build Dockerfile: (FROM .*package|COPY --from)' "$MOCK_LOG"
  assert_output "$(printf '%s\n' \
    'docker build Dockerfile: FROM node:22 AS layer-1-package' \
    'docker build Dockerfile: COPY --from=layer-1-package /out /out' \
    'docker build Dockerfile: COPY --from layer-1-package /out /out2' \
    'docker build Dockerfile: FROM node:22 AS layer-2-package' \
    'docker build Dockerfile: COPY --from=layer-2-package /out /out' \
    'docker build Dockerfile: COPY --from layer-2-package /out /out2')"
  run grep -E '^docker build Dockerfile: RUN --mount=from=' "$MOCK_LOG"
  assert_output --regexp '^docker build Dockerfile: RUN --mount=from=layer-1-package,'
}

@test "sandbox-image: A layer keeps its own stages and files (Two layers with a profile.sh): each COPY takes the file of its layer" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  two_layers
  run oshbx "$d" rebuild
  assert_success
  # The base brings a profile.sh of its own, which keeps its place.
  run grep -E '^docker build Dockerfile: COPY layer-[0-9]+/profile.sh' "$MOCK_LOG"
  assert_output "$(printf 'docker build Dockerfile: COPY layer-0/profile.sh /etc/profile.d/oshbx.sh\ndocker build Dockerfile: COPY layer-1/profile.sh /etc/profile.d/one.sh\ndocker build Dockerfile: COPY layer-2/profile.sh /etc/profile.d/two.sh')"
  run grep -E '^docker build context: layer-[0-9]+/profile.sh$' "$MOCK_LOG"
  assert_output "$(printf 'docker build context: layer-0/profile.sh\ndocker build context: layer-1/profile.sh\ndocker build context: layer-2/profile.sh')"
}

@test "sandbox-image: Checks before the first build (A Dockerfile oshbx can't combine): each of the four forms stops before any build" {
  local d="$BATS_TEST_TMPDIR/proj" layer="$OSHBX_CFG/plugins/mine/image" form
  ready proj
  write_plugin mine </dev/null
  with_layer plugin mine
  # shellcheck disable=SC2016  # the stub runs this
  for form in 'ADD mine-marker /x|Write a COPY line with words' \
    'COPY ["mine-marker", "/x"]|Write the COPY as words, not as JSON' \
    'RUN echo ${BASE}|Use ${BASE} in its FROM ${BASE} line alone'; do
    # shellcheck disable=SC2016  # the stub runs this
    printf 'ARG BASE\nFROM ${BASE}\n%s\n' "${form%%|*}" >"$layer/Dockerfile"
    trust mine
    forget_calls
    run oshbx "$d" rebuild
    assert_failure
    assert_output --partial "$layer/Dockerfile"
    assert_output --partial ": 3: ${form%%|*}. ${form#*|}"
    assert_not_called '^docker build '
  done
  printf 'ARG BASE\nFROM alpine\n' >"$layer/Dockerfile"
  trust mine
  forget_calls
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial "${layer}/Dockerfile into the one Dockerfile of the chain: it has 0 FROM \${BASE} lines. Write one FROM \${BASE} line"
  assert_not_called '^docker build '
}

@test "sandbox-image: Contents of a base (A new sandbox): the base alone gives bash, git, HOME=/sandbox and DO_NOT_TRACK=1, and git runs in it with no network" {
  local d="$BATS_TEST_TMPDIR/proj" base pkg
  for base in "$ROOT"/bases/*/Dockerfile; do
    for pkg in bash git ca-certificates coreutils findutils grep sed gawk diffutils make curl jq ripgrep; do
      assert_file_contains "$base" "$pkg"
    done
    assert_file_matches "$base" '(useradd|adduser).*--uid 1000.*--shell /bin/bash'
    assert_file_matches "$base" '^ENV HOME=/sandbox$'
    assert_file_matches "$base" '^ENV DO_NOT_TRACK=1$'
    assert_file_matches "$base" '^USER [0-9]+(:[0-9]+)?$'
    assert_file_matches "$base" '/sandbox/\.local/(share|state)'
  done
  ready proj
  run oshbx "$d" rebuild
  assert_success
  checked_image git
  run builds
  assert_equal 1 "${#lines[@]}"
  assert_matches "${lines[0]}" '^docker build --no-cache --label oshbx.inputs=[0-9a-f]{12} -t oshbx-sandbox [^[:space:]]+$'
}

@test "sandbox-image: The XDG variables stay unset in a sandbox (A tool looks for its state): no base sets an XDG variable, and each makes the folders a tool falls back to" {
  local base
  for base in "$ROOT"/bases/*/Dockerfile; do
    run grep -E '^[[:space:]]*ENV.*XDG' "$base"
    assert_failure
    assert_file_matches "$base" '/sandbox/\.config'
    assert_file_matches "$base" '/sandbox/\.cache'
    assert_file_matches "$base" '/sandbox/\.local/share'
    assert_file_matches "$base" '/sandbox/\.local/state'
  done
}

@test "sandbox-image: Pinned variables (A profile tries to override): each variable a base or a layer sets with ENV is held readonly by its file under /etc/profile.d" {
  local dockerfile dir env
  for dockerfile in "$ROOT"/bases/*/Dockerfile "$ROOT"/plugins/*/image/Dockerfile "$ROOT"/plugins/*/image/Dockerfile; do
    dir="$(dirname "$dockerfile")"
    while IFS= read -r env; do
      assert_regex "$env" '^ENV [^[:space:]]+$'
      run sed -nE 's/^COPY ([^[:space:]]+) \/etc\/profile\.d\/[^[:space:]]+\.sh$/\1/p' "$dockerfile"
      assert_output --regexp '^[^[:space:]]+$'
      run grep -Fqx "readonly ${env#ENV }" "$dir/$output"
      assert_success
    done < <(grep -E '^ENV ' "$dockerfile")
  done
}

@test "sandbox-image: The base (The default): when config names no base, the image is built on alpine" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  second_base
  run oshbx "$d" rebuild
  assert_success
  assert_not_called 'docker build context: other-marker'
}

@test "sandbox-image: The base (A directory of the default base): a bases/alpine of the configuration folder is not built without a base= line" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  : >"$OSHBX_CFG/bases/alpine/alpine-marker"
  run oshbx "$d" rebuild
  assert_success
  assert_not_called 'docker build context: alpine-marker'
}

@test "sandbox-image: The base (Another base): when config holds the name of another base, the image is built on that one" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  second_base
  printf 'base=other\n' >>"$OSHBX_CFG/config"
  run oshbx "$d" rebuild
  assert_success
  assert_file_contains "$MOCK_LOG" '^docker build context: layer-0/other-marker$'
  assert_not_called 'docker build context: layer-0/alpine-marker'
}

@test "sandbox-image: The base (The base that \`base=\` names): with base=alpine, the alpine of the configuration folder is built" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  : >"$OSHBX_CFG/bases/alpine/alpine-marker"
  printf 'base=alpine\n' >>"$OSHBX_CFG/config"
  run oshbx "$d" rebuild
  assert_success
  assert_file_contains "$MOCK_LOG" '^docker build context: layer-0/alpine-marker$'
}

@test "sandbox-image: The base (A link whose target is gone): with base=alpine, a bases/alpine whose target is gone stops oshbx" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  rm -rf -- "$OSHBX_CFG/bases/alpine"
  ln -s "$BATS_TEST_TMPDIR/gone" "$OSHBX_CFG/bases/alpine"
  printf 'base=alpine\n' >>"$OSHBX_CFG/config"
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial 'bases/alpine is a link whose target is gone'
  assert_not_called '^docker build --'
}

@test "sandbox-image: A base that is not there (A misspelt base): oshbx stops and names the bases that are there" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  second_base
  printf 'base=alpin\n' >>"$OSHBX_CFG/config"
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial "the base alpin is not in $OSHBX_CFG/bases or $ROOT/bases: the bases there are alpine other."
  assert_output --partial "base= in $OSHBX_CFG/config"
  assert_not_called '^docker build --'
  assert_not_called 'openshell sandbox delete'
}

@test "sandbox-image: A drop-in directory of the base (Left out of the bases): a bases/<base>.d is no base, and the remedy for a misspelt base names the bases alone" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  with_layer base alpine.d
  printf 'base=alpin\n' >>"$OSHBX_CFG/config"
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial "the bases there are alpine."
}

@test "sandbox-image: A drop-in directory of the base (A name that is no base): oshbx warns once that a bases/*.d names no base, and says to rename it or remove it" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  mkdir -p -- "$OSHBX_CFG/bases/debuan.d"
  : >"$OSHBX_CFG/bases/debuan.d/debuan.d-marker"
  run oshbx "$d" rebuild
  assert_success
  assert_line --regexp '^WARNING: bases/debuan\.d names no base: rename it to <base>\.d or remove it$'
  run grep -c 'names no base' <<<"$output"
  assert_success
  assert_output 1
  assert_not_called 'docker build context: debuan.d-marker'
}

@test "sandbox-image: A drop-in directory of the base (No Dockerfile): an image/ without a Dockerfile stops oshbx before anything runs, which names the directory and the fix" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  mkdir -p -- "$OSHBX_CFG/bases/alpine.d/image"
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial "the layer of alpine.d has no Dockerfile: $OSHBX_CFG/bases/alpine.d/image/Dockerfile (add one, or remove the image directory)"
  assert_not_called '^docker build --'
}

@test "sandbox-image: A drop-in directory of the base (A file changed): a changed file of the layer of <base>.d builds the chain again at the next start" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  with_layer base alpine.d
  with_layer plugin a
  harness_binary a 'true'
  run oshbx "$d"
  assert_success
  assert_file_contains "$MOCK_LOG" '^docker build context: layer-1/alpine.d-marker$'
  forget_calls
  run oshbx "$d"
  assert_success
  refute_output --partial 'image build'
  printf 'x' >>"$OSHBX_CFG/bases/alpine.d/image/alpine.d-marker"
  edited "$d"
  forget_calls
  run oshbx "$d"
  assert_success
  assert_output --partial '==> image build: oshbx-sandbox'
  assert_output --partial "==> sandbox layout, image, mount or policy changed: replacing $(sb_name "$d")"
}

@test "sandbox-image: The drop-ins of the base that are no drop-ins (A file that is no drop-in): a README.md in bases/<base>.d stops oshbx before anything runs, which names the file and the fix" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  mkdir -p -- "$OSHBX_CFG/bases/alpine.d"
  : >"$OSHBX_CFG/bases/alpine.d/README.md"
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial "ERROR: the base alpine: $OSHBX_CFG/bases/alpine.d/README.md is no drop-in"
  assert_output --partial 'rename it to end in .yaml, or remove it'
  assert_not_called '^docker build --'
}

@test "sandbox-image: The drop-ins of the base that are no drop-ins (A directory that ends in .yaml): a bases/<base>.d/x.yaml that is a directory stops oshbx with an ERROR line and no shell error" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  mkdir -p -- "$OSHBX_CFG/bases/alpine.d/x.yaml"
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial "ERROR: the base alpine: $OSHBX_CFG/bases/alpine.d/x.yaml is no drop-in"
  refute_output --partial 'read error'
  refute_output --partial 'unbound variable'
  assert_not_called '^docker build --'
}

@test "sandbox-image: The inputs of an image (The label): oshbx-sandbox carries oshbx.inputs with a hash of what the chain was built from" {
  local d="$BATS_TEST_TMPDIR/proj" label other
  ready proj
  printf 'base=alpine\n' >>"$OSHBX_CFG/config"
  with_layer plugin a
  run oshbx "$d" rebuild
  assert_success
  label="$(sed -n 1p "$OSHBX_TEST_SBOX/images/oshbx-sandbox")"
  assert_matches "$label" '^[0-9a-f]{12}$'
  assert_file_matches "$MOCK_LOG" "^docker build --no-cache --label oshbx.inputs=$label -t oshbx-sandbox "
  run oshbx "$d" rebuild
  assert_equal "$label" "$(sed -n 1p "$OSHBX_TEST_SBOX/images/oshbx-sandbox")"
  printf 'x' >>"$OSHBX_CFG/plugins/a/image/a-marker"
  trust a
  run oshbx "$d" rebuild
  other="$(sed -n 1p "$OSHBX_TEST_SBOX/images/oshbx-sandbox")"
  [[ "$other" =~ ^[0-9a-f]{12}$ && "$other" != "$label" ]]
  label=$other
  printf 'x' >>"$OSHBX_CFG/bases/alpine/Dockerfile"
  run oshbx "$d" rebuild
  other="$(sed -n 1p "$OSHBX_TEST_SBOX/images/oshbx-sandbox")"
  [[ "$other" =~ ^[0-9a-f]{12}$ && "$other" != "$label" ]]
}

@test "sandbox-image: Built again when the inputs change (A file of a layer changed): the next start builds the chain again and replaces the sandbox" {
  local d="$BATS_TEST_TMPDIR/proj"
  built_once "$d"
  run oshbx "$d"
  assert_success
  refute_output --partial 'image build'
  refute_output --partial 'replacing'
  printf 'x' >>"$OSHBX_CFG/plugins/a/image/a-marker"
  trust a
  edited "$d"
  forget_calls
  run oshbx "$d"
  assert_success
  assert_output --partial '==> image build: oshbx-sandbox'
  assert_output --partial "==> sandbox layout, image, mount or policy changed: replacing $(sb_name "$d")"
  pulled_before_replaced "$d"
  assert_file_contains "$d/a" agent
}

@test "sandbox-image: Built again when the inputs change (A plugin turned on): the hash changes, the image is built again, and the sandbox is replaced at its next start" {
  local d="$BATS_TEST_TMPDIR/proj"
  built_once "$d"
  stub_harness b
  with_layer plugin b
  printf 'harness=a\n' >>"$OSHBX_CFG/config"
  edited "$d"
  forget_calls
  run oshbx "$d"
  assert_success
  assert_output --partial '==> image build: layer b'
  assert_output --partial '==> image build: layer a'
  assert_output --partial "replacing $(sb_name "$d")"
  assert_file_contains "$MOCK_LOG" '^docker build context: layer-2/b-marker$'
  pulled_before_replaced "$d"
}

@test "sandbox-image: Superseded images are removed (After a build): the previous final image goes when the command ends, and nothing is printed about it" {
  local d="$BATS_TEST_TMPDIR/proj" images="$OSHBX_TEST_SBOX/images"
  built_once "$d"
  write_plugin mine </dev/null
  with_layer plugin mine
  forget_calls
  run oshbx "$d"
  assert_success
  refute_output --partial 'pruned'
  assert_file_not_exists "$images/dangling/sha256:1"
  assert_file_contains "$MOCK_LOG" '^docker image rm sha256:1$'
}

@test "sandbox-image: Superseded images are removed (The base changed): the command ends without removing anything for the base, which has no tag, and prints nothing about it" {
  local d="$BATS_TEST_TMPDIR/proj" images="$OSHBX_TEST_SBOX/images"
  built_once "$d" base=alpine
  printf 'x' >>"$OSHBX_CFG/bases/alpine/Dockerfile"
  forget_calls
  run oshbx "$d"
  assert_success
  assert_output --partial '==> image build: oshbx-sandbox'
  refute_output --partial 'pruned'
  assert_not_called 'oshbx-base'
  assert_file_contains "$MOCK_LOG" '^docker image rm sha256:1$'
  run bash -c 'cd -- "$1" && find . -mindepth 1 -maxdepth 1 \! -name .n | sed "s|^\\./||" | LC_ALL=C sort' \
    _ "$images"
  assert_output oshbx-sandbox
}

@test "sandbox-image: Superseded images are removed (oshbx prune): the final image of a former chain goes, and oshbx names it" {
  local d="$BATS_TEST_TMPDIR/proj" images="$OSHBX_TEST_SBOX/images"
  built_once "$d"
  mkdir -p -- "$images/dangling"
  printf 'abc\nsha256:7\n' >"$images/dangling/sha256:7"
  export MOCK_SANDBOX_LIST='{"sandboxes":[]}'
  forget_calls
  run oshbx "$BATS_TEST_TMPDIR" prune
  assert_success
  assert_output --partial '==> pruned image: sha256:7'
  refute_output --partial 'nothing to prune'
  assert_not_called 'oshbx-base'
  assert_file_not_exists "$images/dangling"
  assert_file_exists "$images/oshbx-sandbox"
}

@test "sandbox-image: An image a sandbox still runs from stays (A sandbox still runs from it): the image stays while a sandbox runs from it, and oshbx prune removes it once that sandbox is gone" {
  local d="$BATS_TEST_TMPDIR/proj" images="$OSHBX_TEST_SBOX/images"
  built_once "$d"
  write_plugin mine </dev/null
  with_layer plugin mine
  export MOCK_IMAGE_RM_FAIL=1
  run oshbx "$d"
  assert_success
  refute_output --partial 'pruned image'
  assert_file_exists "$images/dangling/sha256:1"
  unset MOCK_IMAGE_RM_FAIL
  export MOCK_SANDBOX_LIST='{"sandboxes":[]}'
  forget_calls
  run oshbx "$BATS_TEST_TMPDIR" prune
  assert_success
  assert_output --partial '==> pruned image: sha256:1'
  assert_file_not_exists "$images/dangling"
}

@test "sandbox-image: No image is removed with a prebuilt source (A prebuilt source): oshbx prune removes no image while config holds from= or template=" {
  local images="$OSHBX_TEST_SBOX/images" source
  ready proj
  mkdir -p -- "$images/dangling"
  printf 'abc\nsha256:7\n' >"$images/dangling/sha256:7"
  export MOCK_SANDBOX_LIST='{"sandboxes":[]}'
  for source in 'from=ghcr.io/example/sandbox:latest' 'template=my-tmpl'; do
    printf '%s\nplugins=a docker\n' "$source" >"$OSHBX_CFG/config"
    forget_calls
    run oshbx "$BATS_TEST_TMPDIR" prune
    assert_success
    assert_output '==> nothing to prune'
    assert_not_called '^docker image ls'
    assert_not_called '^docker image rm'
    assert_file_exists "$images/dangling/sha256:7"
  done
}

@test "sandbox-image: The files of a layer are staged following links (A dangling link): the build goes on without what it points to" {
  local d="$BATS_TEST_TMPDIR/proj" image="$BATS_TEST_TMPDIR/linked"
  ready proj
  write_plugin mine </dev/null
  with_layer plugin mine
  ln -s "$BATS_TEST_TMPDIR/nowhere" "$OSHBX_CFG/plugins/mine/image/gone"
  run oshbx "$d" rebuild
  assert_success
  assert_file_contains "$MOCK_LOG" '^docker build context: layer-1/mine-marker$'
  assert_not_called 'docker build context: layer-1/gone'
  printf 'x\n' >"$image"
  ln -s "$image" "$OSHBX_CFG/plugins/mine/image/linked"
  trust mine
  run oshbx "$d" rebuild
  assert_success
  assert_file_contains "$MOCK_LOG" '^docker build context: layer-1/linked$'
}

@test "sandbox-image: Rebuild (No cache): the driver's one build gets --no-cache, the sandbox is created, and no harness runs" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  write_plugin mine </dev/null
  with_layer plugin a
  with_layer plugin mine
  rm -- "$OSHBX_TEST_SBOX/$(sb_name "$d")"
  run oshbx "$d" rebuild
  assert_success
  run builds
  assert_equal 1 "${#lines[@]}"
  assert_matches "${lines[0]}" '^docker build --no-cache --label oshbx.inputs=[0-9a-f]{12} -t oshbx-sandbox [^[:space:]]+$'
  assert_file_contains "$MOCK_LOG" "^openshell sandbox create .* --name $(sb_name "$d") "
  assert_not_called 'openshell sandbox exec .* -- a$'
  harness_binary a 'true'
  forget_calls
  printf 'x' >>"$OSHBX_CFG/plugins/a/image/a-marker"
  trust a
  run oshbx "$d"
  assert_success
  assert_not_called '^docker build --no-cache'
}

@test "sandbox-image: Checks before the first use (One run): git --version and every check_image command run in one call, before any image_built hook" {
  local d="$BATS_TEST_TMPDIR/proj" name
  ready proj
  for name in mise npm; do
    printf 'description A tool\ncheck_image %s\n' "$name" | write_conf "$name"
    # shellcheck disable=SC2016  # the hook runs this
    write_plugin "$name" <<PLUGIN
${name}_image_built() { echo "${name} hook ran" >>"\$MOCK_LOG"; }
PLUGIN
  done
  run oshbx "$d" rebuild
  assert_success
  checked_image git mise npm
  # The one call comes before the hook of each plugin.
  awk '/^docker run --rm --network none oshbx-sandbox /{c = 1; next} / hook ran$/{if (!c) exit 1}' "$MOCK_LOG"
  run grep -c ' hook ran$' "$MOCK_LOG"
  assert_output 2
}

@test "sandbox-image: The image is checked before it is used (A tool doesn't run): the tag is removed, no sandbox is created, and the next start builds the image again" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  rm -- "$OSHBX_TEST_SBOX/$(sb_name "$d")"
  cat >>"$OSHBX_CFG/plugins/a/plugin.sh" <<'PLUGIN'
a_image_built() { docker run --rm --network none "$IMAGE" a --version; }
PLUGIN
  trust a
  export MOCK_IMAGE_VERIFY_FAIL=a
  run oshbx "$d" rebuild
  assert_failure
  checked_image git
  assert_file_contains "$MOCK_LOG" '^docker run --rm --network none oshbx-sandbox a --version$'
  assert_file_not_exists "$OSHBX_TEST_SBOX/images/oshbx-sandbox"
  assert_file_contains "$MOCK_LOG" '^docker image rm oshbx-sandbox$'
  assert_not_called 'openshell sandbox create'
  unset MOCK_IMAGE_VERIFY_FAIL
  forget_calls
  run oshbx "$d" rebuild
  assert_success
  assert_output --partial '==> image build: oshbx-sandbox'
  assert_file_exists "$OSHBX_TEST_SBOX/images/oshbx-sandbox"
  assert_file_exists "$OSHBX_TEST_SBOX/$(sb_name "$d")"
}

@test "sandbox-image: The image is checked before it is used (A signal during the build): the build is ended with oshbx, the tag is removed, and the next start builds the image again" {
  local d="$BATS_TEST_TMPDIR/proj" log="$BATS_TEST_TMPDIR/session.log" i sig pid rc
  ready proj
  harness_binary a 'true'
  export MOCK_DOCKER_BUILD_WAIT=oshbx-sandbox
  for sig in TERM INT; do
    rm -f -- "$OSHBX_TEST_SBOX/images/oshbx-sandbox"
    forget_calls
    oshbx_background "$d" "$log"
    pid=$!
    for ((i = 0; i < 100; i++)); do
      grep -q '^docker build .* -t oshbx-sandbox ' "$MOCK_LOG" && break
      sleep 0.1
    done
    run grep '^docker build .* -t oshbx-sandbox ' "$MOCK_LOG"
    assert_success
    kill -s "$sig" "$pid"
    rc=0
    wait "$pid" || rc=$?
    assert_equal 1 "$rc"
    sleep 3
    assert_file_not_exists "$OSHBX_TEST_SBOX/images/oshbx-sandbox"
    assert_file_contains "$MOCK_LOG" '^docker image rm oshbx-sandbox$'
    assert_not_called 'openshell sandbox create'
  done
  unset MOCK_DOCKER_BUILD_WAIT
  forget_calls
  run oshbx "$d"
  assert_success
  assert_output --partial '==> image build: oshbx-sandbox'
  assert_file_exists "$OSHBX_TEST_SBOX/images/oshbx-sandbox"
}

@test "sandbox-image: Clear failures before anything is built (No Dockerfile): oshbx stops and names the missing file" {
  local d="$BATS_TEST_TMPDIR/proj" layer="$OSHBX_CFG/plugins/mine/image"
  ready proj
  write_plugin mine </dev/null
  mkdir -p -- "$layer"
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial "the layer of mine has no Dockerfile: $layer/Dockerfile (add one, or remove the image directory)"
  assert_not_called '^docker build --'
  assert_not_called 'openshell sandbox delete'
  if ((EUID != 0)); then
    with_layer plugin mine
    chmod 000 "$layer/mine-marker"
    trust mine
    run oshbx "$d" rebuild
    assert_failure
    assert_output --partial "cannot read the files of the stage layer/mine in $layer: make them readable, or remove the layer"
    assert_not_called '^docker build --'
  fi
}

@test "sandbox-image: An image that does not build (The build fails): oshbx stops with what Docker printed, and no sandbox is created" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  write_plugin mine </dev/null
  with_layer plugin a
  with_layer plugin mine
  rm -- "$OSHBX_TEST_SBOX/$(sb_name "$d")"
  export MOCK_DOCKER_BUILD_FAIL=mine-marker
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial 'mock docker: the build of oshbx-sandbox fails'
  assert_output --partial 'the image oshbx-sandbox does not build: Docker said so above'
  assert_not_called 'openshell sandbox create'
  assert_file_not_exists "$OSHBX_TEST_SBOX/images/oshbx-sandbox"
  assert_file_contains "$MOCK_LOG" '^docker image rm oshbx-sandbox$'
  unset MOCK_DOCKER_BUILD_FAIL
  forget_calls
  run oshbx "$d" rebuild
  assert_success
  assert_file_exists "$OSHBX_TEST_SBOX/$(sb_name "$d")"
}

@test "sandbox-image: A layer adds a harness or a tool (The configuration of a harness): every bundled harness keeps its configuration under /etc, which the build writes for root" {
  local dir
  for dir in "$ROOT"/plugins/opencode/image "$ROOT"/plugins/claude/image "$ROOT"/plugins/codex/image; do
    run grep -E '^COPY [^#]* /etc/[a-z-]+/?$' "$dir/Dockerfile"
    assert_success
    refute_output --partial -- '--chown'
    run tail -n 1 "$dir/Dockerfile"
    assert_output 'USER 1000'
  done
}

@test "sandbox-image: A layer builds on every base (A binary for one libc): a layer that brings a binary for one libc fails its build naming the base" {
  local dir f
  for dir in "$ROOT"/plugins/*/image; do
    # A layer picks its binary in its Dockerfile or in a script that it runs.
    for f in "$dir/Dockerfile" "$dir"/*.sh; do
      [[ -f "$f" ]] || continue
      awk '/echo "ERROR:/ && !/\/etc\/os-release|\$base/ {bad = 1} END{exit bad}' "$f"
      if grep -q -E 'claude-code-linux|codex-linux-|node-(glibc|musl)' "$f" || grep -q 'ghcr.io/anomalyco/opencode' "$f"; then
        run grep -c 'echo "ERROR: the layer of the' "$f"
        assert_success
        ((output >= 1))
      fi
    done
  done
  assert_file_matches "$ROOT/plugins/opencode/image/Dockerfile" 'no binary for this base'
}

@test "sandbox-image: A layer builds on every base (An image of one architecture): the image run fails on an image pinned by digest that has no linux/arm64, before any build" {
  local ref
  # shellcheck source=../integration/image/test_helper.bash  # the helper of the image suite
  source "$ROOT/integration/image/test_helper.bash"
  export DRIVER=docker # the mock answers under this name, whatever the machine runs
  # Every pinned image has linux/arm64.
  run arm64_refs
  assert_success
  refute_output --partial 'has no linux/arm64'
  assert_file_matches "$MOCK_LOG" '^docker buildx imagetools inspect --raw docker/dockerfile:1@sha256:[0-9a-f]{64}$'
  ref="$(sed -nE 's/^COPY --from=([^[:space:]]+) .*/\1/p' "$ROOT/plugins/opencode/image/Dockerfile")"
  assert_matches "$ref" '^ghcr\.io/[^[:space:]]+@sha256:[0-9a-f]{64}$'
  export MOCK_DOCKER_NO_ARM64="${ref##*@}"
  forget_calls
  run arm64_refs
  assert_failure
  assert_output --partial "ERROR: $ref has no linux/arm64"
  run builds
  assert_failure
}

@test "sandbox-image: The fixed lists of MCP servers (A helper bats loads): its tables are global" {
  # shellcheck source=../integration/image/test_helper.bash  # the helper of the image suite
  source "$ROOT/integration/image/test_helper.bash"
  [[ "$(rows)" == $'claude\ncodex\nopencode' ]] ||
    fail "a table of the helper is local to the function that loaded it"
}

@test "sandbox-image: The image is checked before it is used (The check of a conf): a check_image line whose command doesn't run removes the tag, creates no sandbox, and the next start builds again" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  rm -- "$OSHBX_TEST_SBOX/$(sb_name "$d")"
  mkdir -p -- "$OSHBX_CFG/plugins/mine"
  printf 'description A layer with a check\ncheck_image mine-tool\n' | write_conf mine
  plugins_on mine
  with_layer plugin mine
  export MOCK_IMAGE_VERIFY_FAIL=mine-tool
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial 'mine-tool --version does not run in oshbx-sandbox, with no network'
  checked_image git mine-tool
  assert_file_not_exists "$OSHBX_TEST_SBOX/images/oshbx-sandbox"
  assert_file_contains "$MOCK_LOG" '^docker image rm oshbx-sandbox$'
  assert_not_called 'openshell sandbox create'
  unset MOCK_IMAGE_VERIFY_FAIL
  forget_calls
  run oshbx "$d" rebuild
  assert_success
  assert_output --partial '==> image build: oshbx-sandbox'
  assert_file_exists "$OSHBX_TEST_SBOX/$(sb_name "$d")"
}

@test "sandbox-image: The instructions file (A line changed): a plugin that is on gains an instruct line, and the next session builds a new image and replaces the sandbox" {
  local d="$BATS_TEST_TMPDIR/proj" f="$OSHBX_CFG/plugins/mine/plugin.conf"
  ready proj
  harness_binary a 'true'
  with_layer plugin a
  mkdir -p -- "$OSHBX_CFG/plugins/mine"
  printf 'description A layer with a line\ninstruct Keep notes under /sandbox/notes.\n' | write_conf mine
  plugins_on mine
  with_layer plugin mine
  run oshbx "$d"
  assert_success
  assert_file_contains "$MOCK_LOG" '^docker build instructions: ## mine$'
  printf 'instruct Ask in #dev before you change a build file\n' >>"$f"
  trust mine
  forget_calls
  run oshbx "$d"
  assert_success
  assert_output --partial "==> sandbox layout, image, mount or policy changed: replacing $(sb_name "$d")"
  assert_file_contains "$MOCK_LOG" '^docker build instructions: Ask in #dev before you change a build file$'
  assert_not_called 'WARNING'
}

@test "sandbox-image: The instructions file (Without a harness layer): the harness on brings no image/, so no file is written and no build fails" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  harness_binary a 'true'
  mkdir -p -- "$OSHBX_CFG/plugins/mine"
  printf 'description A layer with a line\ninstruct Keep notes under /sandbox/notes.\n' | write_conf mine
  plugins_on mine
  with_layer plugin mine
  run oshbx "$d"
  assert_success
  assert_line "==> image build: layer mine"
  assert_output --partial 'WARNING: the instruct lines of mine reach no agent: no harness that is on brings an image/ directory, so no layer is built.'
  assert_output --partial "put them into the file of a on the host instead (the instructions file of a), or end them with a drop-in of each plugin that holds the lines, with instruct alone (mine.d/10-no-instruct.conf)"
  run grep -c 'docker build instructions' "$MOCK_LOG"
  assert_failure
}

@test "sandbox-image: The instructions file (Lines that reach no agent): with from=, a line reaches no agent, oshbx warns once naming the way out, and the session starts" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  harness_binary a 'true'
  use_bundled plugin docker-mcp
  use_bundled plugin pass
  MOCK_PROFILES=import oshbx "$BATS_TEST_TMPDIR" setup
  printf 'from=ghcr.io/example/sandbox:latest\nplugins=a docker docker-mcp pass\n' >"$OSHBX_CFG/config"
  trust a
  run oshbx "$d"
  assert_success
  assert_output --partial 'WARNING: the instruct lines of docker-mcp reach no agent: from=ghcr.io/example/sandbox:latest skips the image chain.'
  assert_output --partial "put them into the file of a on the host instead (the instructions file of a), or end them with a drop-in of each plugin that holds the lines, with instruct alone (docker-mcp.d/10-no-instruct.conf)"
  assert_equal 1 "$(grep -c 'reach no agent' <<<"$output")"
  run grep -c 'docker build instructions' "$MOCK_LOG"
  assert_failure
}
