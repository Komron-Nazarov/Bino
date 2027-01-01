#!/bin/zsh
# Makes the build number the count of commits, so every saved version has a larger one.
# Run before a release build: Tools/set_build_number.sh
cd "${0:A:h}/.." || exit 1
number=$(($(git rev-list --count HEAD) + 1))
sed -i '' "s/CURRENT_PROJECT_VERSION = [0-9]*;/CURRENT_PROJECT_VERSION = $number;/" Bino.xcodeproj/project.pbxproj
echo "Build $number"
