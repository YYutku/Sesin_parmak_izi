"""Servis için uçtan uca duman testi.

Kullanım:
    python smoke_test.py --base http://127.0.0.1:8000 [--audio ses.wav]

--audio verilmezse sentetik bir test sinyali üretilir. Sentetik sinyalin
REAL/FAKE sonucu anlamlı DEĞİLDİR; amaç yalnızca zincirin çalıştığını görmek.
"""
from __future__ import annotations

import argparse
import asyncio
import io
import json
import wave

import numpy as np
import requests
import websockets


def synth_wav(seconds: float = 9.0, sr: int = 16000) -> bytes:
    """Konuşmaya benzer genlik zarfı olan sentetik bir test sinyali."""
    t = np.linspace(0, seconds, int(sr * seconds), endpoint=False)
    carrier = 0.35 * np.sin(2 * np.pi * 140 * t) + 0.15 * np.sin(2 * np.pi * 420 * t)
    envelope = 0.5 + 0.5 * np.sin(2 * np.pi * 2.5 * t)
    sig = (carrier * envelope + 0.01 * np.random.randn(t.size)).astype(np.float32)
    pcm16 = (np.clip(sig, -1, 1) * 32767).astype("<i2")
    buf = io.BytesIO()
    with wave.open(buf, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(sr)
        wf.writeframes(pcm16.tobytes())
    return buf.getvalue()


def test_health(base: str) -> None:
    r = requests.get(f"{base}/health", timeout=600)
    r.raise_for_status()
    print("[health]", json.dumps(r.json(), ensure_ascii=False))


def test_analyze(base: str, wav_bytes: bytes, name: str) -> None:
    r = requests.post(f"{base}/v1/analyze", files={"file": (name, wav_bytes, "audio/wav")},
                      timeout=600)
    r.raise_for_status()
    data = r.json()
    v = data["verdict"]
    print(f"[analyze] {name}: {v['label']} | fake={v['prob_fake']:.4f} "
          f"real={v['prob_real']:.4f} | {v['chunks']} parça | "
          f"risk={data['risk_score']} | {data['inference_s']} sn")


async def test_stream(base: str, wav_bytes: bytes) -> None:
    ws_base = base.replace("https://", "wss://").replace("http://", "ws://")
    with wave.open(io.BytesIO(wav_bytes), "rb") as wf:
        pcm = wf.readframes(wf.getnframes())
    async with websockets.connect(f"{ws_base}/v1/stream", max_size=None) as ws:
        print("[stream]", json.loads(await ws.recv())["type"], "bağlantı kuruldu")
        step = 16000 * 2  # 1 saniyelik PCM
        for i in range(0, len(pcm), step):
            await ws.send(pcm[i:i + step])
            try:
                msg = json.loads(await asyncio.wait_for(ws.recv(), timeout=0.2))
                if msg["type"] == "risk":
                    risk = msg["risk"]
                    print(f"[stream] risk={risk['score']} seviye={risk['level']} "
                          f"parça={risk['analyzed_chunks']} gecikme={msg['latency_s']} sn")
            except asyncio.TimeoutError:
                pass
        await ws.send("end")
        while True:
            msg = json.loads(await ws.recv())
            if msg["type"] == "summary":
                print("[stream] özet:", json.dumps(
                    {k: msg[k] for k in ("analyzed_chunks", "mean_prob_fake",
                                         "final_verdict", "duration_s")},
                    ensure_ascii=False))
                break


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--base", default="http://127.0.0.1:8000")
    ap.add_argument("--audio", default=None, help="test edilecek wav dosyası")
    args = ap.parse_args()

    if args.audio:
        with open(args.audio, "rb") as fh:
            wav_bytes = fh.read()
        name = args.audio
    else:
        wav_bytes, name = synth_wav(), "sentetik_test.wav"

    test_health(args.base)
    test_analyze(args.base, wav_bytes, name)
    asyncio.run(test_stream(args.base, wav_bytes))
    print("\nTüm uçlar yanıt verdi.")


if __name__ == "__main__":
    main()
