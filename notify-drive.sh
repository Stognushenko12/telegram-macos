#!/bin/bash
case "$1" in
  count-reply) cat /tmp/reply-count ;;
  count-*) sleep 1; import -window root "$PORTAL_SHOTS/notify-${1#count-}.png"; dunstctl count displayed ;;
  click) xdotool mousemove 100 30; sleep 0.3; xdotool click 1 ;;
  restart) pkill -x dunst; sleep 1; dunst -conf /tmp/dunstrc >/tmp/dunst2.log 2>&1 & sleep 2 ;;
  reply-server) pkill -x dunst; sleep 1; python3 "$(dirname "$0")/reply-server.py" >/tmp/reply.log 2>&1 & sleep 2 ;;
  reply) pkill -USR1 -f reply-server.py; sleep 1 ;;
esac
