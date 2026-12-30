"""Model yükleme ve chunk bazlı çıkarım."""
from __future__ import annotations

import logging
import threading
import time
from dataclasses import dataclass, asdict
from typing import List, Sequence

import numpy as np
import torch

from .audio import LFCCExtractor, VoiceActivityDetector, chunk_audio, rms
from .config import MODEL_CONFIG, SERVICE_CONFIG
from .model import TwoStreamDeepfakeDetector

log = logging.getLogger("sesin_parmak_izi.engine")


@dataclass
class ChunkResult:
    index: int
    prob_real: float
    prob_fake: float
    label: str                 # "REAL" | "FAKE"
    attention_wav2vec: float
    attention_lfcc: float

    def to_dict(self) -> dict:
        return asdict(self)


def _resolve_device(requested: str) -> torch.device:
    if requested == "auto":
        return torch.device("cuda" if torch.cuda.is_available() else "cpu")
    return torch.device(requested)


class DetectorEngine:
    """Modeli bir kez yükler, thread-safe çıkarım sunar."""

    def __init__(self, model_path: str | None = None, device: str | None = None,
                 pretrained_backbone: bool = False):
        self.cfg = MODEL_CONFIG
        self.model_path = model_path or SERVICE_CONFIG.model_path
        self.device = _resolve_device(device or SERVICE_CONFIG.device)
        self._lock = threading.Lock()

        if SERVICE_CONFIG.torch_threads > 0:
            torch.set_num_threads(SERVICE_CONFIG.torch_threads)

        t0 = time.time()
        log.info("Model iskeleti kuruluyor (device=%s)...", self.device)
        self.model = TwoStreamDeepfakeDetector(
            config=self.cfg,
            wav2vec_model=self.cfg.WAV2VEC_MODEL,
            pretrained_backbone=pretrained_backbone,
        )

        log.info("Checkpoint yükleniyor: %s", self.model_path)
        checkpoint = torch.load(self.model_path, map_location="cpu", weights_only=False)
        state_dict = checkpoint.get("model_state_dict", checkpoint) if isinstance(checkpoint, dict) else checkpoint
        self.model.load_state_dict(state_dict, strict=True)   # eksik katman = hata
        self.model.to(self.device).eval()

        self.vad = VoiceActivityDetector()
        self.lfcc = LFCCExtractor(
            sr=self.cfg.SAMPLE_RATE, n_lfcc=self.cfg.N_LFCC, n_fft=self.cfg.N_FFT,
            hop_length=self.cfg.HOP_LENGTH, win_length=self.cfg.WIN_LENGTH,
            n_filters=self.cfg.N_FILTERS,
        )
        self.n_params = sum(p.numel() for p in self.model.parameters())
        self.load_seconds = time.time() - t0
        log.info("Model hazır: %.1f sn, %s parametre", self.load_seconds, f"{self.n_params:,}")

    # ------------------------------------------------------------------
    def predict_chunks(self, chunks: Sequence[np.ndarray], start_index: int = 0) -> List[ChunkResult]:
        """Hazır 4 sn'lik parçalar için REAL/FAKE olasılıkları."""
        if not chunks:
            return []
        results: List[ChunkResult] = []
        bs = max(1, SERVICE_CONFIG.batch_size)
        with self._lock, torch.inference_mode():
            for b0 in range(0, len(chunks), bs):
                batch = chunks[b0:b0 + bs]
                audio_t = torch.from_numpy(np.stack(batch).astype(np.float32)).to(self.device)
                lfcc_t = torch.from_numpy(
                    np.stack([self.lfcc.extract(c) for c in batch]).astype(np.float32)
                ).to(self.device)
                _, probs, attn = self.model(audio_t, lfcc_t)
                probs = probs.float().cpu().numpy()
                attn = attn.float().cpu().numpy()
                for k in range(len(batch)):
                    p_real, p_fake = float(probs[k, 0]), float(probs[k, 1])
                    results.append(ChunkResult(
                        index=start_index + b0 + k,
                        prob_real=p_real,
                        prob_fake=p_fake,
                        label="FAKE" if p_fake > p_real else "REAL",
                        attention_wav2vec=float(attn[k, 0]),
                        attention_lfcc=float(attn[k, 1]),
                    ))
        return results

    # ------------------------------------------------------------------
    def analyze_waveform(self, audio: np.ndarray, apply_vad: bool = True,
                         start_index: int = 0) -> List[ChunkResult]:
        """Tam bir kaydı VAD + chunk'lama + çıkarım zincirinden geçirir."""
        if audio.size == 0:
            return []
        speech = self.vad.detect_speech(audio, self.cfg.SAMPLE_RATE) if apply_vad else audio
        chunks = chunk_audio(speech, self.cfg.CHUNK_SAMPLES, overlap=0.5)
        chunks = [c for c in chunks if rms(c) >= SERVICE_CONFIG.silence_rms] or chunks[:1]
        return self.predict_chunks(chunks, start_index=start_index)

    # ------------------------------------------------------------------
    @staticmethod
    def aggregate(results: Sequence[ChunkResult]) -> dict:
        """Dosya bazlı nihai karar: tüm parçaların ortalaması (notebook ile aynı)."""
        if not results:
            return {"label": "UNKNOWN", "prob_real": 0.0, "prob_fake": 0.0,
                    "confidence": 0.0, "chunks": 0}
        pr = float(np.mean([r.prob_real for r in results]))
        pf = float(np.mean([r.prob_fake for r in results]))
        label = "FAKE" if pf > pr else "REAL"
        return {"label": label, "prob_real": pr, "prob_fake": pf,
                "confidence": max(pr, pf), "chunks": len(results)}


_engine: DetectorEngine | None = None
_engine_lock = threading.Lock()


def get_engine() -> DetectorEngine:
    global _engine
    if _engine is None:
        with _engine_lock:
            if _engine is None:
                _engine = DetectorEngine()
    return _engine
