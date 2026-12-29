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
shot 333333 /app first 40; for s in times mushaf turns train practice me; do shot 333333 /app/$s $s; done; shot 333333 /app today; shot 333333 /app/notices notices; shot 333333 /app/live/h_kygw35x5xy7gb6knx3 room-door 25
shot 222222 /app today 25; for s in calendar students plan hours log; do shot 222222 /app/$s $s; done
shot 111111 /app today 25; for s in requests calendar people report automation; do shot 111111 /app/$s $s; done
cp ~/Library/Logs/DiagnosticReports/Maqraa*.ips ../out/ 2>/dev/null; cat ../out/launch.txt; ls $out | wc -l
! grep -q CRASHED ../out/launch.txt
