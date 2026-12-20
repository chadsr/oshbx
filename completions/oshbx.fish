# Needs fish 3.5.

# Print the plugins on that belong to the group $1. plugin.sh is read at each completion.
function __fish_oshbx_group
  set -q XDG_CONFIG_HOME; or set -l XDG_CONFIG_HOME ~/.config
  set -l cfg $XDG_CONFIG_HOME/oshbx
  set -l root (dirname (readlink -f (command -v oshbx) 2>/dev/null) 2>/dev/null)
  set -l name file fn
  for name in (sed -n 's/^plugins=//p' "$cfg/config" 2>/dev/null | sed -E 's/[[:space:]]+(#.*)?$//' |
      tr -s '[:space:]' '\n')
    test -n "$name"; or continue
    set file "$cfg/plugins/$name"
    test -d "$file"; or set file "$root/plugins/$name"
    test -f "$file/plugin.sh"; or continue
    if test "$argv[1]" = harness
      grep -qE '^[[:space:]]*oshbx_harness([^[:alnum:]_]|$)' "$file/plugin.sh"; and echo $name
    else
      set fn (string replace -a -- - _ $name)_credential
      grep -qE '^[[:space:]]*'"$fn"'[[:space:]]*\(\)' "$file/plugin.sh"; and echo $name
    end
  end
  # The status of the last grep isn't that of the listing.
  return 0
end

function __fish_oshbx_harnesses
  __fish_oshbx_group harness
end

# The words before the cursor, without the pairs --with PATH and -w PATH.
function __fish_oshbx_words
  set -l before (commandline -pxc)[2..]
  set -l rest
  while set -q before[1]
    if contains -- $before[1] --with -w
      # The word being completed is the value of the flag, not a word of oshbx.
      set -q before[2]; or return 1
      set -e before[1 2]
    else
      set -a rest $before[1]
      set -e before[1]
    end
  end
  # An empty line would count as a word.
  set -q rest[1]; and printf '%s\n' $rest
  return 0
end

# True when the words before the cursor are $argv.
function __fish_oshbx_before
  set -l rest (__fish_oshbx_words); or return 1
  test (count $rest) = (count $argv); and test "$rest" = "$argv"
end

# True right after --with or -w, where the word being completed is the value of the flag.
function __fish_oshbx_with_value
  set -l before (commandline -pxc)
  test "$before[-1]" = --with; or test "$before[-1]" = -w
end

# True at the first word, before any pair --with PATH or -w PATH as well.
function __fish_oshbx_first
  __fish_oshbx_before; and test (count (commandline -pxc)[2..]) = 0
end

function __fish_oshbx_takes_dir
  set -l cmd
  for cmd in push stop rebuild discard (__fish_oshbx_harnesses)
    __fish_oshbx_before $cmd; and return 0
  end
  return 1
end

# The commands with their help texts, in the order of the entry point.
function __fish_oshbx_commands
  printf '%s\t%s\n' \
    push 'push the working tree into the sandbox' \
    pull 'merge sandbox changes back into the working tree' \
    stop 'pull, then stop the sandbox' \
    rebuild 'rebuild the image and recreate the sandbox' \
    discard 'remove the sandbox, keeping unpulled changes under a git ref' \
    prune 'delete stopped sandboxes without unsynced work' \
    setup 'configure OpenShell profiles and providers' \
    ls 'list oshbx sandboxes' \
    halt 'stop all idle sandboxes' \
    diagnose 'check host, gateway, profile, and config prerequisites' \
    completion 'print the completion script of bash, zsh or fish' \
    plugins 'list, enable or disable the bundled plugins'
end

function __fish_oshbx_plugins
  printf '%s\t%s\n' \
    enable 'turn plugins on' \
    disable 'turn plugins off' \
    harness 'list the harnesses' \
    credential 'list the credential plugins'
end

function __fish_oshbx_default
  test "$argv[1]" = harness; and printf '%s\t%s\n' \
    default 'set the default harness'
  test "$argv[1]" = credential; and printf '%s\t%s\n' \
    default 'set the default credential plugin'
end

complete -c oshbx -f

complete -c oshbx -n '__fish_oshbx_first' -a '(__fish_oshbx_commands)'
complete -c oshbx -n '__fish_oshbx_first' -s v -l version
complete -c oshbx -n '__fish_oshbx_before' -a '(__fish_oshbx_harnesses)'
complete -c oshbx -n '__fish_oshbx_before' -a '(__fish_complete_directories)'
# After the pairs, a session starts with another pair or the plugin that runs an agent. -r: its value is next.
complete -c oshbx -n '__fish_oshbx_before; or __fish_oshbx_before push' -s w -l with -r
# The value of --with is a path. -f above keeps the shell from offering files, so they are offered for that word.
complete -c oshbx -n '__fish_oshbx_with_value' -a '(__fish_complete_path (commandline -ct))'

complete -c oshbx -n '__fish_oshbx_before pull' -l force
complete -c oshbx -n '__fish_oshbx_before pull; or __fish_oshbx_before pull --force' -a '(__fish_complete_directories)'

complete -c oshbx -n '__fish_oshbx_takes_dir' -a '(__fish_complete_directories)'

complete -c oshbx -n '__fish_oshbx_before prune' -l state
complete -c oshbx -n '__fish_oshbx_before plugins' -a '(__fish_oshbx_plugins)'
complete -c oshbx -n '__fish_oshbx_before plugins harness; or __fish_oshbx_before plugins credential' \
  -a '(__fish_oshbx_default (__fish_oshbx_words)[-1])'
complete -c oshbx -n '__fish_oshbx_before plugins harness default; or __fish_oshbx_before plugins credential default' \
  -a '(__fish_oshbx_group (__fish_oshbx_words)[-2])'
complete -c oshbx -n '__fish_oshbx_before completion' -a 'bash zsh fish'
