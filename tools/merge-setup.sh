#!/bin/sh
# Rodustry: original file (GPL-3.0).
# Teaches this clone to merge the tracker (.gitattributes names the drivers). Run it once per clone, with lune on PATH:
# sh tools/merge-setup.sh. After any merge, run lune run tools/tracker report, since PORT_STATUS.md is generated.
set -eu
cd "$(dirname "$0")/.."
git config merge.rodustry-tracker.name "port/status.json, entry by entry"
git config merge.rodustry-tracker.driver "lune run tools/tracker/merge %O %A %B"
git config merge.rodustry-generated.name "a generated file: keep ours, then regenerate it"
git config merge.rodustry-generated.driver true
