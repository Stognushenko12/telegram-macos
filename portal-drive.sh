#!/bin/bash
# Operates the GTK file dialog in a 1280x900 X session.
sleep 4
import -window root "$PORTAL_SHOTS/$1.png"
click() { xdotool mousemove "$1" "$2" click 1; sleep 0.8; }
case "$1" in
  open|open-after-loss) xdotool type --delay 40 "/"; sleep 1; xdotool key ctrl+a; xdotool type --delay 40 "$2/Отчёт №1.txt"; sleep 1; xdotool key Return ;;
  open-many) click 306 119; xdotool keydown shift; click 330 165; xdotool keyup shift; click 1137 855 ;;
  folder) click 1137 855 ;;
  save) xdotool key Return ;;
  dismiss) xdotool key Escape ;;
  service-loss) pkill -f xdg-desktop-portal ;;
esac
sleep 1.5; import -window root "$PORTAL_SHOTS/$1-after.png"
