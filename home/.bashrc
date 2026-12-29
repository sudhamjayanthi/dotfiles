#!/usr/bin/bash
# .bashrc

# aliases
alias copy="xclip -selection clipboard"
alias ec="nvim ~/.config/hypr/hyprland.conf"

# creates a backup of the current file allowing a new file with same name to be created
function backup() {
  mv $1 "$1.backup"
}

function cxt() {
  if [[ $1 && $2 ]]; then
  	mv $1 ${1%%.*}.$2
  else echo "invalid args"
  fi
}

# Source global definitions
if [ -f /etc/bashrc ]; then
    . /etc/bashrc
fi

# User specific environment
if ! [[ "$PATH" =~ "$HOME/.local/bin:$HOME/bin:" ]]; then
    PATH="$HOME/.local/bin:$HOME/bin:$PATH"
fi
export PATH

# Uncomment the following line if you don't like systemctl's auto-paging feature:
# export SYSTEMD_PAGER=

# User specific aliases and functions
if [ -d ~/.bashrc.d ]; then
    for rc in ~/.bashrc.d/*; do
        if [ -f "$rc" ]; then
            . "$rc"
        fi
    done
fi
unset rc

# bun
export BUN_INSTALL="$HOME/.bun"
export PATH="$BUN_INSTALL/bin:$PATH"

# opencode
export PATH=/home/sdm/.opencode/bin:$PATH


# Added by Antigravity CLI installer
export PATH="/home/sdm/.local/bin:$PATH"
