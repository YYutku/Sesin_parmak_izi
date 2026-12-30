"""Görüşme boyunca ayrı tutulan ses yapaylığı ve metin içerik riskleri."""
from __future__ import annotations

import time
import uuid
from dataclasses import dataclass, field
from threading import Lock
from typing import Dict, List, Optional

from .config import SERVICE_CONFIG
from .engine import ChunkResult

LEVELS = ["BILGI_YOK", "DUSUK", "ORTA", "YUKSEK", "KRITIK"]

LEVEL_MESSAGES = {
    "BILGI_YOK": "Ses analiz ediliyor...",
    "DUSUK": "Şu ana kadar şüpheli bir durum yok.",
    "ORTA": "Seste yapay üretim izlerine rastlandı. Dikkatli olun.",
    "YUKSEK": "Bu ses büyük olasılıkla yapay zekâ ile üretildi. Kişisel bilgi veya para paylaşmayın.",
    "KRITIK": "Yüksek risk: ses yapay olarak üretilmiş görünüyor. Görüşmeyi sonlandırmanız önerilir.",
}


@dataclass
class RiskState:
    score: float = 0.0
    level: str = "BILGI_YOK"
    message: str = LEVEL_MESSAGES["BILGI_YOK"]
    should_warn: bool = False
    should_terminate: bool = False
    analyzed_chunks: int = 0
    speech_seconds: float = 0.0

    def to_dict(self) -> dict:
        return {
            "score": round(self.score, 1),
            "level": self.level,
            "message": self.message,
            "should_warn": self.should_warn,
            "should_terminate": self.should_terminate,
            "analyzed_chunks": self.analyzed_chunks,
            "speech_seconds": round(self.speech_seconds, 1),
        }


@dataclass
class CallSession:
    session_id: str = field(default_factory=lambda: uuid.uuid4().hex)
    created_at: float = field(default_factory=time.time)
    updated_at: float = field(default_factory=time.time)
    label: Optional[str] = None          # kullanıcının verdiği etiket (ör. numara maskesi)
    ewma: Optional[float] = None
    fake_probs: List[float] = field(default_factory=list)
    chunks: List[dict] = field(default_factory=list)
    transcript_segments: List[str] = field(default_factory=list)
    latest_transcript: str = ""
    fraud_content: Optional[dict] = None
    state: RiskState = field(default_factory=RiskState)

    # ------------------------------------------------------------------
    def update(self, results: List[ChunkResult], chunk_seconds: float = 2.0) -> RiskState:
        cfg = SERVICE_CONFIG
        for r in results:
            p = r.prob_fake
            self.fake_probs.append(p)
            self.ewma = p if self.ewma is None else (cfg.ewma_alpha * p + (1 - cfg.ewma_alpha) * self.ewma)
            self.chunks.append(r.to_dict())
            self.state.speech_seconds += chunk_seconds

        n = len(self.fake_probs)
        self.state.analyzed_chunks = n
        self.updated_at = time.time()

        if n == 0 or self.ewma is None:
            self.state.level, self.state.score = "BILGI_YOK", 0.0
            self.state.message = LEVEL_MESSAGES["BILGI_YOK"]
            self.state.should_warn = self.state.should_terminate = False
            return self.state

        # Az sayıda parçayla aşırı tepki vermemek için skoru kademeli aç.
        ramp = min(1.0, n / max(1, cfg.min_chunks_for_alert))
        score = 100.0 * float(self.ewma) * ramp
        self.state.score = max(0.0, min(100.0, score))

        if n < 2:
            level = "BILGI_YOK"
        elif self.state.score >= cfg.critical_threshold:
            level = "KRITIK"
        elif self.state.score >= cfg.warn_threshold:
            level = "YUKSEK"
        elif self.state.score >= 35.0:
            level = "ORTA"
        else:
            level = "DUSUK"

        self.state.level = level
        self.state.message = LEVEL_MESSAGES[level]
        self.state.should_warn = level in ("YUKSEK", "KRITIK") and n >= cfg.min_chunks_for_alert
        self.state.should_terminate = level == "KRITIK" and n >= cfg.min_chunks_for_alert
        return self.state

    # ------------------------------------------------------------------
    def summary(self) -> dict:
        probs = self.fake_probs
        mean_fake = sum(probs) / len(probs) if probs else 0.0
        fake_chunks = sum(1 for p in probs if p > 0.5)
        return {
            "session_id": self.session_id,
            "label": self.label,
            "started_at": self.created_at,
            "ended_at": self.updated_at,
            "duration_s": round(self.updated_at - self.created_at, 1),
            "analyzed_chunks": len(probs),
            "fake_chunk_ratio": round(fake_chunks / len(probs), 3) if probs else 0.0,
            "mean_prob_fake": round(mean_fake, 4),
            "peak_prob_fake": round(max(probs), 4) if probs else 0.0,
            "final_verdict": "FAKE" if mean_fake > 0.5 else "REAL",
            "risk": self.state.to_dict(),
            "transcript": " ".join(self.transcript_segments),
            "fraud_content": self.fraud_content,
            "behaviour_layer": "live_asr_tfidf" if self.fraud_content else "unavailable",
        }


class SessionStore:
    """Bellek içi oturum deposu. Ses verisi saklanmaz, yalnızca skorlar tutulur."""

    def __init__(self) -> None:
        self._sessions: Dict[str, CallSession] = {}
        self._lock = Lock()

    def create(self, label: Optional[str] = None) -> CallSession:
        self.purge()
        s = CallSession(label=label)
        with self._lock:
            self._sessions[s.session_id] = s
        return s

    def get(self, session_id: str) -> Optional[CallSession]:
        with self._lock:
            return self._sessions.get(session_id)

    def end(self, session_id: str) -> Optional[dict]:
        with self._lock:
            s = self._sessions.pop(session_id, None)
        return s.summary() if s else None

    def purge(self) -> int:
        now = time.time()
        ttl = SERVICE_CONFIG.session_ttl_s
        with self._lock:
            stale = [k for k, v in self._sessions.items() if now - v.updated_at > ttl]
            for k in stale:
                self._sessions.pop(k, None)
        return len(stale)

    def __len__(self) -> int:
        return len(self._sessions)


SESSIONS = SessionStore()
