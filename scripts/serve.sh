#!/bin/bash
# llama-server on 127.0.0.1 with the exact Q4_0 Gemma 4 E2B. Extra arguments go to llama-server.
#   serve.sh [--draft] [args...]
set -euo pipefail
. "$(dirname "$0")/common.sh"
[ "$(bound)" != nvidia_rs ] || rs_env
D=(); if [ "${1:-}" = --draft ]; then shift; D=(-md "$MODELS/$DRAFT_FILE" --spec-type draft-mtp -ngld all --spec-draft-n-max 2); fi
exec "$LLAMA_DIR/build/bin/llama-server" -m "$MODELS/$MODEL_FILE" --host 127.0.0.1 --port "$PORT" -ngl 99 -c 8192 -fa 1 \
  --parallel 1 --reasoning off -ot "$OVERRIDE_TENSORS" "${D[@]}" "$@"
