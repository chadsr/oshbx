# Needs fish 3.5.

function __fish_oshbx_agents
  set -q XDG_CONFIG_HOME; or set -l XDG_CONFIG_HOME ~/.config
  path filter -d -- $XDG_CONFIG_HOME/oshbx/agents/* | path basename
end

# The words before the cursor, without the pairs --with PATH and -w PATH.
function __fish_oshbx_words
  set -l before (commandline -pxc)[2..]
  set -l rest
  while set -q before[1]
    if contains -- $before[1] --with -w
      # A flag whose value is the word being completed: that word is no word of oshbx.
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
  for cmd in push stop rebuild discard (__fish_oshbx_agents)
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
    plugins 'list, enable or disable the bundled agents and plugins'
end

function __fish_oshbx_plugins
  printf '%s\t%s\n' \
    enable 'turn agents or plugins on' \
    disable 'turn agents or plugins off'
end

complete -c oshbx -f

complete -c oshbx -n '__fish_oshbx_first' -a '(__fish_oshbx_commands)'
complete -c oshbx -n '__fish_oshbx_first' -s v -l version
complete -c oshbx -n '__fish_oshbx_before' -a '(__fish_oshbx_agents)'
complete -c oshbx -n '__fish_oshbx_before' -a '(__fish_complete_directories)'
# After the pairs, a session starts with another pair or an agent: a command word there is the usage.
# -r: the value of the flag comes next, and is no word of oshbx.
complete -c oshbx -n '__fish_oshbx_before; or __fish_oshbx_before push' -s w -l with -r
# The value of --with is a path. -f above keeps the shell from offering files, so they are offered for that word.
complete -c oshbx -n '__fish_oshbx_with_value' -a '(__fish_complete_path (commandline -ct))'

complete -c oshbx -n '__fish_oshbx_before pull' -l force
complete -c oshbx -n '__fish_oshbx_before pull; or __fish_oshbx_before pull --force' -a '(__fish_complete_directories)'

complete -c oshbx -n '__fish_oshbx_takes_dir' -a '(__fish_complete_directories)'

complete -c oshbx -n '__fish_oshbx_before prune' -l volumes
complete -c oshbx -n '__fish_oshbx_before plugins' -a '(__fish_oshbx_plugins)'
complete -c oshbx -n '__fish_oshbx_before completion' -a 'bash zsh fish'
