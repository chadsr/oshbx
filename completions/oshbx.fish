# Needs fish 3.5.

function __fish_oshbx_agents
  set -q XDG_CONFIG_HOME; or set -l XDG_CONFIG_HOME ~/.config
  path filter -d -- $XDG_CONFIG_HOME/oshbx/agents/* | path basename
end

function __fish_oshbx_before
  set -l before (commandline -pxc)[2..]
  test (count $before) = (count $argv); and test "$before" = "$argv"
end

function __fish_oshbx_takes_dir
  set -l before (commandline -pxc)[2..]
  test (count $before) = 1; and contains -- $before[1] push stop rebuild discard (__fish_oshbx_agents)
end

complete -c oshbx -f

complete -c oshbx -n '__fish_oshbx_before' -a 'push pull stop rebuild discard prune setup ls halt diagnose completion'
complete -c oshbx -n '__fish_oshbx_before' -a '(__fish_oshbx_agents)'
complete -c oshbx -n '__fish_oshbx_before' -s v -l version
complete -c oshbx -n '__fish_oshbx_before' -a '(__fish_complete_directories)'

complete -c oshbx -n '__fish_oshbx_before pull' -l force
complete -c oshbx -n '__fish_oshbx_before pull; or __fish_oshbx_before pull --force' -a '(__fish_complete_directories)'

complete -c oshbx -n '__fish_oshbx_takes_dir' -a '(__fish_complete_directories)'

complete -c oshbx -n '__fish_oshbx_before prune' -l volumes
complete -c oshbx -n '__fish_oshbx_before completion' -a 'bash zsh fish'
