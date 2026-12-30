#!/bin/bash
# Runs on GitHub's Mac: opens the built app on a simulator, signs in to the try-out site and pictures the main screens.
# All of it must fit in 36 minutes: what is wanted most comes first, and after the 34th minute what is left is passed over, so that the round never fails for being slow.
out=../out/pictures; mkdir -p $out; app=$(find build/Build/Products -name "Maqraa.app" | head -1); id=org.alerteqaa.maqraa; list=../out/launch.txt; : > $list
phone=$(xcrun simctl list devices available | grep -E "iPhone 16 \\(" | head -1 | grep -oE "[0-9A-F-]{36}")
xcrun simctl boot "$phone"; xcrun simctl bootstatus "$phone" -b > /dev/null; xcrun simctl install "$phone" "$app"
shot() { # role screen name seconds
  if [ $SECONDS -gt 2040 ]; then echo "$1-$3 passed over" >> $list; return; fi
  SIMCTL_CHILD_MQ_DEMO=$1 SIMCTL_CHILD_MQ_GO=$2 xcrun simctl launch --terminate-running-process "$phone" $id >> $list 2>&1; sleep ${4:-10}
  xcrun simctl io "$phone" screenshot "$out/$1-$3.png" > /dev/null 2>&1
  xcrun simctl spawn "$phone" launchctl list | grep -q $id && echo "$3 alive at $SECONDS" >> $list || echo "$3 CRASHED" >> $list
}
down() { SIMCTL_CHILD_MQ_DOWN=$1 shot $2 $3 $4 11; } # the same page further down
xcrun simctl launch "$phone" $id >> $list 2>&1; sleep 20; xcrun simctl io "$phone" screenshot $out/0-door.png > /dev/null 2>&1
shot 333333 /app first 32
# the student's inner pages, each with its low sky; then one rolled away and two at their foot
for s in times turns path khatma voice practice words session mirror month review quiz alerts; do shot 333333 /app/$s $s; done
down some 333333 /app/turns turns-down; down end 333333 /app/turns turns-end; down end 333333 /app/path path-end
SIMCTL_CHILD_MQ_STEP=tasmee shot 333333 /app/session session-heard 10
# what has no sky, the door of a meeting, the challenge, and the choice of his own shortcuts
for s in mushaf recite; do shot 333333 /app/$s $s; done; shot 333333 /app/live/h_kygw35x5xy7gb6knx3 room-door 14; SIMCTL_CHILD_MQ_GAME=order shot 333333 /app/challenge game-order 11; SIMCTL_CHILD_MQ_SHEET=tools shot 333333 /app tools 11
# the violet night, the least it needs
export SIMCTL_CHILD_MQ_SHADE=2; for s in path practice session; do shot 333333 /app/$s night-$s; done; shot 111111 /app/report night-report 16; export SIMCTL_CHILD_MQ_SHADE=0
# a girl's words
shot 555555 /app/practice practice 16; shot 555555 /app/times times
# the smallest phone still sold, before the staff's pages, so that there is always time for it
small=$(xcrun simctl list devices available | grep -E "iPhone SE \\(3rd" | head -1 | grep -oE "[0-9A-F-]{36}")
if [ -n "$small" ] && [ $SECONDS -lt 1500 ]; then
  big=$phone; xcrun simctl shutdown "$big"; phone=$small; xcrun simctl boot "$phone"; xcrun simctl bootstatus "$phone" -b > /dev/null; xcrun simctl install "$phone" "$app"
  shot 333333 /app/turns small-turns 32; for s in practice session khatma more; do shot 333333 /app/$s small-$s; done; shot 222222 /app/deck small-deck 16; shot 111111 /app/calendar small-calendar 16
  xcrun simctl shutdown "$phone"; phone=$big; xcrun simctl boot "$phone"; xcrun simctl bootstatus "$phone" -b > /dev/null
fi
shot 222222 /app today 20; for s in calendar students plan deck hours log letters; do shot 222222 /app/$s $s; done; shot 222222 /app/students/first student 11; down end 222222 /app/students/first student-end
shot 111111 /app today 18; for s in requests calendar people report board deck; do shot 111111 /app/$s $s; done; shot 111111 /app/people/first person 11
cp ~/Library/Logs/DiagnosticReports/Maqraa*.ips ../out/ 2>/dev/null; cat $list; ls $out | wc -l; echo "$SECONDS seconds"
! grep -q CRASHED $list
