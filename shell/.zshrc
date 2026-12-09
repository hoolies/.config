# Tab completion with colors
zstyle ':completion:*' menu select
zstyle ':completion:*' matcher-list 'm:{a-z}={A-Za-z}'
zstyle ':completion:*' use-cache on
zstyle ':completion:*' cache-path "${XDG_CACHE_HOME:-$HOME/.cache}/zsh/zcompcache"
command mkdir -p -- "${XDG_CACHE_HOME:-$HOME/.cache}/zsh/zcompcache"
if command -v dircolors >/dev/null 2>&1; then
    eval "$(dircolors)"
    zstyle ':completion:*' list-colors ${(s.:.)LS_COLORS}
fi

# Color for manpages in less
export PAGER=less
export LESS=-R
export LESS_TERMCAP_mb=$'\E[01;31m'
export LESS_TERMCAP_md=$'\E[01;31m'
export LESS_TERMCAP_me=$'\E[0m'
export LESS_TERMCAP_se=$'\E[0m'
export LESS_TERMCAP_so=$'\E[01;44;33m'
export LESS_TERMCAP_ue=$'\E[0m'
export LESS_TERMCAP_us=$'\E[01;32m'

# Fuzzy
export FZF_DEFAULT_COMMAND='fd --type f --hidden --follow --exclude .git'
export FZF_DEFAULT_OPTS='--layout=reverse --inline-info'

export FZF_CTRL_T_OPTS="
  --preview 'bat -n --color=always {}'
  --bind 'ctrl-/:change-preview-window(down|hidden|)'"

export FZF_ALT_C_OPTS="
  --preview 'tree -C {}'"

export FZF_CTRL_R_OPTS="
  --preview 'printf %s\\n {4..}'
  --preview-window down:3:wrap
  --bind 'ctrl-/:toggle-preview'"

# PATH: user tools first; skip missing dirs; drop duplicates
typeset -U path
path=(
    /usr/local/go/bin
    "${HOME}/.cargo/bin"
    "${HOME}/go/bin"
    "${HOME}/.local/bin"
    $path
)
path=( ${^path}(N-/) )
rehash

export EDITOR=vim
export VISUAL="$EDITOR"

zmodload zsh/datetime

_hoolies_prompt_pad=5
typeset -g _hoolies_cmd_start

# Blank line after command output
_hoolies_prompt_blank() {
    printf '\n'
}

# Keep the two-line prompt off the bottom edge on tall terminals only.
# Short or resized terminals skip the spacer so \e[nA cannot wrap and glitch.
_hoolies_prompt_spacer() {
    emulate -L zsh
    local pad=${_hoolies_prompt_pad}
    (( LINES >= pad + 8 )) || return 0
    printf '\n%.0s' {1..$pad}
    printf '\033[%dA' $((pad + 1))
}

_hoolies_fmt_cmd_duration() {
    emulate -L zsh
    local -F elapsed=$1
    local -i total_ms

    total_ms=$(( elapsed * 1000 + 0.5 ))
    (( total_ms < 0 )) && total_ms=0
    printf '%d.%03ds' $(( total_ms / 1000 )) $(( total_ms % 1000 ))
}

_hoolies_prompt_timer_preexec() {
    _hoolies_cmd_start=$EPOCHREALTIME
}

# Path on line 1; last-command wall time flush right. Empty Enter hides it.
_hoolies_prompt_set() {
    emulate -L zsh
    local elapsed_str path_disp
    local -i pad vis cols
    local -F elapsed

    cols=${COLUMNS:-80}
    if [[ -n $_hoolies_cmd_start ]]; then
        elapsed=$(( EPOCHREALTIME - _hoolies_cmd_start ))
        elapsed_str=$(_hoolies_fmt_cmd_duration $elapsed)
        unset _hoolies_cmd_start
    fi

    if [[ -n $elapsed_str ]]; then
        path_disp=${(%):-%~}
        vis=$(( 1 + ${#path_disp} + ${#elapsed_str} ))
        pad=$(( cols - vis ))
        (( pad < 1 )) && pad=1
        PS1=$'\n %F{cyan}%~%f'"${(l:pad:: :)}%F{white}${elapsed_str}%f"$'\n %F{white}%?  '
    else
        PS1=$'\n %F{cyan}%~%f\n %F{white}%?  '
    fi
}

PS1="
 %F{cyan}%~%f
 %F{white}%?  "

RPROMPT=

set-title() {
    printf '\033]0;%s\007' "$*"
}

_hoolies_title_preexec() {
    set-title "${1%%$'\n'}"
}

_hoolies_title_precmd() {
    set-title "${PWD/#$HOME/~}"
}

autoload -Uz add-zsh-hook
add-zsh-hook precmd _hoolies_prompt_blank
add-zsh-hook precmd _hoolies_prompt_spacer
add-zsh-hook precmd _hoolies_prompt_set
add-zsh-hook precmd _hoolies_title_precmd
add-zsh-hook preexec _hoolies_title_preexec
add-zsh-hook preexec _hoolies_prompt_timer_preexec

_fzf_compgen_path() {
    fd --type f --hidden --follow --exclude .git -- . "$1"
}

_fzf_compgen_dir() {
    fd --type d --hidden --follow --exclude .git -- . "$1"
}

_fzf_comprun() {
    local command=$1
    shift

    case "$command" in
        cd) fd --type d --hidden --follow --exclude ".git" | fzf --preview 'tree -C {}' "$@" --border --bind 'ctrl-h:preview-up,ctrl-l:preview-down' ;;
        *) fzf "$@" ;;
    esac
}

y() {
    emulate -L zsh
    setopt LOCAL_TRAPS
    local tmp cwd
    tmp="$(mktemp -t "yazi-cwd.XXXXXX")" || return 1
    trap 'rm -f -- "$tmp"' EXIT
    yazi "$@" --cwd-file="$tmp"
    IFS= read -r -d '' cwd <"$tmp" || true
    if [[ -n "$cwd" && "$cwd" != "$PWD" ]]; then
        builtin cd -- "$cwd"
    fi
}

# Print PATH entries; green if the directory exists, red if not.
showpath() {
    emulate -L zsh
    local p
    for p in "${(@ous/:/)PATH}"; do
        if [[ -d "$p" ]]; then
            printf '\033[32m%s\033[0m\n' "$p"
        else
            printf '\033[31m%s\033[0m\n' "$p"
        fi
    done
}

# cd up N directories (default 1). exec zsh would drop the new pwd.
up() {
    emulate -L zsh
    setopt EXTENDED_GLOB
    local n=${1:-1} dest=$PWD i
    if (( $# > 1 )) || [[ -n $1 && $1 != <-> ]]; then
        printf 'Usage: up [N]\n' >&2
        return 2
    fi
    for (( i = 0; i < n; i++ )); do
        dest=${dest:h}
    done
    builtin cd -- "$dest"
}

# cd to DIR (HOME if omitted), then list it.
# DIR may be a path, -, +N/-N (same as cd), or a dirs -v index.
cl() {
    emulate -L zsh
    setopt EXTENDED_GLOB
    local dest
    if (( $# > 1 )); then
        printf 'Usage: cl [DIR]\n' >&2
        return 2
    fi
    if (( $# == 0 )); then
        builtin cd -- "$HOME" || return
    elif [[ $1 == - || $1 == [+-]<-> ]]; then
        builtin cd "$1" || return
    elif [[ $1 == (\~|)<-> ]]; then
        dest=${1#\~}
        if (( dest == 0 )); then
            dest=$PWD
        else
            dest=${dirstack[dest]}
        fi
        if [[ -z $dest ]]; then
            printf 'cl: %s: directory stack index out of range\n' "$1" >&2
            return 1
        fi
        builtin cd -- "$dest" || return
    else
        builtin cd -- "$1" || return
    fi
    ls --color=auto -A --group-directories-first
}

# Pick files with fd+fzf (bat preview) and open in $EDITOR.
fe() {
    emulate -L zsh
    local editor selected
    local -a files
    editor=${VISUAL:-${EDITOR:-vim}}
    if ! command -v fd >/dev/null 2>&1 || ! command -v fzf >/dev/null 2>&1; then
        printf 'fe: fd and fzf are required\n' >&2
        return 1
    fi
    selected=$(
        command fd --type f --hidden --follow --exclude .git |
            command fzf --multi --preview 'bat -n --color=always -- {}'
    ) || return
    [[ -n $selected ]] || return 1
    files=( ${(f)selected} )
    command "$editor" -- "${files[@]}"
}

# Copy FILE to FILE.YYYYMMDD-HHMMSS (files or directories).
bak() {
    emulate -L zsh
    local src dest stamp
    if (( $# != 1 )); then
        printf 'Usage: bak FILE\n' >&2
        return 2
    fi
    src=$1
    if [[ ! -e $src ]]; then
        printf 'bak: %s: No such file or directory\n' "$src" >&2
        return 1
    fi
    stamp=$(command date +%Y%m%d-%H%M%S) || return 1
    dest=${src}.${stamp}
    if [[ -e $dest ]]; then
        printf 'bak: %s already exists\n' "$dest" >&2
        return 1
    fi
    command cp -a -- "$src" "$dest" || return 1
    printf '%s\n' "$dest"
}

# Hidden names in the current directory. .* also matches . and .., so drop those.
function l. {
    emulate -L zsh
    setopt EXTENDED_GLOB
    local -a hidden
    hidden=( .*(N) )
    hidden=( ${hidden:#.} )
    hidden=( ${hidden:#..} )
    (( $#hidden )) || return 0
    command ls -d --color=auto --group-directories-first "$@" -- "${hidden[@]}"
}

_hoolies_zshrc_help_usage() {
    printf '%s\n' \
        'Usage: ? [OPTION]...' \
        'Display a manual page for this zsh configuration.' \
        '' \
        'Mandatory arguments to long options are mandatory for short options too.' \
        '' \
        '  -h, --help            display this help and exit'
}

# ? is a glob; the alias is expanded before filename generation.
_hoolies_zshrc_help() {
    emulate -L zsh
    local page
    while [[ $# -gt 0 ]]; do
        case $1 in
            -h | --help)
                _hoolies_zshrc_help_usage
                return 0
                ;;
            --)
                shift
                break
                ;;
            -*)
                printf '?: unrecognized option %s\n' "$1" >&2
                printf "Try '? --help' for more information.\n" >&2
                return 2
                ;;
            *)
                printf '?: extra operand %s\n' "$1" >&2
                printf "Try '? --help' for more information.\n" >&2
                return 2
                ;;
        esac
    done
    if [[ $# -gt 0 ]]; then
        printf '?: extra operand %s\n' "$1" >&2
        printf "Try '? --help' for more information.\n" >&2
        return 2
    fi
    page=/opt/.config/shell/zshrc.1
    if [[ ! -f $page ]]; then
        printf '?: %s: No such file or directory\n' "$page" >&2
        return 1
    fi
    if command -v man >/dev/null 2>&1; then
        command man -l -- "$page"
        return $?
    fi
    if command -v mandoc >/dev/null 2>&1; then
        command mandoc -a -- "$page"
        return $?
    fi
    printf '?: man is required to display %s\n' "$page" >&2
    return 1
}

alias '?'='_hoolies_zshrc_help'

alias d='dirs -v'
alias dmesg='dmesg --color=always | less -R'
alias diff='diff --color=auto'
alias grep='grep --color=auto'
alias ip='ip --color=auto'
alias ll='ls --color=auto -lAthr --group-directories-first'
alias ls='ls --color=auto -A --group-directories-first'

bindkey -e
bindkey "${terminfo[khome]:-$'\e[H'}" beginning-of-line
bindkey "${terminfo[kend]:-$'\e[F'}" end-of-line
bindkey "${terminfo[kdch1]:-$'\e[3~'}" delete-char
bindkey "${terminfo[kcbt]:-$'\e[Z'}" reverse-menu-complete

autoload -Uz edit-command-line
zle -N edit-command-line
bindkey '^X^E' edit-command-line

# Ctrl-W / Alt-B / Alt-F stop at slashes instead of eating a whole path.
WORDCHARS=${WORDCHARS//\/}

setopt BEEP EXTENDED_GLOB NOMATCH INTERACTIVE_COMMENTS
setopt AUTO_PUSHD PUSHD_IGNORE_DUPS PUSHD_SILENT
unsetopt AUTO_CD
DIRSTACKSIZE=16

# History
_hoolies_hist_dir="${XDG_STATE_HOME:-$HOME/.local/state}/zsh"
command mkdir -p -- "${_hoolies_hist_dir}"
HISTFILE="${_hoolies_hist_dir}/history"
if [[ -f ${HOME}/.histfile && ! -e $HISTFILE ]]; then
    command mv -- "${HOME}/.histfile" "$HISTFILE"
fi
unset _hoolies_hist_dir
HISTSIZE=10000
SAVEHIST=$HISTSIZE
setopt SHARE_HISTORY
setopt HIST_FCNTL_LOCK
setopt EXTENDED_HISTORY
setopt HIST_IGNORE_SPACE
setopt HIST_REDUCE_BLANKS
setopt HIST_VERIFY
# Repeated commands stay saved so Ctrl-R can rank by frequency.
# Up/Down still shows each command once.
HISTORY_SUBSTRING_SEARCH_ENSURE_UNIQUE=1

# Do not save unknown command names (typos that become "not found").
_hoolies_hist_skip_unknown() {
    emulate -L zsh
    setopt EXTENDED_GLOB
    local -a words
    local cmd
    words=( ${(z)1} )
    cmd=${words[1]}
    while [[ -n $cmd && $cmd == [A-Za-z_][A-Za-z0-9_]#=* ]]; do
        shift words
        cmd=${words[1]}
    done
    while [[ $cmd == (command|builtin|noglob|nocorrect|exec|time) ]]; do
        shift words
        cmd=${words[1]}
        while [[ $cmd == -* ]]; do
            shift words
            cmd=${words[1]}
        done
    done
    [[ -z $cmd ]] && return 0
    whence -- "$cmd" >| /dev/null || return 1
}

add-zsh-hook zshaddhistory _hoolies_hist_skip_unknown

# Save relative paths as absolute paths. cd/pushd always resolve from the
# directory you are in. Other commands do too when the word is a path.
typeset -g _hoolies_cd_known=0
typeset -g _hoolies_cd_pwd=
typeset -g _hoolies_cd_old=
typeset -g _hoolies_cd_result=
typeset -g _hoolies_hist_rewriting=
typeset -g _hoolies_hist_changed=0
typeset -g -a _hoolies_cd_args

_hoolies_cd_expand_home_tilde() {
    emulate -L zsh
    setopt EXTENDED_GLOB NO_NOMATCH
    local a=$1
    case $a in
        '$HOME') print -r -- "$HOME" ;;
        '$HOME'/*) print -r -- "$HOME/${a#\$HOME/}" ;;
        '${HOME}') print -r -- "$HOME" ;;
        '${HOME}'/*) print -r -- "$HOME/${a#\$\{HOME\}/}" ;;
        '~') print -r -- "$HOME" ;;
        '~'/*) print -r -- "$HOME/${a#\~/}" ;;
        *) print -r -- "$a" ;;
    esac
}

_hoolies_cd_clean() {
    emulate -L zsh
    setopt EXTENDED_GLOB
    local dest=$1
    [[ -n $dest ]] || return 1
    dest=${dest//\/##/\/}
    [[ $dest != / ]] && dest=${dest%/}
    REPLY=$dest
}

_hoolies_cd_note_move() {
    _hoolies_cd_clean "$1" || return 1
    if [[ $_hoolies_cd_known == 1 ]]; then
        _hoolies_cd_old=$_hoolies_cd_pwd
    fi
    _hoolies_cd_pwd=$REPLY
    _hoolies_cd_known=1
}

_hoolies_cd_finish() {
    _hoolies_cd_clean "$1" || return 1
    _hoolies_cd_result=$REPLY
    return 0
}

_hoolies_hist_simple_cd_args() {
    emulate -L zsh
    setopt EXTENDED_GLOB NO_NOMATCH
    local line=$1 w
    local -a words
    [[ $line != *$'\n'* ]] || return 1
    words=( ${(z)line} )
    for w in "${words[@]}"; do
        case $w in
            '|'|'||'|'&&'|';'|'&'|'|&'|'('|')') return 1 ;;
        esac
    done
    words=( ${(Q)words} )
    while (( $#words )) && [[ $words[1] == [A-Za-z_][A-Za-z0-9_]#=* ]]; do
        shift words
    done
    while (( $#words )) && [[ $words[1] == (command|builtin|noglob|nocorrect|exec|time) ]]; do
        shift words
        while (( $#words )) && [[ $words[1] == -[^-]* ]]; do
            shift words
        done
    done
    [[ ${words[1]-} == cd ]] || return 1
    shift words
    [[ ${words[1]-} == -- ]] && shift words
    typeset -g -a _hoolies_cd_args
    _hoolies_cd_args=( "${words[@]}" )
    return 0
}

# Sets _hoolies_cd_result. Updates the tracked directory when the cd would
# have succeeded. Relative names need _hoolies_cd_known and _hoolies_cd_pwd.
_hoolies_cd_resolve_tracked() {
    emulate -L zsh
    setopt EXTENDED_GLOB NO_NOMATCH
    local -a args
    local token dest cand cur
    args=( "${_hoolies_cd_args[@]}" )
    while (( $#args )) && [[ $args[1] == -[qsLP]## ]]; do
        shift args
    done
    if (( $#args == 0 )); then
        dest=${HOME:A}
        _hoolies_cd_note_move "$dest"
        _hoolies_cd_finish "$dest"
        return
    fi
    if (( $#args == 2 )); then
        [[ $_hoolies_cd_known == 1 ]] || return 1
        cur=${_hoolies_cd_pwd:a}
        [[ $cur == *"$args[1]"* ]] || return 1
        cand=${cur/$args[1]/$args[2]}
        [[ -d $cand ]] || return 1
        dest=${cand:A}
        _hoolies_cd_note_move "$dest"
        _hoolies_cd_finish "$dest"
        return
    fi
    (( $#args == 1 )) || return 1
    token=$(_hoolies_cd_expand_home_tilde "$args[1]") || return 1
    if [[ $token == - ]]; then
        [[ $_hoolies_cd_known == 1 && -n $_hoolies_cd_old && -d $_hoolies_cd_old ]] || return 1
        dest=${_hoolies_cd_old:A}
        _hoolies_cd_note_move "$dest"
        _hoolies_cd_finish "$dest"
        return
    fi
    if [[ $token == [+-]<-> || $token == \~<-> || $token == \~[+-]* ]]; then
        return 1
    fi
    if [[ $token == /* ]]; then
        if [[ -d $token ]]; then
            dest=${token:A}
            _hoolies_cd_note_move "$dest"
        else
            dest=${token:A}
        fi
        _hoolies_cd_finish "$dest"
        return
    fi
    [[ $_hoolies_cd_known == 1 ]] || return 1
    cand=${_hoolies_cd_pwd}/$token
    if [[ -d $cand ]]; then
        dest=${cand:A}
        _hoolies_cd_note_move "$dest"
    else
        dest=${cand:A}
    fi
    _hoolies_cd_finish "$dest"
}

_hoolies_hist_note_up_cl() {
    emulate -L zsh
    setopt EXTENDED_GLOB NO_NOMATCH
    local cmd=$1 w n dest i
    local -a words
    [[ $cmd != *$'\n'* ]] || return 1
    words=( ${(z)cmd} )
    for w in "${words[@]}"; do
        case $w in
            '|'|'||'|'&&'|';'|'&'|'|&'|'('|')') return 1 ;;
        esac
    done
    words=( ${(Q)words} )
    case ${words[1]-} in
        up)
            (( $#words <= 2 )) || return 0
            [[ $_hoolies_cd_known == 1 ]] || return 0
            n=1
            if (( $#words == 2 )); then
                [[ $words[2] == <-> ]] || return 0
                n=$words[2]
            fi
            dest=$_hoolies_cd_pwd
            for (( i = 0; i < n; i++ )); do
                dest=${dest:h}
            done
            [[ -d $dest ]] && _hoolies_cd_note_move "${dest:A}"
            return 0
            ;;
        cl)
            shift words
            [[ ${words[1]-} == -- ]] && shift words
            typeset -g -a _hoolies_cd_args
            _hoolies_cd_args=( "${words[@]}" )
            _hoolies_cd_resolve_tracked
            return 0
            ;;
    esac
    return 1
}

# Turn one path token into an absolute path. Already-absolute words are left
# alone. A bare name is a path only when that file exists in $2.
_hoolies_hist_abs_one() {
    emulate -L zsh
    setopt EXTENDED_GLOB NO_NOMATCH
    local word=$1 base=$2 dest
    [[ -n $word ]] || return 1
    [[ $word == *[*?\[]* || $word == *://* ]] && return 1
    case $word in
        '$HOME') dest=$HOME ;;
        '$HOME'/*) dest=$HOME/${word#\$HOME/} ;;
        '${HOME}') dest=$HOME ;;
        '${HOME}'/*) dest=$HOME/${word#\$\{HOME\}/} ;;
        '~') dest=$HOME ;;
        '~'/*) dest=$HOME/${word#\~/} ;;
        /*) return 1 ;;
        *)
            [[ -n $base ]] || return 1
            if [[ $word == *[[:space:]]* ]]; then
                [[ -e $base/$word || -L $base/$word ]] || return 1
            elif [[ $word == . || $word == .. || $word == ./* || $word == ../* || $word == */* ]]; then
                :
            elif [[ ! -e $base/$word && ! -L $base/$word ]]; then
                return 1
            fi
            dest=$base/$word
            ;;
    esac
    if [[ -e $dest || -L $dest ]]; then
        dest=${dest:A}
    else
        dest=${dest:a}
    fi
    [[ $dest != / ]] && dest=${dest%/}
    typeset -g _hoolies_hist_abs_out=$dest
    return 0
}

# Rewrite path words in one command line. $2 is the directory those relative
# paths were from. Empty $2 only expands ~ and $HOME.
_hoolies_hist_abs_line() {
    emulate -L zsh
    setopt EXTENDED_GLOB NO_NOMATCH
    local line=$1 base=$2 w raw flag val abs
    local -a words out
    local changed=0
    words=( ${(z)line} )
    (( $#words )) || return 1
    for w in "${words[@]}"; do
        raw=${(Q)w}
        if [[ $raw == --*=* ]]; then
            flag=${raw%%=*}
            val=${raw#*=}
            if _hoolies_hist_abs_one "$val" "$base"; then
                abs="${flag}=${_hoolies_hist_abs_out}"
                if [[ $abs != $raw ]]; then
                    changed=1
                    out+=( "${(q)abs}" )
                    continue
                fi
            fi
        elif [[ $raw == -[A-Za-z](/*|./*|../*) ]]; then
            flag=${raw[1,2]}
            val=${raw[3,-1]}
            if _hoolies_hist_abs_one "$val" "$base"; then
                abs="${flag}${_hoolies_hist_abs_out}"
                if [[ $abs != $raw ]]; then
                    changed=1
                    out+=( "${(q)abs}" )
                    continue
                fi
            fi
        elif _hoolies_hist_abs_one "$raw" "$base"; then
            if [[ $_hoolies_hist_abs_out != $raw ]]; then
                changed=1
                out+=( "${(q)_hoolies_hist_abs_out}" )
                continue
            fi
        fi
        out+=( "$w" )
    done
    (( changed )) || return 1
    print -r -- "${(j: :)out}"
}

_hoolies_hist_write_entry() {
    local tmp=$1 entry=$2 prefix cmd saved base
    if [[ $entry == *$'\n'* || $entry != :\ <->:<->\;* ]]; then
        print -r -- "$entry" >> "$tmp"
        return 0
    fi
    prefix=${entry%%;*}
    cmd=${entry#*;}
    base=
    [[ $_hoolies_cd_known == 1 ]] && base=$_hoolies_cd_pwd
    _hoolies_hist_note_up_cl "$cmd"
    if _hoolies_hist_simple_cd_args "$cmd" && _hoolies_cd_resolve_tracked; then
        saved="cd -- ${(q)_hoolies_cd_result}"
        if [[ $cmd != $saved ]]; then
            _hoolies_hist_changed=1
            print -r -- "${prefix};${saved}" >> "$tmp"
            return 0
        fi
    elif saved=$(_hoolies_hist_abs_line "$cmd" "$base"); then
        _hoolies_hist_changed=1
        print -r -- "${prefix};${saved}" >> "$tmp"
        return 0
    fi
    print -r -- "$entry" >> "$tmp"
}

_hoolies_hist_rewrite_cd_paths() {
    emulate -L zsh
    setopt EXTENDED_GLOB NO_NOMATCH LOCAL_TRAPS
    local hist=${HISTFILE-}
    [[ -n $hist && -f $hist && -w $hist ]] || return 0
    local state=${hist}.abs-state
    local size saved_size=0 saved_known=0 saved_pwd= start_at=0 full=1 prev
    size=$(wc -c < "$hist")
    size=${size//[[:space:]]/}
    if [[ -r $state ]]; then
        {
            IFS= read -r saved_size || saved_size=0
            IFS= read -r saved_known || saved_known=0
            IFS= read -r saved_pwd || saved_pwd=
        } < "$state"
    fi
    # Nothing new since the last pass.
    if [[ $saved_size == "$size" ]]; then
        return 0
    fi
    # Only the lines appended after the last pass. The directory at the
    # end of that pass is where those commands started.
    if [[ $saved_size == <-> && $saved_size -gt 0 && $saved_size -lt $size ]]; then
        prev=$(dd if="$hist" bs=1 skip=$((saved_size - 1)) count=1 status=none 2>/dev/null || true)
        if [[ $prev == $'\n' ]]; then
            full=0
            start_at=$saved_size
            _hoolies_cd_known=$saved_known
            _hoolies_cd_pwd=$saved_pwd
        fi
    fi
    if (( full )); then
        _hoolies_cd_known=0
        _hoolies_cd_pwd=
        _hoolies_cd_old=
        start_at=0
    fi
    local tmp entry line merged
    tmp=$(mktemp -- "${hist}.XXXXXX") || return 0
    trap 'rm -f -- "$tmp"' EXIT
    _hoolies_hist_changed=0
    entry=
    while IFS= read -r line || [[ -n $line ]]; do
        if [[ -n $entry && $line == :\ <->:<->\;* ]]; then
            _hoolies_hist_write_entry "$tmp" "$entry"
            entry=$line
        elif [[ -z $entry ]]; then
            entry=$line
        else
            entry+=$'\n'$line
        fi
    done < <(
        if (( start_at > 0 )); then
            dd if="$hist" bs=1 skip="$start_at" status=none 2>/dev/null
        else
            command cat -- "$hist"
        fi
    )
    [[ -n $entry ]] && _hoolies_hist_write_entry "$tmp" "$entry"
    if (( _hoolies_hist_changed )); then
        if [[ ! -e ${hist}.pre-cd-abs ]]; then
            cp -a -- "$hist" "${hist}.pre-cd-abs" || return 1
        fi
        if (( start_at > 0 )); then
            merged=$(mktemp -- "${hist}.XXXXXX") || return 1
            dd if="$hist" bs=1 count="$start_at" status=none 2>/dev/null > "$merged" || return 1
            command cat -- "$tmp" >> "$merged" || return 1
            mv -f -- "$merged" "$hist" || return 1
        else
            mv -f -- "$tmp" "$hist" || return 1
        fi
    fi
    size=$(wc -c < "$hist")
    size=${size//[[:space:]]/}
    print -r -- "$size" >| "$state"
    print -r -- "${_hoolies_cd_known:-0}" >> "$state"
    print -r -- "${_hoolies_cd_pwd-}" >> "$state"
    unset _hoolies_cd_known _hoolies_cd_pwd _hoolies_cd_old _hoolies_cd_result
    _hoolies_cd_args=()
}

_hoolies_hist_cd_absolute() {
    emulate -L zsh
    setopt EXTENDED_GLOB NO_NOMATCH
    [[ -n ${_hoolies_hist_rewriting-} ]] && return 0
    local line=${1%$'\n'} abs saved token
    if ! _hoolies_hist_simple_cd_args "$line"; then
        saved=$(_hoolies_hist_abs_line "$line" "$PWD") || return 0
        [[ $line == $saved ]] && return 0
        typeset -g _hoolies_hist_rewriting=1
        print -S -- "$saved"
        _hoolies_hist_rewriting=
        return 1
    fi
    _hoolies_cd_known=1
    _hoolies_cd_pwd=$PWD
    _hoolies_cd_old=${OLDPWD-}
    if ! _hoolies_cd_resolve_tracked; then
        if (( $#_hoolies_cd_args == 1 )); then
            token=${_hoolies_cd_args[1]}
            if [[ $token == [+-]<-> || $token == \~<-> || $token == \~[+-]* ]]; then
                if [[ $token == \~* ]]; then
                    token=$(print -r -- ${~token} 2>/dev/null) || return 0
                    [[ -n $token ]] || return 0
                fi
                _hoolies_cd_result=$(
                    builtin cd -q "$token" 2>/dev/null && builtin pwd -P
                ) || return 0
                [[ $_hoolies_cd_result != / ]] && _hoolies_cd_result=${_hoolies_cd_result%/}
            else
                return 0
            fi
        else
            return 0
        fi
    fi
    abs=$_hoolies_cd_result
    [[ -n $abs ]] || return 0
    saved="cd -- ${(q)abs}"
    [[ $line == "$saved" ]] && return 0
    typeset -g _hoolies_hist_rewriting=1
    print -S -- "$saved"
    _hoolies_hist_rewriting=
    return 1
}

_hoolies_hist_rewrite_cd_paths
add-zsh-hook zshaddhistory _hoolies_hist_cd_absolute


# Tmux setting for remote servers
# if [ -z "$TMUX" ]; then
#     tmux attach -t devbox || tmux new -s devbox
# fi

_hoolies_source() {
    local f
    for f in "$@"; do
        [[ -f "$f" ]] && source "$f"
    done
}

# Run git without a prompt. Stop after 30 seconds when timeout exists.
_hoolies_git() {
    emulate -L zsh
    local -a cmd
    cmd=(git "$@")
    if command -v timeout >/dev/null 2>&1; then
        cmd=(timeout 30 "${cmd[@]}")
    fi
    GIT_TERMINAL_PROMPT=0 command "${cmd[@]}"
}

_hoolies_clone_zsh_plugin() {
    emulate -L zsh
    _hoolies_git clone --depth 1 -- "$1" "$2"
}

# Create ~/.zsh if needed, then clone any missing plugin into it.
# A failed clone must not abort startup; _hoolies_source skips absent files.
_hoolies_ensure_zsh_plugins() {
    emulate -L zsh
    local dir dest url
    dir="${HOME}/.zsh"

    if [[ ! -d $dir ]]; then
        printf 'Creating %s\n' "$dir" >&2
        command mkdir -p -- "$dir" || return 1
    fi

    for dest url in \
        "${dir}/fzf-dir-navigator" "https://github.com/KulkarniKaustubh/fzf-dir-navigator.git" \
        "${dir}/zsh-autosuggestions" "https://github.com/zsh-users/zsh-autosuggestions.git" \
        "${dir}/zsh-history-substring-search" "https://github.com/zsh-users/zsh-history-substring-search.git" \
        "${dir}/zsh-rtfm" "https://github.com/hoolies/RTFM.git" \
        "${dir}/zsh-syntax-highlighting" "https://github.com/zsh-users/zsh-syntax-highlighting.git"
    do
        [[ -d $dest ]] && continue
        if ! command -v git >/dev/null 2>&1; then
            printf 'zsh: git not found; cannot install %s\n' "${dest:t}" >&2
            return 1
        fi
        printf 'Installing %s\n' "${dest:t}" >&2
        if ! _hoolies_clone_zsh_plugin "$url" "$dest"; then
            printf 'zsh: failed to clone %s\n' "$url" >&2
            command rm -rf -- "$dest"
        fi
    done
    return 0
}

_hoolies_update_zsh_plugins() {
    emulate -L zsh
    local dest branch
    if ! command -v git >/dev/null 2>&1; then
        printf 'zsh: git not found; cannot update plugins\n' >&2
        return 1
    fi
    for dest in "${HOME}/.zsh"/*(N/); do
        [[ -d $dest/.git ]] || continue
        printf 'Updating %s\n' "${dest:t}" >&2
        # Fetch from the existing shallow boundary. A new --depth 1 drops
        # the link to the cloned commit, so a later fast-forward cannot see it.
        branch=$(command git -C "$dest" symbolic-ref --short HEAD 2>/dev/null) || branch=
        if [[ -z $branch ]] ||
            ! _hoolies_git -C "$dest" fetch origin "$branch" ||
            ! command git -C "$dest" merge --ff-only "origin/${branch}"; then
            printf 'zsh: failed to update %s\n' "${dest:t}" >&2
        fi
    done
}

# After plugins can add to fpath. Rebuild the dump at most once a day;
# skip the insecure-directory check as root (same reason as the fzf workaround).
_hoolies_compinit() {
    emulate -L zsh
    setopt EXTENDED_GLOB
    autoload -Uz compinit
    local dump="${XDG_CACHE_HOME:-$HOME/.cache}/zsh/zcompdump"
    local -a flags
    command mkdir -p -- "${dump:h}"
    (( EUID == 0 )) && flags=(-u)
    if [[ ! -s $dump || -n $dump(#qN.mh+24) ]]; then
        compinit "${flags[@]}" -d "$dump"
    else
        compinit "${flags[@]}" -C -d "$dump"
    fi
}

_hoolies_ensure_zsh_plugins

# Do not wrap widgets at source time; we rebind after later zle -N (fzf, magic).
ZSH_AUTOSUGGEST_MANUAL_REBIND=1

_hoolies_source \
    "${HOME}/.zsh/fzf-dir-navigator/fzf-dir-navigator.zsh" \
    "${HOME}/.zsh/zsh-autosuggestions/zsh-autosuggestions.zsh" \
    "${HOME}/.zsh/zsh-history-substring-search/zsh-history-substring-search.zsh" \
    "${HOME}/.zsh/zsh-rtfm/rtfm.plugin.zsh"

_hoolies_compinit

if command -v fzf >/dev/null 2>&1; then
    # fzf's "emulate zsh" tries to unset PRIVILEGED and errors in a root shell.
    source <(fzf --zsh | sed -e "s/'builtin' 'emulate' 'zsh' \&\& //")
fi

# Ctrl-R is fzf over history. The query is a fuzzy search of the command
# text. A contiguous match ranks above a scattered one. Inside each group
# the command used more often comes first, and the same count uses the
# latest run. A space is part of the query. The event number, date, and
# time stay visible. Accept inserts the command only.
if (( $+widgets[fzf-history-widget] )); then
    fzf-history-widget() {
        emulate -L zsh
        setopt EXTENDED_GLOB
        local selected hist filter
        hist=$(command mktemp) || return 1
        filter=$(command mktemp) || {
            command rm -f -- "$hist"
            return 1
        }
        {
            fc -t '%s %F %T' -rl 1 |
                awk '{
                    raw = $0
                    if (!match(raw, /^[[:space:]]*[0-9]+\*?[[:space:]]+/))
                        next
                    event = substr(raw, RSTART, RLENGTH)
                    rest = substr(raw, RSTART + RLENGTH)
                    if (!match(rest, /^[0-9]+[[:space:]]+/))
                        next
                    epoch = substr(rest, 1, RLENGTH)
                    sub(/[[:space:]]+$/, "", epoch)
                    after = substr(rest, RLENGTH + 1)
                    cmd = after
                    if (!sub(/^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9][[:space:]]+[0-9][0-9]:[0-9][0-9]:[0-9][0-9][[:space:]]+/, "", cmd))
                        next
                    if (!(cmd in count)) {
                        epoch_of[cmd] = epoch + 0
                        seq[cmd] = ++n
                        disp[cmd] = event after
                    }
                    count[cmd]++
                }
                END {
                    for (cmd in disp)
                        printf "%d %d %d %s\n", count[cmd], epoch_of[cmd], seq[cmd], disp[cmd]
                }' >"$hist"
            command cat >"$filter" <<'EOF'
function fold(s) {
    if (casesens)
        return s
    return tolower(s)
}
function is_contig(cmd, pat) {
    if (pat == "")
        return 1
    return index(fold(cmd), fold(pat)) > 0
}
function is_fuzzy(cmd, pat,    i, j, n, t, p, c) {
    if (pat == "")
        return 1
    t = fold(cmd)
    p = fold(pat)
    n = length(t)
    j = 1
    for (i = 1; i <= length(p); i++) {
        c = substr(p, i, 1)
        while (j <= n && substr(t, j, 1) != c)
            j++
        if (j > n)
            return 0
        j++
    }
    return 1
}
BEGIN {
    q = ENVIRON["FZF_QUERY"]
    casesens = (q ~ /[[:upper:]]/)
}
{
    count = $1 + 0
    epoch = $2 + 0
    seq = $3 + 0
    disp = substr($0, length($1 $2 $3) + 4)
    cmd = disp
    if (!sub(/^[[:space:]]*[0-9]+\*?[[:space:]]+[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9][[:space:]]+[0-9][0-9]:[0-9][0-9]:[0-9][0-9][[:space:]]+/, "", cmd))
        next
    if (is_contig(cmd, q))
        class = 0
    else if (is_fuzzy(cmd, q))
        class = 1
    else
        next
    key = sprintf("%d %013d %013d %013d", class, 1000000000000 - count, 1000000000000 - epoch, seq)
    out[key] = disp
}
END {
    PROCINFO["sorted_in"] = "@ind_str_asc"
    for (k in out)
        print out[k]
}
EOF
            selected=$(
                FZF_DEFAULT_OPTS="${FZF_DEFAULT_OPTS-} ${FZF_CTRL_R_OPTS-}" \
                    fzf --disabled --no-sort --query="$LBUFFER" \
                    --bind "start,change:reload:LC_ALL=C awk -f ${(q)filter} -- ${(q)hist}" \
                    </dev/null
            ) || return
            if [[ $selected == (#b)[[:space:]]#[0-9]##[[:space:]]##[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9][[:space:]]##[0-9][0-9]:[0-9][0-9]:[0-9][0-9][[:space:]]##(*) ]]; then
                LBUFFER=$match[1]
            else
                LBUFFER=${selected##[[:space:]]#[0-9]##[[:space:]]##}
            fi
            zle reset-prompt
        } always {
            command rm -f -- "$hist" "$filter"
        }
    }
    zle -N fzf-history-widget
fi

# fzf --zsh rebinds Tab to fzf-completion; take it back for RTFM.
if (( $+functions[fzf_rtfm_rebind_tab] )); then
    fzf_rtfm_rebind_tab
fi

if (( $+widgets[autosuggest-accept] )); then
    bindkey '^ ' autosuggest-accept
fi

if (( $+widgets[history-substring-search-up] )); then
    bindkey "${terminfo[kcuu1]:-$'\e[A'}" history-substring-search-up
    bindkey "${terminfo[kcud1]:-$'\e[B'}" history-substring-search-down
    bindkey '^P' history-substring-search-up
    bindkey '^N' history-substring-search-down
fi

# Quote URL metacharacters as you type/paste; keep multi-line paste off the
# command line until Enter. Highlighting must wrap these, so load it after.
autoload -Uz url-quote-magic bracketed-paste-magic
zle -N self-insert url-quote-magic
zle -N bracketed-paste bracketed-paste-magic

if (( $+functions[_zsh_autosuggest_bind_widgets] )); then
    _zsh_autosuggest_bind_widgets
fi

# Syntax highlighting must be last so it wraps widgets from fzf / RTFM.
ZSH_HIGHLIGHT_HIGHLIGHTERS=(main brackets)
_hoolies_source "${HOME}/.zsh/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh"
