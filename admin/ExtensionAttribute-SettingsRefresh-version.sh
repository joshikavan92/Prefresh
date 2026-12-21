#!/bin/zsh
# Jamf Pro extension attribute: installed Settings Refresh version (or "Not installed").
p="/Applications/Settings Refresh.app/Contents/Info.plist"
if [[ -f $p ]]; then
  echo "<result>$(/usr/bin/defaults read "$p" CFBundleShortVersionString)</result>"
else
  echo "<result>Not installed</result>"
fi
