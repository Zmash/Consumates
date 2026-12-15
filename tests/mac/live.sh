#!/bin/bash
# The real app on a real Mac against a stand-in for the game. Only for a throwaway machine: it uses the home folder.
# tests/mac/live.sh <app> <app built with Shots.cs> <folder for pictures>
set -uo pipefail
app="$(cd "$1" && pwd)"; shots="$2/Contents/MacOS/ConsumatesCompanion"; pictures="$3"
game="$HOME/Games/World of Warcraft/_forever_"; data="$game/ConsumatesCompanion"
failed=0
is() { if eval "$2"; then echo "ok    $1"; else echo "FAIL  $1"; failed=1; fi; }
tray() { pgrep -f "ConsumatesCompanion.*(--tray|--restarted)" >/dev/null; }
watcher() { pgrep -f "ConsumatesCompanion --watch" >/dev/null; }
companion() { pgrep -f "Contents/MacOS/ConsumatesCompanion" | while read -r p; do ps -o command= -p "$p" | grep -v -- --watch; done | grep -q .; }
play() { "$game/World of Warcraft.app/Contents/MacOS/World of Warcraft" & gamepid=$!; }

mkdir -p "$pictures" "$game/World of Warcraft.app/Contents/MacOS" "$game/WTF/Account/X/SavedVariables" "$data"
echo 'int main() { extern unsigned sleep(unsigned); sleep(900); return 0; }' > /tmp/game.c
cc -w -o "$game/World of Warcraft.app/Contents/MacOS/World of Warcraft" /tmp/game.c
echo '["sim"] = "SIM1;Test Shaman;ENHANCEMENT;Orc;56;05-053030310051212251-053;back=274612:0:0,chest=10070:8487:12723,feet=10846:0:0,finger1=276734:0:0,finger2=11862:0:0,hands=17007:0:0,head=10187:0:12723,legs=18298:8490:0,main_hand=13003:0:0,neck=19159:0:0,ranged=263412:0:0,shoulder=10228:0:12723,trinket1=20503:0:0,trinket2=19120:0:0,waist=16680:0:0,wrist=13135:0:0;13452:6:4,9206:6:4,13454:4:0,9155:0:4,250341:4:0,12217:12:6,250067:20:16,3824:8:8,13444:10:10,20520:10:10",' > "$game/WTF/Account/X/SavedVariables/Consumates.lua"
ditto "$app" "$data/Consumates Companion.app"

"$shots" setup; is "setup found the game and wrote the login item" "[ $? = 0 ]"
plutil -lint "$HOME/Library/LaunchAgents/com.zmash.consumates.companion.plist"; is "login item is valid" "[ $? = 0 ]"
sleep 2; is "watcher runs" watcher
pkill -f "ConsumatesCompanion --watch"; sleep 1
launchctl bootstrap "gui/$UID" "$HOME/Library/LaunchAgents/com.zmash.consumates.companion.plist"; sleep 4
is "macOS starts the watcher from the login item" watcher
is "no companion without the game" "! companion"
ps -o rss=,%cpu=,command= -p "$(pgrep -f 'ConsumatesCompanion --watch' | head -1)"

play; sleep 12
is "companion starts with the game" companion
screencapture -x "$pictures/live-tray.png"
kill $gamepid; sleep 5
for i in $(seq 80); do companion || break; sleep 5; done # it sims before it goes
is "companion closes after the game" "! companion"
is "watcher stays" watcher
cat "$data/log.txt"
is "the real sim ran" "grep -q 'Done: Test Shaman' '$data/log.txt'"
grep -oE 'base = [0-9.]+, Normal = [0-9.]+' "$game/Interface/AddOns/Consumates_Sim/Data.lua"

open "$app"; sleep 12 # by hand, from another place
is "opened by hand" companion
screencapture -x "$pictures/live-window.png"
open "$app"; sleep 4
is "only one at a time" "[ \$(pgrep -f 'Contents/MacOS/ConsumatesCompanion' | wc -l) -le 2 ]"
play; sleep 6; kill $gamepid; sleep 25
is "opened by hand it stays" companion
ps -axo pid,rss,command | grep "[M]acOS/ConsumatesCompanion"
is "nothing crashed" "! grep -q Crashed '$data/log.txt'"
pkill -f ConsumatesCompanion
launchctl bootout "gui/$UID/com.zmash.consumates.companion" 2>/dev/null
exit $failed
