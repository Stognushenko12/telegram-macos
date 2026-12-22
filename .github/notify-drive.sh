#!/bin/bash
# Counts, clicks and restarts dunst in an X session.
case "$1" in
  count-*) sleep 1; import -window root "$PORTAL_SHOTS/notify-${1#count-}.png"; dunstctl count displayed ;;
  click) xdotool mousemove 100 30; sleep 0.3; xdotool click 1 ;;
  restart) pkill -x dunst; sleep 1; dunst -conf /tmp/dunstrc >/tmp/dunst2.log 2>&1 & sleep 2 ;;
esac
