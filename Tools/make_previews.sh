#!/bin/zsh
# Photographs every house of the catalogue in the simulator and puts the pictures into the asset catalogue.
# usage: make_previews.sh <simulator id> <Debug Bino.app> [house…]
set -e
device=$1; app=$2; shift 2
assets=${0:A:h}/../Bino/Resources/Assets.xcassets/Houses
[ $# -gt 0 ] && houses=($@) || houses=(tower sectional slab courtyard cascade corner club townhouses villa podium wave arch skyscraper glassHouse spiral)
work=$(mktemp -d)
xcrun simctl install $device $app
for house in $houses; do
  month=40; [[ $house == (skyscraper|glassHouse|spiral) ]] && month=90
  xcrun simctl launch --terminate-running-process $device com.komronnazarov.bino -portrait YES -type $house -month $month -mode project \
    -light "clear,random,facade,yard,630" -graphics ultra -theme day -hints "project,construction,sales,apartment" >/dev/null
  sleep 16
  xcrun simctl io $device screenshot $work/$house.png >/dev/null 2>&1
  width=$(sips -g pixelWidth $work/$house.png | tail -1 | awk '{print $2}')
  mkdir -p $assets/House-$house.imageset
  sips -c $width $width $work/$house.png --out $work/$house.png >/dev/null
  sips -Z 600 -s format jpeg -s formatOptions 82 $work/$house.png --out $assets/House-$house.imageset/$house.jpg >/dev/null
  print '{ "images" : [ { "filename" : "'$house'.jpg", "idiom" : "universal" } ], "info" : { "author" : "xcode", "version" : 1 } }' > $assets/House-$house.imageset/Contents.json
done
xcrun simctl terminate $device com.komronnazarov.bino
