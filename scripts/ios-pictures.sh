#!/bin/bash
# Runs on GitHub's Mac: opens the built app on a simulator, signs in to the try-out site and pictures the main screens.
out=../out/pictures; mkdir -p $out; app=$(find build/Build/Products -name "Maqraa.app" | head -1); id=org.alerteqaa.maqraa
phone=$(xcrun simctl list devices available | grep -E "iPhone 16 \\(" | head -1 | grep -oE "[0-9A-F-]{36}")
xcrun simctl boot "$phone"; xcrun simctl bootstatus "$phone" -b > /dev/null; xcrun simctl install "$phone" "$app"
shot() { # role screen name
  xcrun simctl terminate "$phone" $id 2>/dev/null
  SIMCTL_CHILD_MQ_DEMO=$1 SIMCTL_CHILD_MQ_GO=$2 xcrun simctl launch "$phone" $id >> ../out/launch.txt 2>&1; sleep ${4:-14}
  xcrun simctl io "$phone" screenshot "$out/$1-$3.png" > /dev/null 2>&1
  xcrun simctl spawn "$phone" launchctl list | grep -q $id && echo "$3 alive" >> ../out/launch.txt || echo "$3 CRASHED" >> ../out/launch.txt
}
xcrun simctl launch "$phone" $id > ../out/launch.txt 2>&1; sleep 25; xcrun simctl io "$phone" screenshot $out/0-door.png > /dev/null 2>&1
shot 333333 /app first 40; for s in session recite khatma path mushaf times practice notices me more alerts mirror voice season ready find turns; do shot 333333 /app/$s $s 11; done; shot 333333 /app/live/h_kygw35x5xy7gb6knx3 room-door 20
# the home further down, its skies, the four tools being chosen, and the questions of the challenge
for d in nudge some end; do SIMCTL_CHILD_MQ_DOWN=$d shot 333333 /app home-$d 13; done; for h in dawn day dusk; do SIMCTL_CHILD_MQ_HOUR=$h shot 333333 /app sky-$h 10; done; SIMCTL_CHILD_MQ_SHEET=tools shot 333333 /app tools 13
for k in order fill next end; do SIMCTL_CHILD_MQ_GAME=$k shot 333333 /app/challenge game-$k 13; done
shot 555555 /app girl 22; SIMCTL_CHILD_MQ_DOWN=end shot 555555 /app girl-end 13
shot 222222 /app today 22; SIMCTL_CHILD_MQ_DOWN=end shot 222222 /app today-end 13; for s in deck calendar students plan log hours letters season; do shot 222222 /app/$s $s 11; done; SIMCTL_CHILD_MQ_ASK="انقل لقاء أنس إلى الغد الساعة ٧ مساءً" shot 222222 /app/students helper 16
shot 111111 /app today 22; SIMCTL_CHILD_MQ_DOWN=end shot 111111 /app today-end 13; for s in deck requests calendar people report automation letters board; do shot 111111 /app/$s $s 11; done
# the smallest phone still sold, while there is time for it
small=$(xcrun simctl list devices available | grep -E "iPhone SE \\(3rd" | head -1 | grep -oE "[0-9A-F-]{36}")
if [ -n "$small" ] && [ $SECONDS -lt 1500 ]; then
  big=$phone; xcrun simctl shutdown "$big"; phone=$small; xcrun simctl boot "$phone"; xcrun simctl bootstatus "$phone" -b > /dev/null; xcrun simctl install "$phone" "$app"
  shot 333333 /app small 45; SIMCTL_CHILD_MQ_DOWN=end shot 333333 /app small-end 13; SIMCTL_CHILD_MQ_GAME=order shot 333333 /app/challenge small-game 13
  xcrun simctl shutdown "$phone"; phone=$big; xcrun simctl boot "$phone"; xcrun simctl bootstatus "$phone" -b > /dev/null
fi
export SIMCTL_CHILD_MQ_SHADE=2; shot 333333 /app night 24; SIMCTL_CHILD_MQ_DOWN=end shot 333333 /app night-end 13; SIMCTL_CHILD_MQ_GAME=order shot 333333 /app/challenge night-game 13; shot 333333 /app/mushaf night-mushaf 14
cp ~/Library/Logs/DiagnosticReports/Maqraa*.ips ../out/ 2>/dev/null; cat ../out/launch.txt; ls $out | wc -l
! grep -q CRASHED ../out/launch.txt
