#!/usr/bin/env bash
# Exercise the add command with a private prefix and simulated runit tools.
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export HOME="$tmp/home" PREFIX="$tmp/prefix" TERMUX_CONFIG_PATH="$PWD"
mkdir -p "$HOME" "$PREFIX/var/service"
configs=$HOME/.config/termux-config-files/wpm
wireproxy() { return 1; }
sv() { return 1; }
sv-disable() { return 1; }
sv-enable() { echo "$1" >> "$HOME/enabled"; }
fzf() { return 1; }
sleep() { :; }
add() (set +eu; source tools/wpm.sh add "$1" "$tmp/input" "$2")

echo '[Interface]' > "$tmp/input"
add plain 1080
grep -Fxq 'BindAddress = 127.0.0.1:1080' "$configs/plain.conf"
printf ' [Socks5]\r\n BindAddress=0.0.0.0:1081\r\nUsername = test\r\n[Peer]\r\nEndpoint = example.org:1234\r\n' > "$tmp/input"
cp "$tmp/input" "$tmp/original"
add embedded 1081
cmp "$tmp/input" "$tmp/original"
[[ $(grep -ic bindaddress "$configs/embedded.conf") == 1 ]]
grep -Fxq 'BindAddress = 127.0.0.1:1081' "$configs/embedded.conf"
grep -Fxq 'Username = test' "$configs/embedded.conf"
grep -Fxq 'Endpoint = example.org:1234' "$configs/embedded.conf"

reject() {
    if add rejected "$1" > /dev/null; then exit 1; fi
    [[ ! -e $configs/rejected.conf && ! -e $PREFIX/var/service/rejected-wpm ]]
}
reject 1081
reject 1082
printf '[Socks5]\nBindAddress = 127.0.0.1:1082\nBindAddress = 0.0.0.0:1082\n' > "$tmp/input"
reject 1082
printf '[Socks5]\nBindAddress = 0.0.0.0:1082\n[Socks5]\n' > "$tmp/input"
reject 1082
[[ $(<"$HOME/enabled") == $'plain-wpm\nembedded-wpm' ]]
echo 'WPM import checks passed'
