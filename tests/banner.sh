#!/usr/bin/env bash
# Exercise the banner with a private cache, real flock, and simulated API calls.
set -euo pipefail
cd "$(dirname "$0")/.."
sandbox=$(mktemp -d)
trap 'rm -rf -- "$sandbox"' EXIT
export HOME="$sandbox/home" PREFIX="$sandbox/prefix" TERMUX_CONFIG_PATH="$PWD"
mkdir -p "$HOME" "$PREFIX"
source home/.bashrc
mkdir -p "$_SYS_CACHE_DIR"

ifconfig() {
    printf 'tun0: flags\n  inet 10.0.0.1\nwlan0: flags\n'
    if [[ -n $mock_wifi ]]; then printf '  inet %s netmask ...\n' "$mock_wifi"; fi
    printf 'rmnet0: flags\n  inet 10.0.0.2\n'
}
timeout() {
    echo "$*" >> "$sandbox/calls"
    case "$*" in
        '2 termux-wifi-connectioninfo') printf '{"ip": "%s"}\n' "$fallback" ;;
        '4 termux-battery-status') printf '%s\n' "$battery" ;;
        *) return 1 ;;
    esac
}

mock_wifi=192.168.1.8
[[ $(_sys_ip) == "$mock_wifi" ]]
mock_wifi=192.168.1.11
[[ $(_sys_ip) == "$mock_wifi" && ! -f $sandbox/calls ]]
mock_wifi=
fallback=192.168.1.12
[[ $(_sys_ip) == "$fallback" ]]
fallback=0.0.0.0
[[ -z $(_sys_ip) ]]

battery='{"percentage": 72, "status": "DISCHARGING"}'
[[ $(_sys_battery) == '72% (discharging)' ]]
[[ $(_sys_battery) == '72% (discharging)' ]]
[[ $(grep -c battery "$sandbox/calls") == 1 ]]

# Two concurrent shells must both see the new reading on the first banner.
printf '1\n72%% (discharging)\n' > "$_SYS_CACHE"
battery='{"status":"CHARGING","percentage":73}'
_sys_battery > "$sandbox/first" &
first=$!
[[ $(_sys_battery) == '73% (charging)' ]]
wait "$first"
[[ $(<"$sandbox/first") == '73% (charging)' ]]
[[ $(grep -c battery "$sandbox/calls") == 2 ]]

# Invalid, partial and timed-out results must preserve the last good cache.
printf '1\n73%% (charging)\n' > "$_SYS_CACHE"
for battery in '{}' '{"percentage": 110, "status":"UNKNOWN"}' '{"percentage":10}'; do
    [[ $(_sys_battery) == N/A ]]
done
timeout() { return 124; }
[[ $(_sys_battery) == N/A ]]
[[ $(<"$_SYS_CACHE") == $'1\n73% (charging)' ]]
rm "$_SYS_CACHE"
[[ $(_sys_battery) == N/A && ! -e $_SYS_CACHE ]]
[[ -z $(_sys_ip) ]]
echo 'Banner checks passed'
