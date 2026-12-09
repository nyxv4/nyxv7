#!/usr/bin/env bash
# Smoke-boots the REAL client + server entry scripts under mocked Roblox
# APIs (standalone luau). Catches require-time crashes, bad Init calls and
# missing remotes without needing Studio. Needs `luau` on PATH or $LUAU.
set -e
cd "$(dirname "$0")/.."
LUAU="${LUAU:-luau}"
MOCKS=tests/mocks
OUT="$(mktemp /tmp/ui_smoke.XXXXXX.lua)"

# sed rewriting require(...) calls to the preloaded module locals.
cat > /tmp/client_smoke.sed <<'SEDEOF'
s/require\(ReplicatedStorage\.Config:WaitForChild\("Skills"\)\)/Skills/g
s/require\(ReplicatedStorage\.Config:WaitForChild\("Assets"\)\)/Assets/g
s/require\(ReplicatedStorage\.Config:WaitForChild\("BattlePass"\)\)/BattlePass/g
s/require\(ReplicatedStorage\.Config\)/Config/g
s/require\(ReplicatedStorage\.RemoteDefs\)/Remotes/g
s/require\(script\.Parent\.GoalCelebration\)/GoalCelebration/g
s/require\(script\.Parent\.PreMatchLoadingController\)/PreMatchLoading/g
s/require\(needSibling\("([A-Za-z]+)"\)\)/\1/g
s/require\(needController\("([A-Za-z]+)"\)\)/\1/g
s/require\(Controllers\.([A-Za-z]+)\)/\1/g
SEDEOF

{
	cat "$MOCKS/prelude.lua"
	cat "$MOCKS/services.lua"
	echo 'local Remotes = { Get = function(name) return remoteFor(name) end, Folder = remotesFolder }'
	for m in Config/init.lua:Config Config/Skills.luau:Skills Config/BattlePass.luau:BattlePass Config/Assets.luau:Assets; do
		f="${m%%:*}"; n="${m##*:}"
		echo "local $n = (function()"; cat "src/ReplicatedStorage/$f"; echo 'end)()'
	done
	echo 'local GoalCelebration = { Play = function() end }'
	echo 'local PreMatchLoading = { Play = function() return true end, IsActive = function() return false end }'
	echo 'local TutorialController = { Start = function() end, NoteAction = function() end }'
	echo 'local PlayerCard = { reveal = function() end }'
	for pair in "ControlsController:ControlsController.lua" "PenaltyController:PenaltyController.lua" "DribbleAnimator:DribbleAnimator.lua" "UIController:UIController.lua"; do
		name="${pair%%:*}"; file="${pair##*:}"
		echo "local $name; local ok_$name, err_$name = pcall(function()"
		echo "  $name = (function()"
		sed -E -f /tmp/client_smoke.sed "src/StarterPlayerScripts/$file"
		echo "  end)()"
		echo "end)"
		echo "print(\"load $name:\", ok_$name, err_$name or \"\")"
	done
	echo 'print("== boot Main.client ==")'
	echo 'local okMain, errMain = pcall(function()'
	sed -E -f /tmp/client_smoke.sed src/StarterPlayerScripts/Main.client.lua
	echo 'end)'
	echo 'print("Main.client:", okMain, errMain or "")'
	cat <<'DRV'
print("== spawn errors ==", #spawnErrors)
for i, e in ipairs(spawnErrors) do print("  spawn[" .. i .. "]:", e) end
local vis = 0
for _, o in ipairs(allInstances) do
	local s = rawget(o, "_store")
	if s and s.Visible == true then vis = vis + 1 end
end
print("instances with Visible=true:", vis, "of", #allInstances)
DRV
} > "$OUT"
"$LUAU" "$OUT"

# ---- server half ----
OUT2="$(mktemp /tmp/ui_smoke_srv.XXXXXX.lua)"
{
	cat "$MOCKS/prelude.lua"
	cat "$MOCKS/services.lua"
	echo 'local Remotes = { Get = function(name) return remoteFor(name) end, Folder = remotesFolder }'
	for m in Config/init.lua:Config Config/Skills.luau:Skills Config/BattlePass.luau:BattlePass Config/Assets.luau:Assets; do
		f="${m%%:*}"; n="${m##*:}"
		echo "local $n = (function()"; cat "src/ReplicatedStorage/$f"; echo 'end)()'
	done
	for name in PlayerDataService StatsService ProgressionService QuestService BallService SkillService StadiumService AIService ActionService DuelService MatchService ArenaMatchService PenaltyService MatchmakingService TrainingService BattlePassService ShopService PrivateMatchService; do
		echo "local $name; local ok_$name, err_$name = pcall(function()"
		echo "  $name = (function()"
		sed -E -f "$MOCKS/server.sed" "src/ServerScriptService/$name.lua"
		echo "  end)()"
		echo "end)"
		echo "print(\"load $name:\", ok_$name, err_$name or \"\")"
	done
	echo 'print("== boot Main.server ==")'
	echo 'local okMain, errMain = pcall(function()'
	sed -E -f "$MOCKS/server.sed" src/ServerScriptService/Main.server.lua
	echo 'end)'
	echo 'print("Main.server:", okMain, errMain or "")'
	cat <<'DRV'
print("== spawn errors ==", #spawnErrors)
for i, e in ipairs(spawnErrors) do print("  spawn[" .. i .. "]:", e) end
DRV
} > "$OUT2"
"$LUAU" "$OUT2"
