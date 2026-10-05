#!/bin/sh
set -eu

GITHUB_KEYRING=/etc/apt/keyrings/githubcli-archive-keyring.gpg
GITHUB_SOURCE=/etc/apt/sources.list.d/github-cli.list
GITHUB_KEY_URL=https://cli.github.com/packages/githubcli-archive-keyring.gpg
GITHUB_APT_URL=https://cli.github.com/packages

require_debian_apt() {
    if ! type apt-get >/dev/null 2>&1 || ! type dpkg >/dev/null 2>&1; then
        printf '%s\n' "HIBA: Ez a telepito Debian/Ubuntu/Linux Mint APT rendszerhez keszult." >&2
        exit 1
    fi
}

require_root_helper() {
    if [ "$(id -u)" -eq 0 ]; then
        SUDO=
    elif type sudo >/dev/null 2>&1; then
        SUDO=sudo
    else
        printf '%s\n' "HIBA: A telepiteshez root jogosultsag vagy sudo szukseges." >&2
        exit 1
    fi
}

install_wget_if_needed() {
    if type wget >/dev/null 2>&1; then
        return
    fi

    $SUDO apt-get update
    $SUDO apt-get install -y wget
}

configure_github_repository() {
    temp_key=$(mktemp)
    trap 'rm -f "$temp_key"' EXIT HUP INT TERM

    wget -qO "$temp_key" "$GITHUB_KEY_URL"

    $SUDO install -d -m 0755 /etc/apt/keyrings /etc/apt/sources.list.d
    $SUDO install -m 0644 "$temp_key" "$GITHUB_KEYRING"

    architecture=$(dpkg --print-architecture)
    printf 'deb [arch=%s signed-by=%s] %s stable main\n' \
        "$architecture" "$GITHUB_KEYRING" "$GITHUB_APT_URL" |
        $SUDO tee "$GITHUB_SOURCE" >/dev/null

    rm -f "$temp_key"
    trap - EXIT HUP INT TERM
}

install_latest_available_gh() {
    $SUDO apt-get update
    $SUDO apt-get install -y gh
}

main() {
    require_debian_apt
    require_root_helper
    install_wget_if_needed
    configure_github_repository
    install_latest_available_gh

    printf '\n%s\n' "GitHub CLI telepitve/frissitve:"
    gh --version
    printf '\n%s\n' "Kovetkezo lepes: gh auth login"
}

main "$@"
