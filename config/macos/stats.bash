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

restart_stats() {
  if ! pgrep -x Stats > /dev/null 2>&1; then
    echo "Stats is not running; skipping restart."
    return
  fi

  echo "Restarting: Stats"
  killall Stats 2> /dev/null || true
  while pgrep -x Stats > /dev/null 2>&1; do
    sleep 0.1
  done
  open -g -a Stats
}
