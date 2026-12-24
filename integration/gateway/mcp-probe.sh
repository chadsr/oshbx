#!/usr/bin/env bash
# Speaks MCP over streamable HTTP to a gateway, with bash alone: the base image has no curl.
# usage: <url> <token> list
#        <url> <token> call <tool> [arguments]
# list prints the name of every tool. call prints what the tool gives back. Each argument is `key=value`
# with a JSON value, as `query="oshbx"`.
# Prints one line per tool, or the answer of the call, then `status N` with the last HTTP status.
set -euo pipefail

url=$1 token=$2 cmd=$3
rest=${url#*://}
hostport=${rest%%/*}
path=/${rest#*/}
host=${hostport%%:*}
port=${hostport##*:}
[[ "$hostport" == *:* ]] || port=80
STATUS="" SESSION="" BODY=""

finish() {
  echo "status ${STATUS:-0}"
  exit 0
}

# Puts the body of a POST of $1 in BODY, as the data lines of an event stream or as the JSON itself.
post() {
  local body=$1 out=""
  exec 3<>"/dev/tcp/$host/$port" || return 1
  {
    printf 'POST %s HTTP/1.1\r\nHost: %s\r\nContent-Type: application/json\r\n' "$path" "$hostport"
    printf 'Accept: application/json, text/event-stream\r\n'
    printf 'Authorization: Bearer %s\r\n' "$token"
    [[ -z "$SESSION" ]] || printf 'Mcp-Session-Id: %s\r\n' "$SESSION"
    [[ -z "${ORIGIN:-}" ]] || printf 'Origin: %s\r\n' "$ORIGIN"
    printf 'Content-Length: %s\r\nConnection: close\r\n\r\n' "${#body}"
    printf '%s' "$body"
  } >&3
  out="$(cat <&3)" || true
  exec 3>&- 3<&- || true
  STATUS="$(head -n 1 <<<"$out" | awk '{print $2}')"
  # A notification gets a 202 with no session header: the session the probe has stays.
  session="$(grep -i '^mcp-session-id:' <<<"$out" | head -n 1 | sed 's/^[^:]*: *//' | tr -d '\r')" || true
  [[ -z "$session" ]] || SESSION="$session"
  # The status line and the headers end at the first blank line.
  out="$(sed '1,/^\r$/d' <<<"$out")"
  if grep -q '^data:' <<<"$out"; then BODY="$(sed -n 's/^data: *//p' <<<"$out")"; else BODY="$out"; fi
}

id=0
# A request with an id, which the server answers.
request() {
  local method=$1 params=$2
  id=$((id + 1))
  post "{\"jsonrpc\":\"2.0\",\"id\":$id,\"method\":\"$method\",\"params\":$params}"
}

initialize='{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18",'
initialize+='"capabilities":{},"clientInfo":{"name":"oshbx-probe","version":"1"}}}'
post "$initialize" || {
  echo "cannot reach $url from here"
  STATUS=111
  finish
}
id=1
post '{"jsonrpc":"2.0","method":"notifications/initialized"}'
case "$cmd" in
list)
  # A tool object starts with its name, so each line that starts with one is a tool.
  request tools/list '{}'
  tr -d '\n\r' <<<"$BODY" | tr '{' '\n' | sed -n 's/^ *"name": *"\([^"]*\)".*/\1/p'
  ;;
call)
  tool=$4
  args=""
  shift 4
  for arg in "$@"; do args+="\"${arg%%=*}\":${arg#*=},"; done
  request tools/call "{\"name\":\"$tool\",\"arguments\":{${args%,}}}"
  printf '%s\n' "$BODY"
  ;;
esac
finish
