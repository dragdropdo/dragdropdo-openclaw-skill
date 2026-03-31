#!/usr/bin/env bash
#
# DragDropDo CLI helper — handles the presigned-URL upload flow and status polling.
# Used by the OpenClaw dragdropdo skill.
#
# Usage:
#   d3.sh upload <file_path>                   → prints file_key
#   d3.sh poll   <main_task_id> [timeout] [interval]  → prints final status JSON
#   d3.sh supported <ext> [action]             → prints supported operations
#
# Requires: curl, jq
# Environment: D3_API_KEY (required), D3_BASE_URL (optional, defaults to https://api.dragdropdo.com)

set -euo pipefail

BASE_URL="${D3_BASE_URL:-https://api.dragdropdo.com}"
API_KEY="${D3_API_KEY:?D3_API_KEY environment variable is required}"

die() { echo "ERROR: $*" >&2; exit 1; }

detect_mime() {
  local f="$1"
  if command -v file >/dev/null 2>&1; then
    file --mime-type -b "$f"
  else
    echo "application/octet-stream"
  fi
}

file_size() {
  local f="$1"
  if stat -c%s "$f" >/dev/null 2>&1; then
    stat -c%s "$f"
  else
    stat -f%z "$f"
  fi
}

# ── Upload ──────────────────────────────────────────────────────────────────

cmd_upload() {
  local file_path="${1:?Usage: d3.sh upload <file_path>}"
  [ -f "$file_path" ] || die "File not found: $file_path"

  local file_name
  file_name=$(basename "$file_path")
  local size
  size=$(file_size "$file_path")
  local mime
  mime=$(detect_mime "$file_path")

  local chunk=$((5 * 1024 * 1024))
  local parts=$(( (size + chunk - 1) / chunk ))
  [ "$parts" -lt 1 ] && parts=1
  [ "$parts" -gt 100 ] && parts=100

  local init
  init=$(curl -sf -X POST "${BASE_URL}/api/v1/initiate-upload" \
    -H "Content-Type: application/json" \
    -H "Authorization: Bearer ${API_KEY}" \
    -d "{\"file_name\":$(jq -Rn --arg v "$file_name" '$v'),\"size\":${size},\"mime_type\":$(jq -Rn --arg v "$mime" '$v'),\"parts\":${parts}}") \
    || die "initiate-upload request failed"

  local file_key upload_id object_name
  file_key=$(echo "$init" | jq -r '.data.file_key // empty')
  upload_id=$(echo "$init" | jq -r '.data.upload_id // empty')
  object_name=$(echo "$init" | jq -r '.data.object_name // empty')
  [ -n "$file_key" ] || die "initiate-upload returned no file_key: $init"

  local chunk_per_part=$(( (size + parts - 1) / parts ))
  local etags_json="["

  for (( i=0; i<parts; i++ )); do
    local offset=$((i * chunk_per_part))
    local len=$chunk_per_part
    if [ $((offset + len)) -gt "$size" ]; then
      len=$((size - offset))
    fi

    local url
    url=$(echo "$init" | jq -r ".data.presigned_urls[$i]")

    local headers
    headers=$(dd if="$file_path" bs=1 skip="$offset" count="$len" 2>/dev/null \
      | curl -s -X PUT -H "Content-Type: ${mime}" --data-binary @- -D - -o /dev/null "$url")

    local etag
    etag=$(echo "$headers" | grep -i '^etag:' | head -1 | sed 's/[^"]*"\([^"]*\)".*/\1/' | tr -d '\r\n')
    [ -n "$etag" ] || die "No ETag for part $((i+1))"

    [ $i -gt 0 ] && etags_json+=","
    etags_json+="{\"etag\":\"${etag}\",\"part_number\":$((i+1))}"
  done

  etags_json+="]"

  curl -sf -X POST "${BASE_URL}/api/v1/complete-upload" \
    -H "Content-Type: application/json" \
    -H "Authorization: Bearer ${API_KEY}" \
    -d "{\"file_key\":\"${file_key}\",\"upload_id\":\"${upload_id}\",\"object_name\":\"${object_name}\",\"parts\":${etags_json}}" \
    >/dev/null || die "complete-upload request failed"

  echo "$file_key"
}

# ── Poll ────────────────────────────────────────────────────────────────────

cmd_poll() {
  local task_id="${1:?Usage: d3.sh poll <main_task_id> [timeout_s] [interval_s]}"
  local timeout="${2:-300}"
  local interval="${3:-3}"
  local elapsed=0

  while [ "$elapsed" -lt "$timeout" ]; do
    local resp
    resp=$(curl -sf -X GET "${BASE_URL}/api/v1/status/${task_id}" \
      -H "Authorization: Bearer ${API_KEY}") \
      || die "status request failed"

    local status
    status=$(echo "$resp" | jq -r '(.data.operation_status // .operation_status // "unknown") | ascii_downcase')

    if [ "$status" = "completed" ] || [ "$status" = "failed" ]; then
      echo "$resp" | jq '.'
      [ "$status" = "completed" ] && return 0 || return 1
    fi

    sleep "$interval"
    elapsed=$((elapsed + interval))
  done

  die "Timed out after ${timeout}s waiting for task ${task_id}"
}

# ── Supported Operation ─────────────────────────────────────────────────────

cmd_supported() {
  local ext="${1:?Usage: d3.sh supported <ext> [action]}"
  local action="${2:-}"

  local body="{\"ext\":\"${ext}\"}"
  [ -n "$action" ] && body="{\"ext\":\"${ext}\",\"action\":\"${action}\"}"

  curl -sf -X POST "${BASE_URL}/api/v1/supported-operation" \
    -H "Content-Type: application/json" \
    -H "Authorization: Bearer ${API_KEY}" \
    -d "$body" | jq '.'
}

# ── Dispatch ────────────────────────────────────────────────────────────────

case "${1:-}" in
  upload)    shift; cmd_upload "$@" ;;
  poll)      shift; cmd_poll "$@" ;;
  supported) shift; cmd_supported "$@" ;;
  *)
    echo "DragDropDo CLI helper" >&2
    echo "" >&2
    echo "Usage:" >&2
    echo "  d3.sh upload <file_path>                        Upload a file, print file_key" >&2
    echo "  d3.sh poll <main_task_id> [timeout_s] [int_s]   Poll until done, print result" >&2
    echo "  d3.sh supported <ext> [action]                  Check supported operations" >&2
    exit 1
    ;;
esac
