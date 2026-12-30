#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'
setup() { common_setup; }

@test "portability: What a sandbox needs (A sandbox without tar): a session that ends where the sandbox has no working tar saves nothing, names tar and the two ways out, and the last copy stays" {
  local d="$BATS_TEST_TMPDIR/proj" archive
  ready proj a
  printf 'persist /sandbox/.local/share/mine\n' | conf_plugin mine
  archive="$(archive_of proj)"
  # shellcheck disable=SC2016  # a literal in single quotes
  harness_binary a 'echo changed >"$OSHBX_TEST_ROOT/.local/share/mine/notes"'
  oshbx "$d" push
  saved_state proj
  # A sandbox made anew gets the saved copy, which the session then changes.
  rm -- "$OSHBX_TEST_SBOX/$(sb_name "$d")"
  tar_fails_pack
  forget_calls
  run oshbx "$d"
  assert_success
  assert_file_contains "$OSHBX_TEST_ROOT/.local/share/mine/notes" 'changed'
  assert_output --partial 'WARNING: what proj'
  assert_output --partial 'is not saved (the sandbox has no working tar: add it to the image of the sandbox, or end what the plugin mine keeps with a drop-in holding persist alone (mine.d/10-no-persist.conf)): the last copy stays'
  assert_output --partial "Run 'oshbx pull $d' to try again, 'oshbx discard $d' to give up what changed since the last copy, or 'oshbx discard --state $d' to drop every saved directory of that sandbox too"
  assert_equal 'a session' "$(saved "$archive" notes)"
}

@test "portability: What a sandbox needs (A sandbox without zstd): a session that ends where the sandbox has no zstd saves nothing, names zstd and the two ways out, and the last copy stays" {
  local d="$BATS_TEST_TMPDIR/proj" archive
  ready proj a
  printf 'persist /sandbox/.local/share/mine\n' | conf_plugin mine
  archive="$(archive_of proj)"
  # shellcheck disable=SC2016  # a literal in single quotes
  harness_binary a 'mkdir -p "$OSHBX_TEST_ROOT/.local/share/mine"; echo "a session" >"$OSHBX_TEST_ROOT/.local/share/mine/notes"'
  oshbx "$d" push
  run oshbx "$d"
  assert_success
  zstd_fails_pack
  # The next session changes what the plugin keeps, and its save needs zstd.
  # shellcheck disable=SC2016  # a literal in single quotes
  harness_binary a 'echo changed >"$OSHBX_TEST_ROOT/.local/share/mine/notes"'
  forget_calls
  run oshbx "$d"
  assert_success
  assert_file_contains "$OSHBX_TEST_ROOT/.local/share/mine/notes" 'changed'
  assert_output --partial 'WARNING: what proj'
  assert_output --partial 'is not saved (the sandbox has no working zstd: add it to the image of the sandbox, or end what the plugin mine keeps with a drop-in holding persist alone (mine.d/10-no-persist.conf)): the last copy stays'
  assert_output --partial "Run 'oshbx pull $d' to try again, 'oshbx discard $d' to give up what changed since the last copy, or 'oshbx discard --state $d' to drop every saved directory of that sandbox too"
  assert_equal 'a session' "$(saved "$archive" notes)"
}

@test "portability: The host side runs on macOS (A wc that pads its counts): a pull saves what a plugin persists, and an emptied directory is seen as empty" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a
  printf 'persist /sandbox/.local/share/mine\n' | conf_plugin mine
  oshbx "$d" push
  wc_pads
  mkdir -p -- "$OSHBX_TEST_ROOT/.local/share/mine"
  echo 'a session' >"$OSHBX_TEST_ROOT/.local/share/mine/notes"
  run oshbx "$d" pull
  assert_success
  assert_equal 'a session' "$(saved "$(archive_of proj)" notes)"
  rm -- "$OSHBX_TEST_ROOT/.local/share/mine/notes"
  run oshbx "$d" pull
  assert_success
  assert_line "WARNING: $(sb_name "$d"):/sandbox/.local/share/mine is empty, so its saved copy stays as it is"
}
