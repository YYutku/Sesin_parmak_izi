"""Servis konfigürasyonu — ortam değişkenleriyle ezilebilir."""
from __future__ import annotations

import os
from dataclasses import dataclass, field


def _env_float(key: str, default: float) -> float:
    try:
        return float(os.getenv(key, default))
    except (TypeError, ValueError):
        return default


def _env_int(key: str, default: int) -> int:
    try:
        return int(os.getenv(key, default))
    except (TypeError, ValueError):
        return default


@dataclass
class ModelConfig:
    """Checkpoint'in beklediği hiperparametreler — DEĞİŞTİRMEYİN."""

    SAMPLE_RATE: int = 16000
    CHUNK_DURATION: int = 4
    N_LFCC: int = 60
    N_FFT: int = 512
    HOP_LENGTH: int = 160
    WIN_LENGTH: int = 400
    N_FILTERS: int = 128
    HIDDEN_DIM: int = 256
    DROPOUT: float = 0.5
    NUM_CLASSES: int = 2
    WAV2VEC_MODEL: str = "facebook/wav2vec2-xls-r-300m"

    @property
    def CHUNK_SAMPLES(self) -> int:
        return self.SAMPLE_RATE * self.CHUNK_DURATION


@dataclass
class ServiceConfig:
    model_path: str = field(default_factory=lambda: os.getenv("MODEL_PATH", "models/TwoStream_complete.pth"))
    device: str = field(default_factory=lambda: os.getenv("DEVICE", "auto"))
    api_key: str | None = field(default_factory=lambda: os.getenv("API_KEY") or None)
    batch_size: int = field(default_factory=lambda: _env_int("BATCH_SIZE", 8))
    torch_threads: int = field(default_factory=lambda: _env_int("TORCH_THREADS", 0))
    max_upload_mb: int = field(default_factory=lambda: _env_int("MAX_UPLOAD_MB", 25))
    session_ttl_s: int = field(default_factory=lambda: _env_int("SESSION_TTL_S", 1800))

    # Risk eşikleri (0-100). Arayüzdeki renkler ve uyarılar bunlara bağlı.
    warn_threshold: float = field(default_factory=lambda: _env_float("WARN_THRESHOLD", 60.0))
    critical_threshold: float = field(default_factory=lambda: _env_float("CRITICAL_THRESHOLD", 80.0))
    # Üstel ağırlıklı ortalama katsayısı: büyük değer = son parçalara daha duyarlı.
    ewma_alpha: float = field(default_factory=lambda: _env_float("EWMA_ALPHA", 0.35))
    # Bu sayıda parça analiz edilmeden yüksek seviye uyarı verilmez (yanlış alarm koruması).
    min_chunks_for_alert: int = field(default_factory=lambda: _env_int("MIN_CHUNKS_FOR_ALERT", 3))
    # Bu RMS değerinin altındaki parçalar "sessizlik" sayılır ve modele gönderilmez.
    silence_rms: float = field(default_factory=lambda: _env_float("SILENCE_RMS", 0.005))


MODEL_CONFIG = ModelConfig()
SERVICE_CONFIG = ServiceConfig()
