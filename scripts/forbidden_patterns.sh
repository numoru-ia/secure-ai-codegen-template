#!/usr/bin/env bash
set -e
grep -nR --include=*.py --include=*.ts --include=*.go \
  -E '(except:\s*pass|console\.log\("DEBUG|print\("DEBUG)' \
  -- "$@" && {
    echo "❌ anti-patterns encontrados"
    exit 1
  } || true
