#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'
setup() { common_setup; }

with_layer() {
  mkdir -p -- "$OSHBX_CFG/$1s/$2/image"
  printf 'ARG BASE\nFROM ${BASE}\n' >"$OSHBX_CFG/$1s/$2/image/Dockerfile"
  : >"$OSHBX_CFG/$1s/$2/image/$2-marker"
}
second_base() {
  : >"$OSHBX_CFG/bases/alpine/alpine-marker"
  cp -R -- "$OSHBX_CFG/bases/alpine" "$OSHBX_CFG/bases/other"
  mv -- "$OSHBX_CFG/bases/other/alpine-marker" "$OSHBX_CFG/bases/other/other-marker"
}
four_stages() {
  ready proj
  rm -rf -- "$OSHBX_CFG/agents/a"
  stub_agent claude
  stub_agent opencode
  with_layer agent claude
  with_layer agent opencode
  write_plugin mise </dev/null
  write_plugin pass </dev/null
  with_layer plugin mise
  printf 'agent=claude\n' >"$OSHBX_CFG/config"
}
builds() { grep -E '^docker build -' "$MOCK_LOG"; }
tag_of() { sed -E 's/.* -t (\S+) \S+$/\1/' <<<"$1"; }
# Run the image-digests step script of hk.pkl on these Dockerfiles.
digest_check() {
  local script="$BATS_TEST_TMPDIR/image-digests"
  sed -n '/\["image-digests"\]/,/^  }$/p' "$ROOT/hk.pkl" | sed '1,/#"""/d; /"""#/,$d' | sed "s|{{files}}|$*|" >"$script"
  bash "$script"
}
built_once() {
  ready proj a
  with_layer agent a
  agent_binary a 'true'
  run oshbx "$1"
  assert_success
}

@test "sandbox-image: The chain (Agents then plugins): the chain is the base, claude, opencode, mise, and its result is oshbx-sandbox" {
  local d="$BATS_TEST_TMPDIR/proj"
  four_stages
  run oshbx "$d" rebuild
  assert_success
  run grep -E '^docker build context: .*-marker$' "$MOCK_LOG"
  assert_output "$(printf 'docker build context: claude-marker\ndocker build context: opencode-marker\ndocker build context: mise-marker')"
  run builds
  assert_equal 4 "${#lines[@]}"
  assert_matches "$(tag_of "${lines[0]}")" '^oshbx-base:[0-9a-f]{12}$'
  assert_equal oshbx-sandbox "$(tag_of "${lines[3]}")"
  assert_matches "${lines[3]}" ' --label oshbx.inputs=[0-9a-f]{12} -t oshbx-sandbox '
}

@test "sandbox-image: Form of a layer (The tag is passed on): each layer's build receives the tag of the stage before it as BASE" {
  local d="$BATS_TEST_TMPDIR/proj" base t1 t2
  four_stages
  run oshbx "$d" rebuild
  assert_success
  run builds
  base="$(tag_of "${lines[0]}")"
  t1="$(tag_of "${lines[1]}")"
  t2="$(tag_of "${lines[2]}")"
  assert_matches "${lines[0]}" "^docker build --no-cache -t $base \\S+$"
  assert_matches "${lines[1]}" "^docker build --no-cache --build-arg BASE=$base --build-arg BUILDKIT_DOCKERFILE_CHECK=skip=InvalidDefaultArgInFrom -t oshbx-tmp-[0-9]+-1 \\S+$"
  assert_matches "${lines[2]}" "^docker build --no-cache --build-arg BASE=$t1 --build-arg BUILDKIT_DOCKERFILE_CHECK=skip=InvalidDefaultArgInFrom -t oshbx-tmp-[0-9]+-2 \\S+$"
  assert_matches "${lines[3]}" "^docker build --no-cache --build-arg BASE=$t2 --build-arg BUILDKIT_DOCKERFILE_CHECK=skip=InvalidDefaultArgInFrom --label oshbx.inputs=[0-9a-f]{12} -t oshbx-sandbox \\S+$"
}

@test "sandbox-image: What a base holds (A new sandbox): the base alone gives bash, git, HOME=/sandbox and DO_NOT_TRACK=1, and git runs in it with no network" {
  local d="$BATS_TEST_TMPDIR/proj" base
  for base in "$ROOT"/bases/*/Dockerfile; do
    assert_file_contains "$base" 'bash'
    assert_file_contains "$base" 'git'
    assert_file_contains "$base" 'ca-certificates'
    assert_file_matches "$base" '(useradd|adduser).*--uid 1000.*--shell /bin/bash'
    assert_file_matches "$base" '^ENV HOME=/sandbox$'
    assert_file_matches "$base" '^ENV DO_NOT_TRACK=1$'
    assert_file_matches "$base" '^USER [0-9]+(:[0-9]+)?$'
    assert_file_matches "$base" '/sandbox/\.local/(share|state)'
  done
  ready proj
  run oshbx "$d" rebuild
  assert_success
  assert_file_contains "$MOCK_LOG" '^docker run --rm --network none oshbx-sandbox git --version$'
  run builds
  assert_equal 1 "${#lines[@]}"
  assert_matches "${lines[0]}" '^docker build --no-cache --label oshbx.inputs=[0-9a-f]{12} -t oshbx-sandbox \S+$'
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
  for dockerfile in "$ROOT"/bases/*/Dockerfile "$ROOT"/agents/*/image/Dockerfile "$ROOT"/plugins/*/image/Dockerfile; do
    dir="$(dirname "$dockerfile")"
    while IFS= read -r env; do
      assert_regex "$env" '^ENV \S+$'
      run sed -nE 's/^COPY (\S+) \/etc\/profile\.d\/\S+\.sh$/\1/p' "$dockerfile"
      assert_output --regexp '^\S+$'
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
  assert_file_contains "$MOCK_LOG" '^docker build context: alpine-marker$'
  assert_not_called 'docker build context: other-marker'
}

@test "sandbox-image: The base (Another base): when config holds the name of another base, the image is built on that one" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  second_base
  printf 'base=other\n' >"$OSHBX_CFG/config"
  run oshbx "$d" rebuild
  assert_success
  assert_file_contains "$MOCK_LOG" '^docker build context: other-marker$'
  assert_not_called 'docker build context: alpine-marker'
}

@test "sandbox-image: A base that is not there (A misspelt base): oshbx stops and names the bases that are there" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  second_base
  printf 'base=alpin\n' >"$OSHBX_CFG/config"
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial "the base alpin is not in $OSHBX_CFG/bases or $ROOT/bases: the bases there are alpine other."
  assert_output --partial "base= in $OSHBX_CFG/config"
  assert_not_called '^docker build --'
  assert_not_called 'openshell sandbox delete'
}

@test "sandbox-image: Pinned by digest (The lint checks it): a Dockerfile that names an image without a digest fails the lint, and none that oshbx ships does" {
  local bad="$BATS_TEST_TMPDIR/Dockerfile" files=()
  printf 'ARG BASE\nFROM ${BASE}\nCOPY --from=ghcr.io/jdx/mise:latest /mise /usr/local/bin/\n' >"$bad"
  run digest_check "$bad"
  assert_failure
  assert_output --partial "$bad:3: names an image without a digest: ghcr.io/jdx/mise:latest"
  printf 'FROM alpine:3.25.0@sha256:%s AS stage\nCOPY --from=stage /a /b\nCOPY --from=${BASE} /c /d\n' \
    "$(printf '0%.0s' {1..64})" >"$bad"
  run digest_check "$bad"
  assert_success
  assert_output ''
  mapfile -t files < <(find "$ROOT/bases" "$ROOT/agents" "$ROOT/plugins" -name Dockerfile 2>/dev/null | LC_ALL=C sort)
  run digest_check "${files[@]}"
  assert_success
  assert_output ''
}

@test "sandbox-image: The inputs of an image (The label): oshbx-sandbox carries oshbx.inputs with a hash of what the chain was built from" {
  local d="$BATS_TEST_TMPDIR/proj" label other
  ready proj
  with_layer agent a
  run oshbx "$d" rebuild
  assert_success
  label="$(sed -n 1p "$OSHBX_TEST_SBOX/images/oshbx-sandbox")"
  assert_matches "$label" '^[0-9a-f]{12}$'
  assert_file_matches "$MOCK_LOG" "^docker build --no-cache --build-arg BASE=oshbx-base:[0-9a-f]{12} --build-arg BUILDKIT_DOCKERFILE_CHECK=skip=InvalidDefaultArgInFrom --label oshbx.inputs=$label -t oshbx-sandbox "
  run oshbx "$d" rebuild
  assert_equal "$label" "$(sed -n 1p "$OSHBX_TEST_SBOX/images/oshbx-sandbox")"
  printf 'x' >>"$OSHBX_CFG/agents/a/image/a-marker"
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
  printf 'x' >>"$OSHBX_CFG/agents/a/image/a-marker"
  edited "$d"
  forget_calls
  run oshbx "$d"
  assert_success
  assert_output --partial '==> image build: oshbx-sandbox'
  assert_output --partial "==> sandbox layout, image, mount or policy changed: replacing $(sb_name "$d")"
  pulled_before_replaced "$d"
  assert_file_contains "$d/a" agent
}

@test "sandbox-image: Built again when the inputs change (An agent turned on): the hash changes, the image is built again, and the sandbox is replaced at its next start" {
  local d="$BATS_TEST_TMPDIR/proj"
  built_once "$d"
  stub_agent b
  with_layer agent b
  printf 'agent=a\n' >"$OSHBX_CFG/config"
  edited "$d"
  forget_calls
  run oshbx "$d"
  assert_success
  assert_output --partial '==> image build: layer b'
  assert_output --partial '==> image build: layer a'
  assert_output --partial "replacing $(sb_name "$d")"
  assert_file_contains "$MOCK_LOG" '^docker build context: b-marker$'
  pulled_before_replaced "$d"
}

@test "sandbox-image: The base is built by its own hash (An unchanged base): the chain is built twice, and the base once" {
  local d="$BATS_TEST_TMPDIR/proj" base
  built_once "$d"
  base="$(tag_of "$(builds | head -n 1)")"
  assert_matches "$base" '^oshbx-base:[0-9a-f]{12}$'
  printf 'x' >>"$OSHBX_CFG/agents/a/image/a-marker"
  forget_calls
  run oshbx "$d"
  assert_success
  run builds
  assert_equal 1 "${#lines[@]}"
  assert_matches "${lines[0]}" "^docker build --build-arg BASE=$base --build-arg BUILDKIT_DOCKERFILE_CHECK=skip=InvalidDefaultArgInFrom --label oshbx.inputs=[0-9a-f]{12} -t oshbx-sandbox "
  printf 'x' >>"$OSHBX_CFG/bases/alpine/Dockerfile"
  forget_calls
  run oshbx "$d"
  assert_success
  run builds
  assert_equal 2 "${#lines[@]}"
  assert_matches "${lines[0]}" '^docker build -t oshbx-base:[0-9a-f]{12} '
  [[ "$(tag_of "${lines[0]}")" != "$base" ]]
}

@test "sandbox-image: Temporary tags are removed (After the build): no tag remains but the base's and oshbx-sandbox" {
  local d="$BATS_TEST_TMPDIR/proj" base
  built_once "$d"
  base="$(tag_of "$(builds | head -n 1)")"
  write_plugin mine </dev/null
  with_layer plugin mine
  forget_calls
  run oshbx "$d"
  assert_success
  run builds
  assert_equal 2 "${#lines[@]}"
  assert_matches "$base" '^oshbx-base:[0-9a-f]{12}$'
  run grep -E '^docker image rm oshbx-tmp-' "$MOCK_LOG"
  assert_output --regexp '^docker image rm oshbx-tmp-[0-9]+-1$'
  run bash -c 'cd -- "$1" && find . -mindepth 1 -maxdepth 1 \! -name .n | sed "s|^\\./||" | LC_ALL=C sort' \
    _ "$OSHBX_TEST_SBOX/images"
  assert_equal "oshbx-base:${base#oshbx-base:}
oshbx-sandbox" "$output"
}

@test "sandbox-image: Superseded images are removed (After a build): the previous final image goes when the command ends, the base's tag stays, and nothing is printed about it" {
  local d="$BATS_TEST_TMPDIR/proj" images="$OSHBX_TEST_SBOX/images" base
  built_once "$d"
  base="$(tag_of "$(builds | head -n 1)")"
  write_plugin mine </dev/null
  with_layer plugin mine
  forget_calls
  run oshbx "$d"
  assert_success
  refute_output --partial 'pruned'
  assert_file_not_exists "$images/dangling/sha256:2"
  assert_file_contains "$MOCK_LOG" '^docker image rm sha256:2$'
  assert_file_exists "$images/$base"
}

@test "sandbox-image: Superseded images are removed (The base changed): the tag of the former base goes when the command ends" {
  local d="$BATS_TEST_TMPDIR/proj" images="$OSHBX_TEST_SBOX/images" base
  built_once "$d"
  write_plugin mine </dev/null
  with_layer plugin mine
  run oshbx "$d"
  assert_success
  base="$(tag_of "$(builds | head -n 1)")"
  assert_file_exists "$images/$base"
  printf 'x' >>"$OSHBX_CFG/bases/alpine/Dockerfile"
  forget_calls
  run oshbx "$d"
  assert_success
  refute_output --partial 'pruned'
  assert_file_not_exists "$images/$base"
  assert_file_contains "$MOCK_LOG" "^docker image rm $base\$"
  assert_file_exists "$images/$(tag_of "$(builds | head -n 1)")"
}

@test "sandbox-image: Superseded images are removed (oshbx prune): the tag of a former base and the final image of a former chain go, and oshbx names each" {
  local d="$BATS_TEST_TMPDIR/proj" images="$OSHBX_TEST_SBOX/images" base
  built_once "$d"
  base="$(tag_of "$(builds | head -n 1)")"
  : >"$images/oshbx-base:000000000000"
  mkdir -p -- "$images/dangling"
  printf 'abc\nsha256:7\n' >"$images/dangling/sha256:7"
  export MOCK_SANDBOX_LIST='{"sandboxes":[]}'
  forget_calls
  run oshbx "$BATS_TEST_TMPDIR" prune
  assert_success
  assert_output --partial '==> pruned image: oshbx-base:000000000000'
  assert_output --partial '==> pruned image: sha256:7'
  refute_output --partial 'nothing to prune'
  assert_file_not_exists "$images/oshbx-base:000000000000"
  assert_file_not_exists "$images/dangling"
  assert_file_exists "$images/$base"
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
  assert_file_exists "$images/dangling/sha256:2"
  unset MOCK_IMAGE_RM_FAIL
  export MOCK_SANDBOX_LIST='{"sandboxes":[]}'
  forget_calls
  run oshbx "$BATS_TEST_TMPDIR" prune
  assert_success
  assert_output --partial '==> pruned image: sha256:2'
  assert_file_not_exists "$images/dangling"
}

@test "sandbox-image: No image is removed with a prebuilt source (A prebuilt source): oshbx prune removes no image while config holds from= or template=" {
  local images="$OSHBX_TEST_SBOX/images" source
  ready proj
  mkdir -p -- "$images/dangling"
  : >"$images/oshbx-base:000000000000"
  printf 'abc\nsha256:7\n' >"$images/dangling/sha256:7"
  export MOCK_SANDBOX_LIST='{"sandboxes":[]}'
  for source in 'from=ghcr.io/example/sandbox:latest' 'template=my-tmpl'; do
    printf '%s\n' "$source" >"$OSHBX_CFG/config"
    forget_calls
    run oshbx "$BATS_TEST_TMPDIR" prune
    assert_success
    assert_output '==> nothing to prune'
    assert_not_called '^docker image ls'
    assert_not_called '^docker image rm'
    assert_file_exists "$images/oshbx-base:000000000000"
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
  assert_file_contains "$MOCK_LOG" '^docker build context: mine-marker$'
  assert_not_called 'docker build context: gone'
  printf 'x\n' >"$image"
  ln -s "$image" "$OSHBX_CFG/plugins/mine/image/linked"
  run oshbx "$d" rebuild
  assert_success
  assert_file_contains "$MOCK_LOG" '^docker build context: linked$'
}

@test "sandbox-image: Rebuild (No cache): every build is made with --no-cache, the sandbox is created, and no agent command runs" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  write_plugin mine </dev/null
  with_layer agent a
  with_layer plugin mine
  rm -- "$OSHBX_TEST_SBOX/$(sb_name "$d")"
  run oshbx "$d" rebuild
  assert_success
  run builds
  assert_equal 3 "${#lines[@]}"
  run grep -c -v -- '--no-cache' <<<"$(builds)"
  assert_output 0
  assert_file_contains "$MOCK_LOG" "^openshell sandbox create .* --name $(sb_name "$d") "
  assert_not_called 'openshell sandbox exec .* -- a$'
  agent_binary a 'true'
  forget_calls
  printf 'x' >>"$OSHBX_CFG/agents/a/image/a-marker"
  run oshbx "$d"
  assert_success
  assert_not_called '^docker build --no-cache'
}

@test "sandbox-image: The image is checked before it is used (A tool does not run): the tag is removed, no sandbox is created, and the next start builds the image again" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  rm -- "$OSHBX_TEST_SBOX/$(sb_name "$d")"
  cat >>"$OSHBX_CFG/agents/a/plugin.sh" <<'PLUGIN'
a_image_built() { docker run --rm --network none "$IMAGE" a --version; }
PLUGIN
  export MOCK_IMAGE_VERIFY_FAIL=a
  run oshbx "$d" rebuild
  assert_failure
  assert_file_contains "$MOCK_LOG" '^docker run --rm --network none oshbx-sandbox git --version$'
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
  skip_if_int_ignored
  ready proj
  agent_binary a 'true'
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

@test "sandbox-image: The user of the image (A name): oshbx stops and names the remedy" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  rm -- "$OSHBX_TEST_SBOX/$(sb_name "$d")"
  export MOCK_IMAGE_USER=opencode
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial "the user of the image oshbx-sandbox is 'opencode', not a number. Set USER to a number in the base or in the last layer, then run 'oshbx rebuild $d'"
  assert_not_called 'openshell sandbox create'
}

@test "sandbox-image: The user of the image (A number): oshbx goes on, and uses it as the owner of the volumes it creates" {
  local d="$BATS_TEST_TMPDIR/proj" name
  ready proj
  write_plugin mine <<'PLUGIN'
oshbx_persist /sandbox/data data
PLUGIN
  rm -- "$OSHBX_TEST_SBOX/$(sb_name "$d")"
  name="$(sb_name "$d")"
  run oshbx "$d" rebuild
  assert_success
  assert_file_exists "$OSHBX_TEST_SBOX/$name"
  assert_file_contains "$MOCK_LOG" "^docker run --rm --user 0:0 --cap-drop ALL --cap-add CHOWN --network none --read-only --security-opt no-new-privileges:true --entrypoint /bin/chown -v $name-data:/v oshbx-sandbox 1000:1000 /v$"
  rm -- "$OSHBX_TEST_SBOX/$name" "$OSHBX_TEST_SBOX/volumes/$name-data"
  export MOCK_IMAGE_USER=1001:1002
  forget_calls
  run oshbx "$d" rebuild
  assert_success
  assert_file_contains "$MOCK_LOG" " --entrypoint /bin/chown -v $name-data:/v oshbx-sandbox 1001:1002 /v$"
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
    run oshbx "$d" rebuild
    assert_failure
    assert_output --partial "cannot read the files of the stage layer/mine in $layer: make them readable, or take the layer off"
    assert_not_called '^docker build --'
  fi
}

@test "sandbox-image: An image that does not build (The build fails): oshbx stops with what Docker printed, and no sandbox is created" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj
  write_plugin mine </dev/null
  with_layer agent a
  with_layer plugin mine
  rm -- "$OSHBX_TEST_SBOX/$(sb_name "$d")"
  export MOCK_DOCKER_BUILD_FAIL=mine-marker
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial 'mock docker: the build of oshbx-sandbox fails'
  assert_output --partial 'the layer mine does not build: Docker said so above. oshbx stops before it creates a sandbox'
  assert_not_called 'openshell sandbox create'
  assert_file_matches "$MOCK_LOG" '^docker image rm oshbx-tmp-[0-9]+-1$'
  export MOCK_DOCKER_BUILD_FAIL=Dockerfile
  forget_calls
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial 'the base alpine does not build: Docker said so above. oshbx stops before it creates a sandbox'
  assert_not_called 'openshell sandbox create'
}

@test "sandbox-image: A layer adds one thing (The configuration of an agent): every bundled agent keeps its configuration under /etc, which the build writes for root" {
  local dir
  for dir in "$ROOT"/agents/*/image; do
    run grep -E '^COPY [^#]* /etc/[a-z-]+/?$' "$dir/Dockerfile"
    assert_success
    refute_output --partial -- '--chown'
    run tail -n 1 "$dir/Dockerfile"
    assert_output 'USER 1000'
  done
  assert_file_matches "$ROOT/tests/image.sh" '/etc/opencode /etc/claude-code'
}

@test "sandbox-image: A layer builds on every base (A binary for one libc): a layer that brings a binary for one libc fails its build naming the base" {
  local dir
  for dir in "$ROOT"/agents/*/image "$ROOT"/plugins/*/image; do
    awk '/echo "ERROR:/{if (!/\/etc\/os-release/) bad = 1} END{exit bad}' "$dir/Dockerfile"
    if grep -q -E 'claude-(glibc|musl)|node-(glibc|musl)' "$dir/Dockerfile" ||
      grep -q 'ghcr.io/anomalyco/opencode' "$dir/Dockerfile"; then
      run grep -c 'echo "ERROR: the layer of the' "$dir/Dockerfile"
      assert_success
      ((output >= 1))
    fi
  done
  assert_file_matches "$ROOT/agents/opencode/image/Dockerfile" 'no binary for this base'
}
