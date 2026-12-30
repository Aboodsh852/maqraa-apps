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
down() { SIMCTL_CHILD_MQ_DOWN=$1 shot $2 $3 $4 13; } # the same page further down
shot 333333 /app first 40
# the student's inner pages, each with its low sky; then a few of them rolled away or at their foot
for s in times turns path khatma voice practice train review words quiz notebook session mirror ready find more me notices alerts month; do shot 333333 /app/$s $s 11; done
down some 333333 /app/turns turns-down; down end 333333 /app/turns turns-end; down end 333333 /app/path path-end; down end 333333 /app/times times-end; down end 333333 /app/me me-end
# what has no sky, the door of a meeting, and the challenge
for s in mushaf recite; do shot 333333 /app/$s $s 11; done; shot 333333 /app/live/h_kygw35x5xy7gb6knx3 room-door 20; SIMCTL_CHILD_MQ_GAME=order shot 333333 /app/challenge game-order 13
for s in practice times; do shot 555555 /app/$s $s 12; done
# the smallest phone still sold, before the staff's pages, so that there is always time for it
small=$(xcrun simctl list devices available | grep -E "iPhone SE \\(3rd" | head -1 | grep -oE "[0-9A-F-]{36}")
if [ -n "$small" ] && [ $SECONDS -lt 1500 ]; then
  big=$phone; xcrun simctl shutdown "$big"; phone=$small; xcrun simctl boot "$phone"; xcrun simctl bootstatus "$phone" -b > /dev/null; xcrun simctl install "$phone" "$app"
  shot 333333 /app/turns small-turns 45; for s in times khatma practice more; do shot 333333 /app/$s small-$s 12; done; shot 222222 /app/students small-students 14; shot 111111 /app/calendar small-calendar 14
  xcrun simctl shutdown "$phone"; phone=$big; xcrun simctl boot "$phone"; xcrun simctl bootstatus "$phone" -b > /dev/null
fi
shot 222222 /app today 22; for s in calendar students plan deck hours log questions letters lessons announce; do shot 222222 /app/$s $s 11; done; shot 222222 /app/students/first student 14; down end 222222 /app/students/first student-end
shot 111111 /app today 22; for s in requests calendar people report board deck letters automation; do shot 111111 /app/$s $s 12; done; shot 111111 /app/people/first person 14; down end 111111 /app/report report-end
export SIMCTL_CHILD_MQ_SHADE=2; for s in path khatma voice; do shot 333333 /app/$s night-$s 12; done; shot 111111 /app/report night-report 13
cp ~/Library/Logs/DiagnosticReports/Maqraa*.ips ../out/ 2>/dev/null; cat ../out/launch.txt; ls $out | wc -l
! grep -q CRASHED ../out/launch.txt
