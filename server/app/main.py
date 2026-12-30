"""sesin_parmak_izi çıkarım servisi — FastAPI.

Uç noktalar
-----------
GET  /health                         servis + model durumu
POST /v1/analyze                     tek ses dosyası (wav/mp3/m4a) -> REAL/FAKE raporu
POST /v1/sessions                    görüşme oturumu başlatır
POST /v1/sessions/{id}/segments      oturuma ses parçası ekler -> güncel risk
GET  /v1/sessions/{id}               oturumun güncel durumu
POST /v1/sessions/{id}/end           oturumu kapatır -> özet
WS   /v1/stream?session_id=...       canlı PCM akışı -> her parçada risk güncellemesi

Canlı akış protokolü: istemci 16 kHz, mono, 16-bit little-endian ham PCM
ikili çerçeveler gönderir; sunucu 4 sn'lik ses pencereleri için risk ve 10
sn'lik konuşma pencereleri için metin/dolandırıcılık güncellemesi yollar.
Metin olarak "end" gönderilirse kalan pencere işlenip özet dönülür.
"""
from __future__ import annotations

import asyncio
import logging
import time
from typing import Optional

import numpy as np
from fastapi import (Depends, FastAPI, File, Form, Header, HTTPException, Query,
                     UploadFile, WebSocket, WebSocketDisconnect)
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from pydantic import BaseModel

from .audio import decode_audio, pcm16_to_float, rms
from .asr import transcribe_turkish
from .config import MODEL_CONFIG, SERVICE_CONFIG
from .engine import DetectorEngine, get_engine
from .fraud import get_fraud_detector
from .risk import SESSIONS, CallSession

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s | %(message)s")
log = logging.getLogger("sesin_parmak_izi.api")

app = FastAPI(
    title="sesin_parmak_izi Deepfake Ses Tespiti API",
    version="1.0.0",
    description="Two-Stream (Wav2Vec2 XLS-R + LFCC/LCNN) sentetik ses tespiti servisi.",
)
app.add_middleware(
    CORSMiddleware, allow_origins=["*"], allow_methods=["*"], allow_headers=["*"]
)

START_TIME = time.time()


# ----------------------------------------------------------------------
# Kimlik doğrulama (opsiyonel; API_KEY ortam değişkeni tanımlıysa zorunlu)
# ----------------------------------------------------------------------
def require_key(x_api_key: Optional[str] = Header(default=None)) -> None:
    if SERVICE_CONFIG.api_key and x_api_key != SERVICE_CONFIG.api_key:
        raise HTTPException(status_code=401, detail="Geçersiz API anahtarı")


# ----------------------------------------------------------------------
# Modeller
# ----------------------------------------------------------------------
class SessionCreate(BaseModel):
    label: Optional[str] = None


class SessionCreated(BaseModel):
    session_id: str
    chunk_duration_s: int
    sample_rate: int
    warn_threshold: float
    critical_threshold: float


# ----------------------------------------------------------------------
@app.on_event("startup")
def _warmup() -> None:
    """Modeli ilk istekten önce yükle; ilk çağrının gecikmesini sıfırla."""
    try:
        eng = get_engine()
        eng.predict_chunks([np.zeros(MODEL_CONFIG.CHUNK_SAMPLES, dtype=np.float32)])
        log.info("Isınma turu tamam.")
    except Exception as exc:  # pragma: no cover
        log.exception("Model yüklenemedi: %s", exc)


@app.get("/health")
def health() -> JSONResponse:
    loaded = False
    info: dict = {}
    try:
        eng = get_engine()
        loaded = True
        info = {
            "device": str(eng.device),
            "parameters": eng.n_params,
            "load_seconds": round(eng.load_seconds, 1),
            "model_path": eng.model_path,
        }
    except Exception as exc:
        info = {"error": str(exc)}
    return JSONResponse({
        "status": "ok" if loaded else "model_unavailable",
        "uptime_s": round(time.time() - START_TIME, 1),
        "active_sessions": len(SESSIONS),
        "sample_rate": MODEL_CONFIG.SAMPLE_RATE,
        "chunk_duration_s": MODEL_CONFIG.CHUNK_DURATION,
        "model": info,
    })


# ----------------------------------------------------------------------
@app.post("/v1/analyze", dependencies=[Depends(require_key)])
async def analyze_file(file: UploadFile = File(...)) -> JSONResponse:
    raw = await file.read()
    limit = SERVICE_CONFIG.max_upload_mb * 1024 * 1024
    if len(raw) > limit:
        raise HTTPException(413, f"Dosya {SERVICE_CONFIG.max_upload_mb} MB sınırını aşıyor")
    if not raw:
        raise HTTPException(400, "Boş dosya")

    eng = get_engine()
    t0 = time.time()
    try:
        audio = await asyncio.to_thread(decode_audio, raw, MODEL_CONFIG.SAMPLE_RATE)
    except Exception as exc:
        raise HTTPException(400, f"Ses dosyası çözülemedi: {exc}") from exc

    results = await asyncio.to_thread(eng.analyze_waveform, audio)
    verdict = DetectorEngine.aggregate(results)
    return JSONResponse({
        "filename": file.filename,
        "duration_s": round(len(audio) / MODEL_CONFIG.SAMPLE_RATE, 2),
        "verdict": verdict,
        "risk_score": round(100.0 * verdict["prob_fake"], 1),
        "chunks": [r.to_dict() for r in results],
        "inference_s": round(time.time() - t0, 2),
    })


@app.post("/v1/analyze/transcript", dependencies=[Depends(require_key)])
async def analyze_transcript(text: str = Form(...)) -> JSONResponse:
    """Metin dökümündeki dolandırıcılık içeriği riskini puanlar."""
    if not text.strip():
        raise HTTPException(400, "Konuşma dökümü boş")
    try:
        detector = get_fraud_detector()
        result = await asyncio.to_thread(detector.predict, text)
    except FileNotFoundError as exc:
        raise HTTPException(503, str(exc)) from exc
    except ValueError as exc:
        raise HTTPException(400, str(exc)) from exc
    return JSONResponse({**result, "meaning": "Metin içeriği riski; arayan kişinin kimliğine dair hüküm değildir."})


@app.post("/v1/analyze/multimodal", dependencies=[Depends(require_key)])
async def analyze_multimodal(file: UploadFile = File(...), transcript: str | None = Form(default=None)) -> JSONResponse:
    """Ses ve metin riskini döndürür; metin verilmemişse Whisper ile Türkçe döküm üretir."""
    raw = await file.read()
    limit = SERVICE_CONFIG.max_upload_mb * 1024 * 1024
    if len(raw) > limit:
        raise HTTPException(413, f"Dosya {SERVICE_CONFIG.max_upload_mb} MB sınırını aşıyor")
    if not raw:
        raise HTTPException(400, "Boş ses dosyası")
    try:
        audio = await asyncio.to_thread(decode_audio, raw, MODEL_CONFIG.SAMPLE_RATE)
    except Exception as exc:
        raise HTTPException(400, f"Ses dosyası çözülemedi: {exc}") from exc
    transcript_source = "manual"
    if not transcript or not transcript.strip():
        try:
            transcript = await asyncio.to_thread(transcribe_turkish, audio)
            transcript_source = "whisper"
        except Exception as exc:
            raise HTTPException(503, f"Türkçe konuşma dökümü üretilemedi: {exc}") from exc
    if not transcript.strip():
        raise HTTPException(422, "Ses kaydında anlaşılır konuşma bulunamadı")
    try:
        detector = get_fraud_detector()
        fraud = await asyncio.to_thread(detector.predict, transcript)
    except FileNotFoundError as exc:
        raise HTTPException(503, str(exc)) from exc
    except ValueError as exc:
        raise HTTPException(400, str(exc)) from exc
    eng = get_engine()
    started = time.time()
    chunks = await asyncio.to_thread(eng.analyze_waveform, audio)
    verdict = DetectorEngine.aggregate(chunks)
    return JSONResponse({
        "filename": file.filename,
        "duration_s": round(len(audio) / MODEL_CONFIG.SAMPLE_RATE, 2),
        "transcript": transcript,
        "transcript_source": transcript_source,
        "deepfake": {"verdict": verdict, "risk_score": round(100 * verdict["prob_fake"], 1),
                     "chunks": [r.to_dict() for r in chunks]},
        "fraud_content": fraud,
        "combined_verdict": "SEPARATE_SIGNALS_REVIEW_BOTH",
        "meaning": "Ses yapaylığı ve konuşma içeriği ayrı modellerle ölçülür; tek bir olasılıkta birleştirilmemiştir.",
        "inference_s": round(time.time() - started, 2),
    })


# ----------------------------------------------------------------------
@app.post("/v1/sessions", response_model=SessionCreated, dependencies=[Depends(require_key)])
def start_session(body: SessionCreate | None = None) -> SessionCreated:
    session = SESSIONS.create(label=(body.label if body else None))
    return SessionCreated(
        session_id=session.session_id,
        chunk_duration_s=MODEL_CONFIG.CHUNK_DURATION,
        sample_rate=MODEL_CONFIG.SAMPLE_RATE,
        warn_threshold=SERVICE_CONFIG.warn_threshold,
        critical_threshold=SERVICE_CONFIG.critical_threshold,
    )


def _require_session(session_id: str) -> CallSession:
    session = SESSIONS.get(session_id)
    if session is None:
        raise HTTPException(404, "Oturum bulunamadı veya zaman aşımına uğradı")
    return session


@app.get("/v1/sessions/{session_id}", dependencies=[Depends(require_key)])
def session_state(session_id: str) -> JSONResponse:
    session = _require_session(session_id)
    return JSONResponse({"session_id": session_id, "risk": session.state.to_dict(),
                         "chunks": session.chunks[-20:]})


@app.post("/v1/sessions/{session_id}/segments", dependencies=[Depends(require_key)])
async def push_segment(session_id: str, file: UploadFile = File(...)) -> JSONResponse:
    """Kısa bir ses parçasını oturuma ekler (WebSocket kullanılamadığında yedek yol)."""
    session = _require_session(session_id)
    raw = await file.read()
    if not raw:
        raise HTTPException(400, "Boş parça")
    eng = get_engine()
    try:
        audio = await asyncio.to_thread(decode_audio, raw, MODEL_CONFIG.SAMPLE_RATE)
    except Exception as exc:
        raise HTTPException(400, f"Ses parçası çözülemedi: {exc}") from exc

    results = await asyncio.to_thread(
        eng.analyze_waveform, audio, True, len(session.fake_probs)
    )
    state = session.update(results)
    return JSONResponse({
        "session_id": session_id,
        "risk": state.to_dict(),
        "new_chunks": [r.to_dict() for r in results],
    })


@app.post("/v1/sessions/{session_id}/end", dependencies=[Depends(require_key)])
def end_session(session_id: str) -> JSONResponse:
    summary = SESSIONS.end(session_id)
    if summary is None:
        raise HTTPException(404, "Oturum bulunamadı")
    return JSONResponse(summary)


# ----------------------------------------------------------------------
# Canlı akış
# ----------------------------------------------------------------------
class StreamBuffer:
    """Gelen PCM'i 4 sn'lik, %50 örtüşmeli parçalara dönüştüren halka tampon."""

    def __init__(self, chunk_samples: int, overlap: float = 0.5):
        self.chunk_samples = chunk_samples
        self.hop = int(chunk_samples * (1 - overlap))
        self.buffer = np.zeros(0, dtype=np.float32)

    def push(self, samples: np.ndarray) -> list[np.ndarray]:
        self.buffer = np.concatenate([self.buffer, samples])
        out: list[np.ndarray] = []
        while len(self.buffer) >= self.chunk_samples:
            out.append(self.buffer[:self.chunk_samples].copy())
            self.buffer = self.buffer[self.hop:]
        return out

    def flush(self) -> list[np.ndarray]:
        """Görüşme biterken kalan kısmı (yeterince uzunsa) sıfırla doldurup döndürür."""
        if len(self.buffer) >= self.chunk_samples // 2:
            pad = np.pad(self.buffer, (0, self.chunk_samples - len(self.buffer)))
            self.buffer = np.zeros(0, dtype=np.float32)
            return [pad.astype(np.float32)]
        self.buffer = np.zeros(0, dtype=np.float32)
        return []


def _transcribe_and_score(audio: np.ndarray, session: CallSession) -> dict:
    """Transcribe one live interval and score the latest five intervals."""
    transcript = transcribe_turkish(audio).strip()
    if transcript:
        session.latest_transcript = transcript
        session.transcript_segments.append(transcript)
        context = " ".join(session.transcript_segments[-5:])
        session.fraud_content = get_fraud_detector().predict(context)
    return {
        "transcript": transcript,
        "fraud_content": session.fraud_content,
    }


class TranscriptBuffer:
    """Collect exact-duration audio windows for periodic live transcription."""

    def __init__(self, window_samples: int):
        self.window_samples = window_samples
        self.buffer = np.zeros(0, dtype=np.float32)

    def push(self, samples: np.ndarray) -> list[np.ndarray]:
        if samples.size:
            self.buffer = np.concatenate((self.buffer, samples))
        windows: list[np.ndarray] = []
        while len(self.buffer) >= self.window_samples:
            windows.append(self.buffer[:self.window_samples].copy())
            self.buffer = self.buffer[self.window_samples:]
        return windows

    def flush(self) -> list[np.ndarray]:
        if not self.buffer.size:
            return []
        remaining = self.buffer
        self.buffer = np.zeros(0, dtype=np.float32)
        return [remaining]


async def _send_transcript_updates(
    ws: WebSocket, windows: list[np.ndarray], session: CallSession,
) -> None:
    for window in windows:
        try:
            update = await asyncio.to_thread(
                _transcribe_and_score, window, session)
            await ws.send_json({
                "type": "fraud_update",
                "transcript": update["transcript"],
                "fraud_content": update["fraud_content"],
                "window_duration_s": round(
                    len(window) / MODEL_CONFIG.SAMPLE_RATE, 1),
            })
        except Exception as exc:
            log.exception("Canlı konuşma aralığının analizi başarısız")
            await ws.send_json({"type": "asr_error", "detail": str(exc)})


@app.websocket("/v1/stream")
async def stream(ws: WebSocket, session_id: Optional[str] = Query(default=None),
                 api_key: Optional[str] = Query(default=None)) -> None:
    if SERVICE_CONFIG.api_key and api_key != SERVICE_CONFIG.api_key:
        await ws.close(code=4401)
        return
    await ws.accept()

    session = SESSIONS.get(session_id) if session_id else None
    if session is None:
        session = SESSIONS.create()
    buf = StreamBuffer(MODEL_CONFIG.CHUNK_SAMPLES)
    transcript_buf = TranscriptBuffer(MODEL_CONFIG.SAMPLE_RATE * 10)
    eng = get_engine()

    await ws.send_json({
        "type": "ready",
        "session_id": session.session_id,
        "sample_rate": MODEL_CONFIG.SAMPLE_RATE,
        "chunk_duration_s": MODEL_CONFIG.CHUNK_DURATION,
        "warn_threshold": SERVICE_CONFIG.warn_threshold,
        "critical_threshold": SERVICE_CONFIG.critical_threshold,
    })

    try:
        while True:
            message = await ws.receive()
            if message["type"] == "websocket.disconnect":
                break

            chunks: list[np.ndarray] = []
            transcript_windows: list[np.ndarray] = []
            if message.get("bytes") is not None:
                samples = pcm16_to_float(message["bytes"])
                if samples.size:
                    chunks = buf.push(samples)
                    transcript_windows = transcript_buf.push(samples)
            elif message.get("text") is not None:
                text = message["text"].strip().lower()
                if text in ("end", "stop", "close"):
                    chunks = buf.flush()
                    if chunks:
                        results = await asyncio.to_thread(
                            eng.predict_chunks, chunks, len(session.fake_probs))
                        session.update(results)
                    transcript_windows.extend(transcript_buf.flush())
                    await _send_transcript_updates(ws, transcript_windows, session)
                    await ws.send_json({"type": "summary", **session.summary()})
                    SESSIONS.end(session.session_id)
                    await ws.close()
                    return
                if text == "ping":
                    await ws.send_json({"type": "pong", "ts": time.time()})
                continue

            await _send_transcript_updates(ws, transcript_windows, session)
            if not chunks:
                continue

            # Sessiz parçaları modele göndermeden ele: hem gecikme hem maliyet kazancı.
            voiced = [c for c in chunks if rms(c) >= SERVICE_CONFIG.silence_rms]
            skipped = len(chunks) - len(voiced)
            if skipped:
                await ws.send_json({"type": "silence", "skipped_chunks": skipped})
            if not voiced:
                continue

            t0 = time.time()
            results = await asyncio.to_thread(
                eng.predict_chunks, voiced, len(session.fake_probs))
            state = session.update(results)
            await ws.send_json({
                "type": "risk",
                "session_id": session.session_id,
                "risk": state.to_dict(),
                "chunks": [r.to_dict() for r in results],
                "transcript": "",
                "fraud_content": session.fraud_content,
                "latency_s": round(time.time() - t0, 2),
            })

    except WebSocketDisconnect:
        log.info("İstemci bağlantıyı kapattı: %s", session.session_id)
    except Exception as exc:  # pragma: no cover
        log.exception("Akış hatası: %s", exc)
        try:
            await ws.send_json({"type": "error", "detail": str(exc)})
            await ws.close()
        except Exception:
            pass
