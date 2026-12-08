#!/usr/bin/env bash
# Runs the luau unit suite. Embeds each tested module in a function wrapper
# so the suite needs only `luau` on PATH (or LUAU env var).
set -e
cd "$(dirname "$0")/.."
LUAU="${LUAU:-luau}"

OUT=$(mktemp /tmp/suite_build.XXXXXX.lua)
{
	# Minimal Roblox API stubs for modules that touch Color3.
	echo 'Color3 = { fromRGB = function(r,g,b) return {R=r/255,G=g/255,B=b/255} end, new = function(r,g,b) return {R=r or 1,G=g or 1,B=b or 1} end }'
	echo 'local Config = (function()'
	cat src/ReplicatedStorage/Config/init.lua
	echo 'end)()'
	echo 'local Skills = (function()'
	cat src/ReplicatedStorage/Config/Skills.luau
	echo 'end)()'
	echo 'local BattlePass = (function()'
	cat src/ReplicatedStorage/Config/BattlePass.luau
	echo 'end)()'
	cat tests/suite.lua
} > "$OUT"

"$LUAU" "$OUT"
