"""Lazy Turkish speech-to-text for uploaded call recordings."""
from __future__ import annotations

import os
import threading

import numpy as np
import torch

from .config import SERVICE_CONFIG

_model = None
_model_lock = threading.Lock()
_infer_lock = threading.Lock()


def transcribe_turkish(audio: np.ndarray) -> str:
    """Transcribe 16 kHz mono float audio. Downloads Whisper weights on first use."""
    global _model
    if _model is None:
        with _model_lock:
            if _model is None:
                try:
                    import whisper
                except ImportError as exc:
                    raise RuntimeError(
                        "Whisper ASR kurulu değil. server/requirements.txt içindeki "
                        "openai-whisper bağımlılığını yükleyin."
                    ) from exc
                name = os.getenv("WHISPER_MODEL", "base")
                device = ("cuda" if torch.cuda.is_available()
                          and SERVICE_CONFIG.device != "cpu" else "cpu")
                _model = whisper.load_model(name, device=device)
    with _infer_lock:
        result = _model.transcribe(
            np.asarray(audio, dtype=np.float32),
            language="tr",
            fp16=next(_model.parameters()).device.type == "cuda",
            condition_on_previous_text=False,
            verbose=False,
        )
    return " ".join((result.get("text") or "").split())
