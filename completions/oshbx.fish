# Needs fish 3.5.

# The configuration folder of oshbx, and the directory of the entry point, which holds the bundled plugins.
# Both are read at each completion, so that a plugin turned on later is offered.
function __fish_oshbx_cfg
    set -q XDG_CONFIG_HOME; or set -l XDG_CONFIG_HOME ~/.config
    echo $XDG_CONFIG_HOME/oshbx
end

function __fish_oshbx_root
    dirname (readlink -f (command -v oshbx) 2>/dev/null) 2>/dev/null
end

# Print each plugin, bundled or in the configuration folder, one name per line, in name order.
function __fish_oshbx_plugins
    set -l d n
    set -l names
    for d in (__fish_oshbx_cfg)/plugins/* (__fish_oshbx_root)/plugins/*
        test -d "$d"; or continue
        set n (path basename "$d")
        string match -qr '^([a-z][a-z0-9-]*)$' -- $n; or continue
        set -a names $n
    end
    printf '%s\n' $names | sort -u
end

# Print the plugins that are on, one name per line, as the plugins= line of config names them.
function __fish_oshbx_on
    sed -n 's/^plugins=//p' (__fish_oshbx_cfg)/config 2>/dev/null | sed -E 's/[[:space:]]+(#.*)?$//' |
        tr -s '[:space:]' '\n' | string match -r '^[a-z][a-z0-9-]*$'
    return 0
end

# Print the directory that oshbx loads for plugin $1: the copy in the configuration folder, or the bundled one.
function __fish_oshbx_plugin_dir
    set -l file (__fish_oshbx_cfg)/plugins/$argv[1]
    test -d "$file"; or set file (__fish_oshbx_root)/plugins/$argv[1]
    echo $file
end

# Print the plugins of group $1, read with grep alone. A plugin that starts sessions says so in its plugin.conf,
# and a credential plugin defines the credential hook with its name in its plugin.sh.
function __fish_oshbx_group
    set -l name file fn
    for name in (__fish_oshbx_plugins)
        set file (__fish_oshbx_plugin_dir $name)
        if test "$argv[1]" = harness
            test -f "$file/plugin.conf"; or continue
            grep -qE '^[[:space:]]*harness([^[:alnum:]_-]|$)' "$file/plugin.conf"; and echo $name
        else
            test -f "$file/plugin.sh"; or continue
            set fn (string replace -a -- - _ $name)_credential
            grep -qE '^[[:space:]]*(function[[:space:]]+)?'"$fn"'[[:space:]]*\(\)' "$file/plugin.sh"; and echo $name
        end
    end
    return 0
end

# Print the plugins that start sessions and are on, each with the description line of its plugin.conf.
function __fish_oshbx_on_harnesses
    set -l name
    for name in (__fish_oshbx_group harness)
        contains -- $name (__fish_oshbx_on); and echo $name
    end
end

function __fish_oshbx_harnesses
    set -l name file
    for name in (__fish_oshbx_on_harnesses)
        set file (__fish_oshbx_plugin_dir $name)
        printf '%s\t%s\n' $name (sed -n -E 's/^[[:space:]]*description[[:space:]]+//p' "$file/plugin.conf" 2>/dev/null |
            head -n 1)
    end
end

# True after plugins enable, disable or wants, where a name of a plugin goes.
function __fish_oshbx_in_names
    set -l rest (__fish_oshbx_words)
    test "$rest[1]" = plugins; or return 1
    contains -- $rest[2] enable disable wants
end

# The names still to offer after plugins enable, disable or wants: the plugins that are off, those that are on, or
# every plugin. The yes flag goes only before the names of enable.
function __fish_oshbx_names
    set -l rest (__fish_oshbx_words)
    set -l sub $rest[2]
    set -l typed $rest[3..]
    set -l on (__fish_oshbx_on)
    set -l p offer
    for p in (__fish_oshbx_plugins)
        set offer 0
        switch $sub
            case wants
                set offer 1
            case enable
                contains -- $p $on; or set offer 1
            case disable
                contains -- $p $on; and set offer 1
        end
        contains -- $p $typed; and set offer 0
        test $offer = 1; and echo $p
    end
    # The yes flag goes before the names of enable, and only at the first place.
    if test $sub = enable; and test (count $typed) = 0
        echo -- --yes
    end
    # The status of the last test isn't the status of the listing.
    return 0
end

# The words before the cursor, without the pairs --with PATH and -w PATH.
function __fish_oshbx_words
    set -l before (commandline -pxc)[2..]
    set -l rest
    while set -q before[1]
        if contains -- $before[1] --with -w
            # The word that is completed is the value of the flag and not a word of oshbx.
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

# True right after --with or -w, where the word that is completed is the value of the flag.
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
    for cmd in push stop rebuild discard (__fish_oshbx_on_harnesses)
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
        discard 'forget the sandbox, keeping its tree under a git ref' \
        prune 'delete stopped sandboxes without unsynced work' \
        setup 'configure OpenShell profiles and providers' \
        ls 'list oshbx sandboxes' \
        halt 'stop all idle sandboxes' \
        diagnose 'check host, gateway, profile, and config prerequisites' \
        help 'print the usage' \
        completion 'print the completion script of bash, zsh or fish' \
        plugins 'list, enable and disable the plugins'
end

function __fish_oshbx_plugins_words
    printf '%s\t%s\n' \
        enable 'turn plugins on' \
        disable 'turn plugins off' \
        wants 'show what a plugin asks for' \
        harness 'list the harnesses' \
        credential 'list the credential plugins'
end

function __fish_oshbx_default
    test "$argv[1]" = harness; and printf '%s\t%s\n' \
        default 'set the default harness'
    test "$argv[1]" = credential; and printf '%s\t%s\n' \
        default 'set the default credential plugin'
end

function __fish_oshbx_state
    printf '%s\t%s\n' --state 'what was saved goes too'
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
complete -c oshbx -n '__fish_oshbx_before discard --state' -a '(__fish_complete_directories)'

complete -c oshbx -n '__fish_oshbx_takes_dir' -a '(__fish_complete_directories)'

complete -c oshbx -n '__fish_oshbx_before prune; or __fish_oshbx_before discard' -a '(__fish_oshbx_state)'
complete -c oshbx -n '__fish_oshbx_before plugins' -a '(__fish_oshbx_plugins_words)'
complete -c oshbx -n '__fish_oshbx_before plugins harness; or __fish_oshbx_before plugins credential' \
    -a '(__fish_oshbx_default (__fish_oshbx_words)[-1])'
complete -c oshbx -n '__fish_oshbx_before plugins harness default; or __fish_oshbx_before plugins credential default' \
    -a '(__fish_oshbx_group (__fish_oshbx_words)[-2])'
complete -c oshbx -n '__fish_oshbx_in_names' -a '(__fish_oshbx_names)'
complete -c oshbx -n '__fish_oshbx_before completion' -a 'bash zsh fish'
