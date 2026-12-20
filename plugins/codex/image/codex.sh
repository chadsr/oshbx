#!/bin/sh
# The npm shim sets this root. Codex finds rg and the rest of its package through it.
export CODEX_MANAGED_PACKAGE_ROOT=/usr/local/lib/codex
# The profile gives the key as OPENAI_API_KEY. Codex reads CODEX_API_KEY.
[ "${CODEX_API_KEY:-}" = "" ] && [ "${OPENAI_API_KEY:-}" != "" ] && export CODEX_API_KEY="$OPENAI_API_KEY"
exec /usr/local/lib/codex/bin/codex "$@"
