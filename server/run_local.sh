#!/usr/bin/env bash
# sesin_parmak_izi çıkarım servisini yerelde başlatır (Linux/macOS).
set -euo pipefail

export MODEL_PATH="${MODEL_PATH:-models/TwoStream_complete.pth}"
export DEVICE="${DEVICE:-auto}"

echo "Model: $MODEL_PATH"
exec uvicorn app.main:app --host 0.0.0.0 --port "${PORT:-8000}" --workers 1
