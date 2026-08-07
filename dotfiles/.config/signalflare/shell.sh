# Signalflare shell integration
export PATH="$HOME/.local/bin:$PATH"
export EDITOR="${EDITOR:-nvim}"
export VISUAL="$EDITOR"
export BAT_THEME="Signalflare"
export FZF_DEFAULT_OPTS="${FZF_DEFAULT_OPTS:-} --color=bg:#111418,bg+:#252d38,fg:#e8d8c9,fg+:#e8d8c9,hl:#f3701e,hl+:#f3701e,info:#9aa4b2,prompt:#4b607f,pointer:#f3701e,marker:#7f9f7f,spinner:#8ca0bf,header:#9aa4b2,border:#4b607f,label:#e8d8c9"

command -v starship >/dev/null 2>&1 && eval "$(starship init bash)"
command -v zoxide >/dev/null 2>&1 && eval "$(zoxide init bash)"
command -v atuin >/dev/null 2>&1 && eval "$(atuin init bash --disable-up-arrow)"

if command -v eza >/dev/null 2>&1; then
    alias ls='eza --group-directories-first --icons=auto'
    alias ll='eza -la --group-directories-first --icons=auto --git'
else
    alias ll='ls -alF'
fi
command -v batcat >/dev/null 2>&1 && alias bat='batcat'
command -v fdfind >/dev/null 2>&1 && alias fd='fdfind'
alias grep='grep --color=auto'
alias ports='ss -tulpn'
alias myip='ip -brief address'
command -v lazygit >/dev/null 2>&1 && alias lg='lazygit'

y() {
    command -v yazi >/dev/null 2>&1 || { printf 'yazi is not installed.\n' >&2; return 1; }
    local tmp cwd
    tmp=$(mktemp -t yazi-cwd.XXXXXX) || return
    yazi "${1:-$PWD}" --cwd-file="$tmp"
    if cwd=$(cat -- "$tmp") && [[ -n "$cwd" && "$cwd" != "$PWD" ]]; then
        builtin cd -- "$cwd" || return
    fi
    rm -f -- "$tmp"
}
