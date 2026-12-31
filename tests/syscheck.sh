#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
sandbox=$(mktemp -d)
trap 'rm -rf -- "$sandbox"' EXIT
export HOME="$sandbox/home" PREFIX="$sandbox/prefix" TERMUX_CONFIG_PATH="$PWD"
mkdir -p "$HOME" "$PREFIX/etc/apt"
source home/.bashrc

disk_row='/dev/test 100G 30G 70G 30% /data'
mem_rows=$'Mem: 100 30 70\nSwap: 0 0 0'
battery='{"percentage":72,"status":"DISCHARGING","health":"GOOD","temperature":32.5}'
df() { printf 'Filesystem Size Used Avail Use%% Mounted on\n%s\n' "$disk_row"; }
free() { printf '%s\n' "$mem_rows"; }
_sys_api() { printf '%s\n' "$battery" > "$1"; }
out="$sandbox/output"
syscheck > "$out"
grep -q 'All checks passed' "$out"
grep -q '72% · discharging' "$out"
grep -q '32°C' "$out"

# Show each path safely and count the whole scan as one warning.
first="$PREFIX/etc/apt/a b.dpkg-old"
second="$PREFIX/etc/"$'line\nbreak.dpkg-dist'
touch "$first" "$second" "$PREFIX/etc/profile"
syscheck > "$out"
grep -q '2 dpkg file(s) to review' "$out"
for file in "$first" "$second"; do
    grep -Fq "$(printf '%q' "$file")" "$out"
done
grep -q '1 warning(s)' "$out"

find() { printf '%s\0' "$first"; return 1; }
syscheck > "$out"
grep -q 'scan incomplete · 1 file(s) found' "$out"
grep -Fq "$(printf '%q' "$first")" "$out"
grep -q '1 warning(s)' "$out"

find() { return 1; }
df() { return 1; }
free() { return 1; }
syscheck > "$out"
grep -q 'scan incomplete · 0 file(s) found' "$out"
for label in /data RAM Swap; do
    grep -Eq "!  $label +could not read" "$out"
done
grep -q '4 warning(s)' "$out"
if grep -Eq 'All checks passed|no leftover files' "$out"; then exit 1; fi

unset -f find
rm -- "$first" "$second"
df() { echo 'header only'; }
free() { echo 'Mem: 100 invalid'; }
battery='{"percentage":101,"status":"CHARGING","health":"GOOD"}'
syscheck > "$out"
for label in /data RAM Swap Charge Temperature; do
    grep -Eq "!  $label +could not read" "$out"
done
grep -q '5 warning(s)' "$out"
echo 'Syscheck checks passed'
