#!/usr/bin/env bash
# Хостовый конец моста уведомлений OpenCode. Запускается systemd на каждое
# соединение к opencode-notify.sock: одна JSON-строка на stdin, аргумент —
# файл звука. Текст из клетки недоверенный: режем управляющие символы, длину и
# передаём значения в notify-send только как аргументы.
set -euo pipefail

soundFile=${1:?usage: opencode-notify-bridge <sound-file>}

# systemd --user обычно прокидывает адрес шины, но не полагаемся на это.
export DBUS_SESSION_BUS_ADDRESS="${DBUS_SESSION_BUS_ADDRESS:-unix:path=${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/bus}"

# Одно сообщение на соединение, всё остальное — мусор.
IFS= read -r line || exit 0
[ "${#line}" -le 4096 ] || exit 0

notify=$(jq -r 'if .notify == false then "0" else "1" end' <<<"$line") || exit 0
sound=$(jq -r 'if .sound == false then "0" else "1" end' <<<"$line") || exit 0

title=$(jq -r '
  if (.title | type) == "string"
  then (.title | gsub("[[:cntrl:]]"; " ") | [scan("\\S+")] | join(" ") | .[0:200])
  else "OpenCode"
  end' <<<"$line") || exit 0
message=$(jq -r '
  if (.message | type) == "string"
  then (.message | gsub("[[:cntrl:]]"; " ") | [scan("\\S+")] | join(" ") | .[0:500])
  else ""
  end' <<<"$line") || exit 0

[ -n "$title" ] || title="OpenCode"

if [ "$notify" = "1" ]; then
  if ! timeout 5 notify-send -a OpenCode -i dialog-information "$title" "$message"; then
    echo "opencode-notify: notify-send failed" >&2
  fi
fi
if [ "$sound" = "1" ]; then
  if ! timeout 5 pw-play --volume 0.4 "$soundFile" >/dev/null; then
    echo "opencode-notify: pw-play failed" >&2
  fi
fi
