#!/bin/bash

set -euo pipefail

DRYRUN="${DRYRUN:-}"
changed_apps=()

# Compare current value and apply if different.
# Usage: apply <domain> <key> <type-flag> <value>
# type-flag: -bool, -int, -float, -string
apply() {
  local domain="$1" key="$2" type_flag="$3" value="$4"

  local current
  current="$(defaults read "$domain" "$key" 2> /dev/null || echo "")"

  # Normalize expected value to match `defaults read` output format
  local expected="$value"
  if [[ "$type_flag" == "-bool" ]]; then
    if [[ "$value" == "true" ]]; then
      expected="1"
    else
      expected="0"
    fi
  fi

  if [[ "$current" != "$expected" ]]; then
    if [[ -n "$DRYRUN" ]]; then
      echo "  [dryrun] $domain $key: '$current' -> '$expected'"
      return
    fi
    echo "  $domain $key: '$current' -> '$expected'"
    defaults write "$domain" "$key" "$type_flag" "$value"

    # Track which apps need restart
    local app
    case "$domain" in
      com.apple.dock) app="Dock" ;;
      com.apple.finder) app="Finder" ;;
      eu.exelban.Stats) app="Stats" ;;
      *) app="" ;;
    esac
    if [[ -n "$app" ]]; then
      # Deduplicate
      local already=false
      for a in "${changed_apps[@]+"${changed_apps[@]}"}"; do
        if [[ "$a" == "$app" ]]; then
          already=true
          break
        fi
      done
      if ! $already; then
        changed_apps+=("$app")
      fi
    fi
  fi
}

echo "Applying macOS defaults..."

# -- Trackpad --

# Fastest tracking speed (System Settings slider maximum)
apply NSGlobalDomain com.apple.trackpad.scaling -float 5.025641

# Tap to click
apply com.apple.AppleMultitouchTrackpad Clicking -bool true

# Look up & data detectors: three finger tap
apply NSGlobalDomain com.apple.trackpad.threeFingerTapGesture -int 2

# -- Dock --

# Smallest size
apply com.apple.dock tilesize -int 1

# Auto-hide
apply com.apple.dock autohide -bool true

# Disable bouncing animation on notifications
apply com.apple.dock no-bouncing -bool true

# -- Keyboard --

# Fastest key repeat
apply NSGlobalDomain KeyRepeat -int 2
apply NSGlobalDomain InitialKeyRepeat -int 15

# Disable smart quotes
apply NSGlobalDomain NSAutomaticQuoteSubstitutionEnabled -bool false

# Use F1, F2, etc. as standard function keys
apply NSGlobalDomain com.apple.keyboard.fnState -bool true

# -- Keyboard Shortcuts --

apply_symbolic_hotkey() {
  local hotkey_id="$1" desired="$2"
  local plist="$HOME/Library/Preferences/com.apple.symbolichotkeys.plist"
  local key_path=":AppleSymbolicHotKeys:${hotkey_id}:enabled"

  local current
  current="$(/usr/libexec/PlistBuddy -c "Print ${key_path}" "$plist" 2> /dev/null || echo "")"

  if [[ "$current" != "$desired" ]]; then
    if [[ -n "$DRYRUN" ]]; then
      echo "  [dryrun] symbolic hotkey $hotkey_id: '$current' -> '$desired'"
      return
    fi
    echo "  symbolic hotkey $hotkey_id: '$current' -> '$desired'"
    /usr/libexec/PlistBuddy -c "Set ${key_path} ${desired}" "$plist"
  fi
}

# Disable "Move focus to next window" (Cmd+@)
# On JIS keyboards, this shortcut conflicts with Cmd+[ in many apps.
# See: https://aotamasaki.hatenablog.com/entry/command_with_open_bracket_is_unavailable
apply_symbolic_hotkey 27 false # 27 = "Move focus to next window"

# Disable "Select the previous input source" (Ctrl+Space)
# Steals Ctrl+Space from editors/terminals.
apply_symbolic_hotkey 60 false # 60 = "Select the previous input source"

# -- Appearance --

# Empty items that have sat in the Trash for 30 days
apply com.apple.finder FXRemoveOldTrashItems -bool true

# Dark mode
apply NSGlobalDomain AppleInterfaceStyle -string Dark

# -- Menu Bar --

# Hide the Spotlight icon (Spotlight stores its menu bar state under com.apple.campo, not com.apple.Spotlight)
apply com.apple.campo "NSStatusItem VisibleCC Item-0" -bool false

# -- Stats --

apply eu.exelban.Stats CombinedModules -bool true
apply eu.exelban.Stats CombinedModules_spacing -string 8
apply eu.exelban.Stats CombinedModules_popup -bool false
apply eu.exelban.Stats CPU_state -bool true
apply eu.exelban.Stats RAM_state -bool true
apply eu.exelban.Stats Network_state -bool true
apply eu.exelban.Stats Disk_state -bool true
apply eu.exelban.Stats CPU_position -int 0
apply eu.exelban.Stats RAM_position -int 1
apply eu.exelban.Stats Network_position -int 2
apply eu.exelban.Stats Disk_position -int 3
apply eu.exelban.Stats Battery_position -int 4
apply eu.exelban.Stats CPU_widget -string bar_chart
apply eu.exelban.Stats CPU_bar_chart_color -string utilization
apply eu.exelban.Stats CPU_bar_chart_box -bool false
apply eu.exelban.Stats CPU_bar_chart_frame -bool true
apply eu.exelban.Stats CPU_bar_chart_label -bool true
apply eu.exelban.Stats CPU_usagePerCore -bool true
apply eu.exelban.Stats RAM_widget -string bar_chart
apply eu.exelban.Stats RAM_splitValue -bool true
apply eu.exelban.Stats RAM_updateInterval -int 5
apply eu.exelban.Stats Network_widget -string state,speed
apply eu.exelban.Stats Network_state_position -int 0
apply eu.exelban.Stats Network_speed_position -int 1
apply eu.exelban.Stats Network_speed_icon -string arrows
apply eu.exelban.Stats Disk_updateInterval -int 30
apply eu.exelban.Stats Battery_battery_additional -string percentageAndTime
apply eu.exelban.Stats Battery_battery_color -bool true
apply eu.exelban.Stats Battery_battery_hideAdditionalWhenFull -bool false

# -- Restart changed apps --

if [[ ${#changed_apps[@]} -gt 0 ]]; then
  restartable_apps=()
  restart_stats=false
  for app in "${changed_apps[@]}"; do
    if [[ "$app" == "Stats" ]]; then
      if ! osascript -e 'path to application "Stats"' > /dev/null 2>&1; then
        echo "Stats is not installed; skipping restart."
      elif ! pgrep -x Stats > /dev/null 2>&1; then
        echo "Stats is not running; skipping restart."
      else
        restart_stats=true
      fi
    else
      restartable_apps+=("$app")
    fi
  done
  if [[ ${#restartable_apps[@]} -gt 0 ]]; then
    echo "Restarting: ${restartable_apps[*]}"
    for app in "${restartable_apps[@]}"; do
      killall "$app" 2> /dev/null || true
    done
  fi
  if $restart_stats; then
    echo "Restarting: Stats"
    killall Stats 2> /dev/null || true
    while pgrep -x Stats > /dev/null 2>&1; do
      sleep 0.1
    done
    open -g -a Stats
  fi
else
  echo "No changes needed."
fi
