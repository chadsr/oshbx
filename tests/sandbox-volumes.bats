#!/usr/bin/env bash
# shellcheck shell=bats
load 'test_helper'
setup() { common_setup; }

no_sandbox() {
  ready "$1"
  rm -- "$OSHBX_TEST_SBOX/$(sb_name "$BATS_TEST_TMPDIR/$1")"
}
# The directory the plugin mine keeps, where the mock keeps the files of the sandbox.
mine() { echo "$OSHBX_TEST_ROOT/.local/share/mine"; }
# The archive of that directory on the machine, for the project $1.
archive_of() { echo "$OSHBX_STATE_DIR/$(sb_name "$BATS_TEST_TMPDIR/$1").state/sandbox/.local/share/mine.tzst"; }
# The content, and the mode, of member $2 of the archive $1, whose members are under the directory it keeps.
saved() {
  local base=${1##*/}
  tar -xOf "$1" "${base%%.*}/$2"
}
saved_mode() {
  local base=${1##*/}
  tar -tvf "$1" | awk -v m="${base%%.*}/$2" '$NF == m || $NF == m "/" {print; exit}' | cut -c2-10
}
# The plugin mine keeps one directory of the sandbox.
persist_mine() { printf 'persist /sandbox/.local/share/mine\n' | conf_plugin mine; }
# A session of proj that writes a note into the directory mine keeps.
persisted_session() {
  ready proj a
  persist_mine
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary a 'mkdir -p "$OSHBX_TEST_ROOT/.local/share/mine"; echo "a session" >"$OSHBX_TEST_ROOT/.local/share/mine/notes"'
  oshbx "$BATS_TEST_TMPDIR/proj" push
  run oshbx "$BATS_TEST_TMPDIR/proj"
}
# The plugin mise, which caches the tools a session installs. Its sandbox reports x86_64 on the libc of the machine.
installs() { echo "$OSHBX_TEST_ROOT/.local/share/mise/installs"; }
cache_of() { echo "$OSHBX_STATE_DIR/$(sb_name "$BATS_TEST_TMPDIR/$1")".state/sandbox/.local/share/mise/installs.*.tzst; }
cache_session() {
  ready proj a
  export MOCK_PLATFORM=x86_64
  printf 'cache /sandbox/.local/share/mise/installs\n' | conf_plugin mise
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary a 'mkdir -p "$OSHBX_TEST_ROOT/.local/share/mise/installs/node"; echo node >"$OSHBX_TEST_ROOT/.local/share/mise/installs/node/bin"'
  oshbx "$BATS_TEST_TMPDIR/proj" push
  run oshbx "$BATS_TEST_TMPDIR/proj"
}
# A tar for the sandbox that leaves the file $1 out when it extracts an archive oshbx uploaded.
tar_drops() {
  local bin="$BATS_TEST_TMPDIR/bin" real
  mkdir -p -- "$bin"
  real="$(command -v tar)"
  # shellcheck disable=SC2016  # the stub runs this
  printf '#!/usr/bin/env bash\n"%s" "$@" || exit\n[[ "$3" != -xf ]] || rm -f -- "$2/mine/%s"\n' "$real" "$1" >"$bin/tar"
  chmod +x "$bin/tar"
  export PATH="$bin:$PATH"
}

@test "sandbox-volumes: A cache (The tools of a repository): a replacement sandbox on the same platform starts with the tools a session installed" {
  local d="$BATS_TEST_TMPDIR/proj"
  cache_session
  assert_success
  assert_file_exists "$(cache_of proj)"
  assert_equal node "$(saved "$(cache_of proj)" node/bin)"
  rm -- "$OSHBX_TEST_ROOT/.oshbx-layout"
  forget_calls
  run oshbx "$d" rebuild
  assert_success
  assert_file_contains "$(installs)/node/bin" node
  assert_not_called 'oshbx pack'
}

@test "sandbox-volumes: A cache (Another platform): an archive saved on another platform restores nothing, and nothing is said" {
  local d="$BATS_TEST_TMPDIR/proj"
  cache_session
  assert_success
  # A sandbox of another architecture, with nothing left of the one before.
  rm -- "$OSHBX_TEST_SBOX/$(sb_name "$d")"
  rm -rf -- "$(installs)"
  export MOCK_PLATFORM=aarch64
  run oshbx "$d" rebuild
  assert_success
  assert_not_exists "$(installs)/node"
  refute_output --partial 'WARNING'
  refute_output --partial 'saved'
}

@test "sandbox-volumes: A cache (Both): a conf that persists and caches one directory stops oshbx, which prints the two lines" {
  local d="$BATS_TEST_TMPDIR/proj"
  no_sandbox proj
  printf 'persist /sandbox/.local/share/mine\ncache /sandbox/.local/share/mine\n' | conf_plugin mine
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial "the plugin mine keeps /sandbox/.local/share/mine as persisted and as cached: plugins/mine/plugin.conf: persist /sandbox/.local/share/mine plugins/mine/plugin.conf: cache /sandbox/.local/share/mine"
}

@test "sandbox-volumes: A save only when something changed (Nothing changed): a session that changes nothing streams nothing out of the sandbox and prints nothing" {
  local d="$BATS_TEST_TMPDIR/proj"
  persisted_session
  assert_success
  forget_calls
  run oshbx "$d"
  assert_success
  assert_not_called 'oshbx pack'
  refute_output --partial 'saved'
}

@test "sandbox-volumes: A save only when something changed (The directory in a warning): the warning of a save that fails names oshbx pull with the directory of the repository" {
  local d="$BATS_TEST_TMPDIR/proj"
  persisted_session
  assert_success
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary a 'echo later >"$OSHBX_TEST_ROOT/.local/share/mine/notes"'
  export MOCK_EXEC_FAIL=pack
  run oshbx "$d"
  assert_success
  assert_output --partial "Run 'oshbx pull $d' to try again, 'oshbx discard $d' to give up what changed since the last copy,"
}

@test "sandbox-volumes: A save only when something changed (A file written): a file the agent writes makes oshbx save the directory at the end of the last session" {
  local d="$BATS_TEST_TMPDIR/proj"
  persisted_session
  assert_success
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary a 'echo later >"$OSHBX_TEST_ROOT/.local/share/mine/notes"'
  forget_calls
  run oshbx "$d"
  assert_success
  assert_file_matches "$MOCK_LOG" '^openshell sandbox exec --no-login-shell \S+ -- sh -c <text> oshbx pack /sandbox/\.local/share/mine$'
  assert_equal later "$(saved "$(archive_of proj)" notes)"
}

@test "sandbox-volumes: A save only when something changed (A link recreated): a link removed and made again with the same target saves nothing" {
  local d="$BATS_TEST_TMPDIR/proj" m
  ready proj a
  persist_mine
  m="$(mine)"
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary a 'mkdir -p "$OSHBX_TEST_ROOT/.local/share/mine"; ln -s /etc/passwd "$OSHBX_TEST_ROOT/.local/share/mine/link"; echo x >"$OSHBX_TEST_ROOT/.local/share/mine/notes"'
  oshbx "$d" push
  run oshbx "$d"
  assert_success
  [[ -L "$m/link" ]] || fail "the link is not in the sandbox"
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary a 'rm "$OSHBX_TEST_ROOT/.local/share/mine/link"; ln -s /etc/passwd "$OSHBX_TEST_ROOT/.local/share/mine/link"'
  forget_calls
  run oshbx "$d"
  assert_success
  assert_not_called 'oshbx pack'
}

@test "sandbox-volumes: A save only when something changed (A file rewritten with the same size): other content of the same size makes the hash differ, and oshbx saves" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a
  persist_mine
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary a 'mkdir -p "$OSHBX_TEST_ROOT/.local/share/mine/dir"; echo one >"$OSHBX_TEST_ROOT/.local/share/mine/dir/a"; echo two >"$OSHBX_TEST_ROOT/.local/share/mine/dir/b"; echo aaaa >"$OSHBX_TEST_ROOT/.local/share/mine/notes"'
  oshbx "$d" push
  oshbx "$d"
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary a 'echo bbbb >"$OSHBX_TEST_ROOT/.local/share/mine/notes"'
  forget_calls
  run oshbx "$d"
  assert_success
  assert_file_matches "$MOCK_LOG" '^openshell sandbox exec --no-login-shell \S+ -- sh -c <text> oshbx pack /sandbox/\.local/share/mine$'
  assert_equal bbbb "$(saved "$(archive_of proj)" notes)"
  # A directory made again, with its files in another order, hashes the same.
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary a 'cd "$OSHBX_TEST_ROOT/.local/share/mine" && rm -r dir && mkdir dir && echo two >dir/b && echo one >dir/a'
  forget_calls
  run oshbx "$d"
  assert_success
  assert_not_called 'oshbx pack'
}

@test "sandbox-volumes: A persisted directory is saved on the machine (The sessions and the history): both directories of a plugin that starts sessions are saved under <sandbox>.state, each at its path of the sandbox" {
  local d="$BATS_TEST_TMPDIR/proj" name state
  ready proj a
  printf 'harness a\npersist /sandbox/.local/share/opencode\npersist /sandbox/.local/state/opencode\n' | write_conf a
  trust a
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary a 'mkdir -p "$OSHBX_TEST_ROOT/.local/share/opencode" "$OSHBX_TEST_ROOT/.local/state/opencode"
    echo "a session" >"$OSHBX_TEST_ROOT/.local/share/opencode/session"
    echo "the history" >"$OSHBX_TEST_ROOT/.local/state/opencode/history"'
  oshbx "$d" push
  run oshbx "$d"
  assert_success
  name="$(sb_name "$d")"
  state="$OSHBX_STATE_DIR/$name.state"
  assert_equal 'a session' "$(saved "$state/sandbox/.local/share/opencode.tzst" session)"
  assert_equal 'the history' "$(saved "$state/sandbox/.local/state/opencode.tzst" history)"
  assert_output --partial "saved $name:/sandbox/.local/share/opencode to $state/sandbox/.local/share/opencode.tzst ("
  assert_output --partial "saved $name:/sandbox/.local/state/opencode to $state/sandbox/.local/state/opencode.tzst ("
}

@test "sandbox-volumes: A persisted directory is saved on the machine (A replacement sandbox): what a plugin kept is back in the new sandbox, from its archive" {
  local d="$BATS_TEST_TMPDIR/proj" n
  persisted_session
  assert_success
  n="$(sb_name "$d")"
  assert_file_exists "$(archive_of proj)"
  rm -- "$OSHBX_TEST_ROOT/.oshbx-layout"
  forget_calls
  run oshbx "$d" rebuild
  assert_success
  assert_output --partial "replacing $n"
  assert_file_contains "$(mine)/notes" 'a session'
}

@test "sandbox-volumes: A persisted directory is saved on the machine (A plugin that persists): the directory is a plain directory of the sandbox, and the session goes on" {
  local d="$BATS_TEST_TMPDIR/proj" n notes="$OSHBX_TEST_ROOT/.local/share/mine/notes"
  no_sandbox proj
  persist_mine
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary a 'mkdir -p "$OSHBX_TEST_ROOT/.local/share/mine"; echo "a session" >"$OSHBX_TEST_ROOT/.local/share/mine/notes"'
  n="$(sb_name "$d")"
  run oshbx "$d"
  assert_success
  assert_file_contains "$notes" 'a session'
  assert_equal '' "$(mounts)"
  assert_not_called '^docker volume'
  assert_not_called 'openshell sandbox create .*--driver-config-json'
  assert_not_exists "$OSHBX_TEST_SBOX/volumes/$n-data"
}

@test "sandbox-volumes: A persisted directory is saved on the machine (Without a driver plugin): with from= and no driver plugin, the directory is saved and a replacement sandbox gets it back" {
  local d="$BATS_TEST_TMPDIR/proj" n notes="$OSHBX_TEST_ROOT/.local/share/mine/notes"
  ready proj a
  plugins_off docker
  printf 'from=ghcr.io/example/sandbox:latest\n' >>"$OSHBX_CFG/config"
  persist_mine
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary a 'mkdir -p "$OSHBX_TEST_ROOT/.local/share/mine"; echo "a session" >"$OSHBX_TEST_ROOT/.local/share/mine/notes"'
  oshbx "$d" push
  run oshbx "$d"
  assert_success
  n="$(sb_name "$d")"
  assert_file_exists "$(archive_of proj)"
  rm -- "$OSHBX_TEST_ROOT/.oshbx-layout"
  forget_calls
  run oshbx "$d" rebuild
  assert_success
  assert_output --partial "replacing $n"
  assert_file_contains "$notes" 'a session'
  assert_not_called '^docker '
}

@test "sandbox-volumes: A persisted directory is saved on the machine (A directory that isn't allowed): a directory outside /sandbox, and /sandbox itself, stop oshbx before anything runs" {
  local d="$BATS_TEST_TMPDIR/proj" line
  no_sandbox proj
  for line in 'persist /mnt/tools' 'persist /sandbox'; do
    printf '%s\n' "$line" | conf_plugin mine
    run oshbx "$d" rebuild
    assert_failure
    assert_output --partial "the plugin mine: $OSHBX_CFG/plugins/mine/plugin.conf: $line"
    assert_output --partial "run 'oshbx plugins disable mine' to turn it off"
  done
  assert_not_called 'openshell sandbox create'
}

@test "sandbox-volumes: A persisted directory is saved on the machine (A directory persisted twice): two plugins that keep one directory stop oshbx, which prints the two lines" {
  local d="$BATS_TEST_TMPDIR/proj"
  no_sandbox proj
  persist_mine
  printf 'persist /sandbox/.local/share/mine\n' | conf_plugin other
  run oshbx "$d" rebuild
  assert_failure
  assert_output --partial 'two plugins keep /sandbox/.local/share/mine: mine and other'
  assert_output --partial "plugins/mine/plugin.conf: persist /sandbox/.local/share/mine plugins/other/plugin.conf: persist /sandbox/.local/share/mine"
}

@test "sandbox-volumes: A persisted directory is saved on the machine (An archive of the former name): a .tgz of the directory is left alone, and a sandbox oshbx creates starts without the directory" {
  local d="$BATS_TEST_TMPDIR/proj" copy
  ready proj a
  persist_mine
  saved_state proj
  copy="$(archive_of proj)"
  mv -- "$copy" "${copy%.tzst}.tgz"
  no_sandbox proj
  run oshbx "$d" rebuild
  assert_success
  assert_not_exists "$OSHBX_TEST_ROOT/.local/share/mine"
  assert_file_exists "${copy%.tzst}.tgz"
}

@test "sandbox-volumes: A pull saves the state (The end of the last session): the pull of the tree comes first, and the save follows" {
  local d="$BATS_TEST_TMPDIR/proj"
  persisted_session
  assert_success
  assert_equal 'a session' "$(saved "$(archive_of proj)" notes)"
  run awk '/\.oshbx-sync-out /{p = 1} /oshbx pack \/sandbox\/\.local\/share\/mine/{exit !p}' "$MOCK_LOG"
  assert_success
}

@test "sandbox-volumes: A pull saves the state (Another session still runs): oshbx doesn't save while another session uses the sandbox" {
  local d="$BATS_TEST_TMPDIR/proj" n
  persisted_session
  assert_success
  n="$(sb_name "$d")"
  rm -rf -- "$OSHBX_STATE_DIR/$n.state"
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary a 'mkdir -p "$OSHBX_TEST_ROOT/.local/share/mine"; echo "later" >"$OSHBX_TEST_ROOT/.local/share/mine/notes"'
  exec 9>"$OSHBX_STATE_DIR/$n.claude.1.lock"
  flock 9
  run oshbx "$d"
  assert_success
  assert_output --partial "joining the session of claude on $n"
  assert_not_exists "$OSHBX_STATE_DIR/$n.state"
  run oshbx "$d" pull
  assert_success
  assert_not_exists "$OSHBX_STATE_DIR/$n.state"
  exec 9>&-
}

@test "sandbox-volumes: A pull saves the state (The pull before a push): the pull that runs before a push doesn't save" {
  local d="$BATS_TEST_TMPDIR/proj" n
  persisted_session
  assert_success
  n="$(sb_name "$d")"
  rm -rf -- "$OSHBX_STATE_DIR/$n.state"
  echo later >"$(mine)/notes"
  run oshbx "$d" push
  assert_success
  assert_not_exists "$OSHBX_STATE_DIR/$n.state"
}

@test "sandbox-volumes: A pull saves the state (The pull before a replacement): the directory is saved before oshbx deletes the sandbox" {
  local d="$BATS_TEST_TMPDIR/proj" n
  persisted_session
  assert_success
  n="$(sb_name "$d")"
  rm -rf -- "$OSHBX_STATE_DIR/$n.state"
  echo later >"$(mine)/notes"
  rm -- "$OSHBX_TEST_ROOT/.oshbx-layout"
  forget_calls
  run oshbx "$d" rebuild
  assert_success
  assert_output --partial "replacing $n"
  assert_equal later "$(saved "$(archive_of proj)" notes)"
  assert_file_contains "$(mine)/notes" later
  awk '/^openshell sandbox download/{p = 1} /^openshell sandbox delete/{exit !p}' "$MOCK_LOG"
  awk '/oshbx pack \/sandbox\/\.local\/share\/mine/{p = 1} /^openshell sandbox delete/{exit !p}' "$MOCK_LOG"
}

@test "sandbox-volumes: A pull saves the state (A pull by hand): oshbx pull saves each kept directory" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a
  persist_mine
  oshbx "$d" push
  mkdir -p -- "$(mine)"
  echo "a session" >"$(mine)/notes"
  run oshbx "$d" pull
  assert_success
  assert_equal 'a session' "$(saved "$(archive_of proj)" notes)"
}

@test "sandbox-volumes: A pull saves the state (The pull of the tree fails): the directory is saved all the same, and the failure is reported" {
  local d="$BATS_TEST_TMPDIR/proj" n
  ready proj a
  persist_mine
  oshbx "$d" push
  n="$(sb_name "$d")"
  mkdir -p -- "$(mine)"
  echo "a session" >"$(mine)/notes"
  export MOCK_EXEC_FAIL=snap
  run oshbx "$d" pull
  assert_failure
  assert_output --partial "ERROR: cannot read the changes in $n:/sandbox/proj (step: snap)"
  assert_equal 'a session' "$(saved "$(archive_of proj)" notes)"
}

@test "sandbox-volumes: Saved state is data (A link in the state): a sandbox that gets the directory back has the two links" {
  local d="$BATS_TEST_TMPDIR/proj" m copy
  persisted_session
  assert_success
  m="$(mine)"
  copy="$(archive_of proj)"
  mkdir -p -- "$m/inner"
  echo a file >"$m/file"
  ln -s /etc/passwd "$m/link"
  ln -s ../file "$m/inner/link2"
  run oshbx "$d" pull
  assert_success
  refute_output --partial 'WARNING'
  assert_equal 'a file' "$(saved "$copy" file)"
  rm -- "$OSHBX_TEST_ROOT/.oshbx-layout"
  run oshbx "$d" rebuild
  assert_success
  assert_equal /etc/passwd "$(readlink -- "$m/link")"
  assert_equal ../file "$(readlink -- "$m/inner/link2")"
  assert_file_contains "$m/inner/link2" 'a file'
}

@test "sandbox-volumes: Saved state is data (A socket): the archive doesn't contain the socket, and oshbx says it left one out" {
  local d="$BATS_TEST_TMPDIR/proj" m copy
  persisted_session
  assert_success
  m="$(mine)"
  copy="$(archive_of proj)"
  socket_file "$m/sock"
  echo a file >"$m/file"
  run oshbx "$d" pull
  assert_success
  assert_output --partial "saved $(sb_name "$d"):/sandbox/.local/share/mine to $copy ("
  assert_output --partial '1 socket left out'
  run tar -tf "$copy"
  assert_success
  refute_output --partial 'sock'
  rm -- "$OSHBX_TEST_ROOT/.oshbx-layout"
  run oshbx "$d" rebuild
  assert_success
  assert_file_contains "$m/notes" 'a session'
  assert_not_exists "$m/sock"
}

@test "sandbox-volumes: Saved state is data (Modes): the archive is 0600, and a sandbox that gets the directory back has the modes of the sandbox" {
  local d="$BATS_TEST_TMPDIR/proj" m copy
  ready proj a
  persist_mine
  m="$(mine)"
  # The sandbox has umask 077, and the tools change the modes of what they make.
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary a 'umask 077; mkdir -p "$OSHBX_TEST_ROOT/.local/share/mine/dir"; echo a file >"$OSHBX_TEST_ROOT/.local/share/mine/file"
    echo "#!/bin/sh" >"$OSHBX_TEST_ROOT/.local/share/mine/dir/run"; chmod 755 "$OSHBX_TEST_ROOT/.local/share/mine/file" "$OSHBX_TEST_ROOT/.local/share/mine/dir" "$OSHBX_TEST_ROOT/.local/share/mine/dir/run"'
  oshbx "$d" push
  run oshbx "$d"
  assert_success
  copy="$(archive_of proj)"
  assert_equal 600 "$(file_mode "$copy")"
  assert_equal rwxr-xr-x "$(saved_mode "$copy" file)"
  assert_equal rwxr-xr-x "$(saved_mode "$copy" dir)"
  rm -rf -- "$m"
  rm -- "$OSHBX_TEST_ROOT/.oshbx-layout"
  run oshbx "$d" rebuild
  assert_success
  assert_equal 755 "$(file_mode "$m/file")"
  assert_equal 755 "$(file_mode "$m/dir")"
  assert_equal 755 "$(file_mode "$m/dir/run")"
}

@test "sandbox-volumes: Saved state is data (An interrupted save): an archive half written is never the one oshbx restores, and the last whole one is still there" {
  local d="$BATS_TEST_TMPDIR/proj" copy
  persisted_session
  assert_success
  copy="$(archive_of proj)"
  # What a save leaves when oshbx is ended while it streams the directory.
  echo half >"$copy.new"
  rm -- "$OSHBX_TEST_ROOT/.oshbx-layout"
  run oshbx "$d" rebuild
  assert_success
  assert_file_contains "$(mine)/notes" 'a session'
  assert_equal 'a session' "$(saved "$copy" notes)"
  assert_not_exists "$copy.new"
  assert_not_exists "$copy.old"
}

@test "sandbox-volumes: Only a whole archive is saved (A stream that doesn't arrive whole): the host gets fewer bytes than the sandbox says it packed, the save fails as any save fails, and the last whole archive is still there" {
  local d="$BATS_TEST_TMPDIR/proj" n
  persisted_session
  assert_success
  n="$(sb_name "$d")"
  # The sandbox packs a whole archive, and the host receives the first bytes alone.
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary a 'echo later >"$OSHBX_TEST_ROOT/.local/share/mine/notes"'
  export MOCK_PACK_CUT=10
  run oshbx "$d"
  assert_success
  assert_line "WARNING: what $n holds at /sandbox/.local/share/mine is not saved: the last copy stays."
  assert_line "Run 'oshbx pull $d' to try again, 'oshbx discard $d' to give up what changed since the last copy, or 'oshbx discard --state $d' to drop every saved directory of that sandbox too"
  assert_equal 'a session' "$(saved "$(archive_of proj)" notes)"
  assert_not_exists "$(archive_of proj).new"
}

@test "sandbox-volumes: Only a whole archive is saved (An archive that lists fewer members than the directory contains): the sandbox sends no archive, the save fails as any save fails, and the last whole archive is still there" {
  local d="$BATS_TEST_TMPDIR/proj" n
  persisted_session
  assert_success
  n="$(sb_name "$d")"
  # A tar that ends early lists one member, where the directory contains two.
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary a 'echo later >"$OSHBX_TEST_ROOT/.local/share/mine/notes"'
  export MOCK_TAR_CUT=600
  run oshbx "$d"
  assert_success
  assert_output --partial "WARNING: what $n holds at /sandbox/.local/share/mine is not saved"
  assert_output --partial ': the last copy stays'
  assert_equal 'a session' "$(saved "$(archive_of proj)" notes)"
  assert_not_exists "$(archive_of proj).new"
}

@test "sandbox-volumes: A pull never replaces a copy with nothing (The agent emptied it): the archive stays as it was, and oshbx names oshbx rebuild" {
  local d="$BATS_TEST_TMPDIR/proj" n copy
  persisted_session
  assert_success
  n="$(sb_name "$d")"
  copy="$(archive_of proj)"
  rm -rf -- "$(mine)"
  forget_calls
  run oshbx "$d" pull
  assert_success
  assert_line "WARNING: $n:/sandbox/.local/share/mine is gone, so its saved copy stays as it is"
  assert_line "run 'oshbx rebuild $d' to put the copy into the sandbox again"
  assert_not_called 'oshbx pack'
  assert_equal 'a session' "$(saved "$copy" notes)"
  mkdir -- "$(mine)"
  run oshbx "$d" pull
  assert_success
  assert_line "WARNING: $n:/sandbox/.local/share/mine is empty, so its saved copy stays as it is"
  assert_line "run 'oshbx rebuild $d' to put the copy into the sandbox again"
  assert_equal 'a session' "$(saved "$copy" notes)"
}

@test "sandbox-volumes: A pull never replaces a copy with nothing (A link in its place): the archive stays, and oshbx names oshbx rebuild" {
  local d="$BATS_TEST_TMPDIR/proj" n copy
  persisted_session
  assert_success
  n="$(sb_name "$d")"
  copy="$(archive_of proj)"
  rm -rf -- "$(mine)"
  ln -s /etc "$(mine)"
  run oshbx "$d" pull
  assert_success
  assert_line "WARNING: $n:/sandbox/.local/share/mine is a link, so its saved copy stays as it is"
  assert_line "run 'oshbx rebuild $d' to put the copy into the sandbox again"
  assert_equal 'a session' "$(saved "$copy" notes)"
}

@test "sandbox-volumes: A pull never replaces a copy with nothing (A directory never saved): the agent empties a directory oshbx holds no archive of, and oshbx says nothing" {
  local d="$BATS_TEST_TMPDIR/proj" n
  ready proj a
  persist_mine
  oshbx "$d" push
  n="$(sb_name "$d")"
  mkdir -p -- "$(mine)"
  echo once >"$(mine)/notes"
  run oshbx "$d" pull
  assert_success
  assert_file_exists "$(archive_of proj)"
  rm -f -- "$(mine)/notes"
  run oshbx "$d" pull
  assert_success
  assert_line "WARNING: $n:/sandbox/.local/share/mine is empty, so its saved copy stays as it is"
  assert_line "run 'oshbx rebuild $d' to put the copy into the sandbox again"
  # Without an archive of it, an empty directory is no news.
  rm -rf -- "$OSHBX_STATE_DIR/$n.state"
  run oshbx "$d" pull
  assert_success
  refute_output --partial 'WARNING'
  assert_not_exists "$OSHBX_STATE_DIR/$n.state"
}

@test "sandbox-volumes: A failed restore removes the sandbox (The upload fails): oshbx deletes the sandbox and says what OpenShell said, and the archive is still there" {
  local d="$BATS_TEST_TMPDIR/proj" n copy
  persisted_session
  assert_success
  n="$(sb_name "$d")"
  copy="$(archive_of proj)"
  rm -- "$OSHBX_TEST_ROOT/.oshbx-layout"
  forget_calls
  export MOCK_UPLOAD_FAIL='/sandbox/\.oshbx-sync'
  run oshbx "$d" rebuild
  assert_equal 1 "$status"
  assert_output --partial 'Error: mock openshell: cannot upload to /sandbox/.oshbx-sync'
  assert_output --partial "ERROR: the saved state at /sandbox/.local/share/mine did not arrive whole in $n. The sandbox is removed and the archive stays at $copy, and the next oshbx tries again. Remove that file to start without /sandbox/.local/share/mine, or run 'oshbx discard --state $d'"
  assert_file_matches "$MOCK_LOG" "^openshell sandbox delete $n\$"
  assert_not_exists "$OSHBX_TEST_SBOX/$n"
  assert_equal 'a session' "$(saved "$copy" notes)"
}

@test "sandbox-volumes: Only a whole archive is restored (A copy that doesn't arrive whole): the sandbox holds fewer files than the archive lists, so oshbx deletes it and stops with an error that names the archive" {
  local d="$BATS_TEST_TMPDIR/proj" n copy
  persisted_session
  assert_success
  n="$(sb_name "$d")"
  copy="$(archive_of proj)"
  rm -- "$OSHBX_TEST_ROOT/.oshbx-layout"
  forget_calls
  tar_drops notes
  run oshbx "$d" rebuild
  assert_equal 1 "$status"
  assert_output --partial "the saved state at /sandbox/.local/share/mine did not arrive whole in $n"
  assert_output --partial "stays at $copy"
  assert_output --partial "oshbx discard --state $d"
  assert_not_exists "$OSHBX_TEST_SBOX/$n"
  assert_equal 'a session' "$(saved "$copy" notes)"
}

@test "sandbox-volumes: A failed restore removes the sandbox (The next run): oshbx runs again, creates the sandbox and puts the archive into it" {
  local d="$BATS_TEST_TMPDIR/proj" n
  persisted_session
  assert_success
  n="$(sb_name "$d")"
  rm -- "$OSHBX_TEST_ROOT/.oshbx-layout"
  export MOCK_UPLOAD_FAIL='/sandbox/\.oshbx-sync'
  run oshbx "$d" rebuild
  assert_equal 1 "$status"
  unset MOCK_UPLOAD_FAIL
  forget_calls
  run oshbx "$d" rebuild
  assert_success
  assert_output --partial "sandbox create: $n"
  assert_file_contains "$(mine)/notes" 'a session'
  # The sandbox counted what it extracted, and the host doesn't ask for a hash again.
  [[ -z "$(awk '/oshbx unpack/{p=1; next} p && /oshbx probe/' "$MOCK_LOG")" ]] || fail "a probe follows the unpack"
}

@test "sandbox-volumes: A failed restore removes the sandbox (A cache that doesn't arrive): a damaged archive is deleted, oshbx warns, and the session starts without the cache" {
  local d="$BATS_TEST_TMPDIR/proj" n
  cache_session
  assert_success
  n="$(sb_name "$d")"
  rm -- "$OSHBX_TEST_ROOT/.oshbx-layout"
  echo junk >"$(cache_of proj)"
  forget_calls
  run oshbx "$d" rebuild
  assert_success
  assert_output --partial "WARNING: the cache of $n at /sandbox/.local/share/mise/installs did not arrive in the new sandbox, which starts without it"
  assert_output --partial "replacing $n"
  assert_not_exists "$(cache_of proj)"
  assert_not_exists "$(installs)/node"
}

@test "sandbox-volumes: A failed save keeps the last copy (The end of a session): oshbx prints a warning that names the three commands, and goes on" {
  local d="$BATS_TEST_TMPDIR/proj" n
  persisted_session
  assert_success
  n="$(sb_name "$d")"
  # shellcheck disable=SC2016  # the stub runs this
  harness_binary a 'echo later >"$OSHBX_TEST_ROOT/.local/share/mine/notes"'
  export MOCK_EXEC_FAIL=pack
  run oshbx "$d"
  assert_success
  assert_line "WARNING: what $n holds at /sandbox/.local/share/mine is not saved: the last copy stays."
  assert_line "Run 'oshbx pull $d' to try again, 'oshbx discard $d' to give up what changed since the last copy, or 'oshbx discard --state $d' to drop every saved directory of that sandbox too"
  assert_equal 'a session' "$(saved "$(archive_of proj)" notes)"
  assert_file_exists "$OSHBX_TEST_SBOX/$n"
}

@test "sandbox-volumes: A failed save keeps the last copy (Before a replacement): oshbx doesn't replace the sandbox, and exits with status 1" {
  local d="$BATS_TEST_TMPDIR/proj" n
  persisted_session
  assert_success
  n="$(sb_name "$d")"
  rm -- "$OSHBX_TEST_ROOT/.oshbx-layout"
  forget_calls
  export MOCK_EXEC_FAIL=pack
  echo later >"$(mine)/notes"
  run oshbx "$d" rebuild
  assert_equal 1 "$status"
  assert_output --partial "not replacing $n: the save of what the plugins persist failed"
  assert_file_exists "$OSHBX_TEST_SBOX/$n"
  assert_not_called 'openshell sandbox delete'
  assert_equal 'a session' "$(saved "$(archive_of proj)" notes)"
}

@test "sandbox-volumes: A failed save keeps the last copy (A cache before a replacement): oshbx warns and replaces the sandbox" {
  local d="$BATS_TEST_TMPDIR/proj" n
  cache_session
  assert_success
  n="$(sb_name "$d")"
  rm -- "$OSHBX_TEST_ROOT/.oshbx-layout"
  export MOCK_EXEC_FAIL=pack
  echo more >"$(installs)/node/bin"
  run oshbx "$d" rebuild
  assert_success
  assert_output --partial "WARNING: the cache of $n at /sandbox/.local/share/mise/installs is not saved: the last copy stays"
  assert_output --partial "replacing $n"
  assert_equal node "$(saved "$(cache_of proj)" node/bin)"
}

@test "sandbox-volumes: A mounted volume (Without write access): a conf that mounts read-only mounts the volume without write access" {
  local d="$BATS_TEST_TMPDIR/proj"
  no_sandbox proj
  printf 'mount shared-tools /mnt/tools ro\n' | conf_plugin mine
  run oshbx "$d" rebuild
  assert_success
  assert_equal "$(mount_entry shared-tools /mnt/tools true)" "$(mounts)"
}

@test "sandbox-volumes: A mounted volume (A target with a backslash): the mount configuration oshbx passes parses as JSON and carries the target as it is" {
  local d="$BATS_TEST_TMPDIR/proj" json
  no_sandbox proj
  # shellcheck disable=SC2016  # a conf line keeps its backslash
  printf 'mount shared-tools /mnt/a\\b\n' | conf_plugin mine
  grep -xF 'mount shared-tools /mnt/a\b' "$OSHBX_CFG/plugins/mine/plugin.conf"
  run oshbx "$d" rebuild
  assert_success
  json="$(sed -n 's/^openshell sandbox create .*--driver-config-json \(.*\) --name .*$/\1/p' "$MOCK_LOG" | tail -n 1)"
  run jq -c '.docker.mounts[]' <<<"$json"
  assert_success
  assert_output '{"type":"volume","source":"shared-tools","target":"/mnt/a\\b","read_only":false}'
}

@test "sandbox-volumes: An existing volume keeps its owner (The volume exists): oshbx neither creates it again nor changes its owner" {
  local d="$BATS_TEST_TMPDIR/proj" name vols="$OSHBX_TEST_SBOX/volumes"
  ready proj
  printf 'mount shared-tools /mnt/tools\n' | conf_plugin mine
  name="$(sb_name "$d")"
  mkdir -p -- "$vols"
  : >"$vols/shared-tools"
  run oshbx "$d" rebuild
  assert_success
  assert_not_called 'docker volume create.* shared-tools$'
  assert_not_called '^docker run --rm --user 0:0'
  assert_equal "$(mount_entry shared-tools /mnt/tools)" "$(mounts)"
  rm -- "$vols/shared-tools" "$OSHBX_TEST_SBOX/$name"
  forget_calls
  run oshbx "$d" rebuild
  assert_success
  assert_file_contains "$MOCK_LOG" "^docker volume create --label openshell.ai/sandbox-attachable=true --label openshell.ai/sandbox-attachable-workspace=default shared-tools$"
}

@test "sandbox-volumes: Creation of a missing volume (A plugin mounts a volume): oshbx creates it with both labels and mounts it" {
  local d="$BATS_TEST_TMPDIR/proj"
  no_sandbox proj
  printf 'mount shared-tools /mnt/tools\n' | conf_plugin mine
  run oshbx "$d" rebuild
  assert_success
  assert_file_exists "$OSHBX_TEST_SBOX/volumes/shared-tools"
  assert_file_contains "$MOCK_LOG" "^docker volume create --label openshell.ai/sandbox-attachable=true --label openshell.ai/sandbox-attachable-workspace=default shared-tools$"
  assert_equal "$(mount_entry shared-tools /mnt/tools)" "$(mounts)"
  assert_not_called '^docker run --rm --user 0:0'
}

@test "sandbox-volumes: Creation of a missing volume (Another session creates it first): the session goes on and mounts the volume" {
  local d="$BATS_TEST_TMPDIR/proj"
  no_sandbox proj
  printf 'mount shared-tools /mnt/tools\n' | conf_plugin mine
  MOCK_VOLUME_EXISTS=shared-tools run oshbx "$d" rebuild
  assert_success
  assert_file_exists "$OSHBX_TEST_SBOX/volumes/shared-tools"
  assert_equal "$(mount_entry shared-tools /mnt/tools)" "$(mounts)"
}

@test "sandbox-volumes: Mounts go through the driver's configuration (The created sandbox): the call carries every declared volume with its directory and its read-only flag, and no checkout" {
  local d="$BATS_TEST_TMPDIR/proj" name
  no_sandbox proj
  printf 'mount shared-tools /mnt/tools ro\nmount other-volume /mnt/other\n' | conf_plugin mine
  printf 'persist /sandbox/.local/state/tool\n' | conf_plugin tool
  name="$(sb_name "$d")"
  run oshbx "$d" rebuild
  assert_success
  assert_equal "$(mount_entry shared-tools /mnt/tools true)
$(mount_entry other-volume /mnt/other)" "$(mounts)"
  assert_file_matches "$MOCK_LOG" "^openshell sandbox create --detach --from oshbx-sandbox --provider one --provider two --policy \\S+ --driver-config-json \\{\"docker\":\\{\"mounts\":\\[\\{\"type\":\"volume\",\"source\":\"shared-tools\",\"target\":\"/mnt/tools\",\"read_only\":true\\}\\S+ --name $name --annotation oshbx-repo=$(cd -- "$d" && pwd -P) --annotation oshbx-sync=/sandbox/proj$"
}

@test "sandbox-volumes: Mounts go through the driver's configuration (No plugin that mounts): the call goes without a configuration of the driver" {
  local d="$BATS_TEST_TMPDIR/proj"
  no_sandbox proj
  printf 'persist /sandbox/.local/state/tool\n' | conf_plugin tool
  run oshbx "$d" rebuild
  assert_success
  assert_file_matches "$MOCK_LOG" "^openshell sandbox create --detach --from oshbx-sandbox --provider one --provider two --policy \\S+ --name $(sb_name "$d") --annotation oshbx-repo=$(cd -- "$d" && pwd -P) --annotation oshbx-sync=/sandbox/proj$"
  assert_not_called '^docker volume'
}

@test "sandbox-volumes: Mounts go through the driver's configuration (The gateway refuses): oshbx prints what OpenShell said and the two ways out, and exits with status 1" {
  local d="$BATS_TEST_TMPDIR/proj"
  no_sandbox proj
  printf 'mount shared-tools /mnt/tools\n' | conf_plugin mine
  export MOCK_SANDBOX_CREATE_FAIL=1
  run oshbx "$d" rebuild
  assert_equal 1 "$status"
  assert_output --partial 'Error: mock openshell: cannot create the sandbox'
  assert_output --partial 'allow_driver_config = true in the configuration of the OpenShell gateway'
  assert_output --partial "oshbx plugins disable mine"
}

@test "sandbox-volumes: A changed set of volumes replaces the sandbox (A plugin turned on): the sandbox is replaced at its next start, after its pull" {
  local d="$BATS_TEST_TMPDIR/proj"
  ready proj a
  harness_binary a 'true'
  run oshbx "$d"
  assert_success
  printf 'mount shared-tools /mnt/tools\n' | conf_plugin mine
  edited "$d"
  forget_calls
  run oshbx "$d"
  assert_success
  assert_output --partial "==> sandbox layout, image, mount or policy changed: replacing $(sb_name "$d")"
  pulled_before_replaced
  assert_file_contains "$d/a" agent
  assert_equal "$(mount_entry shared-tools /mnt/tools)" "$(mounts)"
  sed_i 's|/mnt/tools$|/mnt/tools ro|' "$OSHBX_CFG/plugins/mine/plugin.conf"
  trust mine
  forget_calls
  run oshbx "$d"
  assert_success
  assert_output --partial "replacing $(sb_name "$d")"
  assert_equal "$(mount_entry shared-tools /mnt/tools true)" "$(mounts)"
  forget_calls
  run oshbx "$d"
  assert_success
  refute_output --partial 'replacing'
  assert_not_called 'openshell sandbox delete'
}

@test "sandbox-volumes: What a sandbox needs (A sandbox without tar): when the sandbox can't pack, the save fails naming tar and the two ways out, and the last copy stays" {
  local d="$BATS_TEST_TMPDIR/proj" archive
  persisted_session
  archive="$(archive_of proj)"
  echo changed >"$OSHBX_TEST_ROOT/.local/share/mine/notes"
  tar_fails_pack
  forget_calls
  run oshbx "$d" pull
  assert_success
  assert_output --partial 'WARNING: what proj'
  assert_output --partial "is not saved (the sandbox has no working tar: add it to the image of the sandbox, or end what the plugin mine keeps with a drop-in holding persist alone (mine.d/10-no-persist.conf)): the last copy stays"
  assert_equal 'a session' "$(saved "$archive" notes)"
}
