#!/bin/zsh
# Jamf Pro extension attribute: installed Prefresh version (or "Not installed").
p="/Applications/Prefresh.app/Contents/Info.plist"
if [[ -f $p ]]; then
  echo "<result>$(/usr/bin/defaults read "$p" CFBundleShortVersionString)</result>"
else
  echo "<result>Not installed</result>"
fi
