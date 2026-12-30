"""Ön işleme: VAD, chunk\'lama ve LFCC çıkarımı.

model_test.ipynb "3. Yardımcı Fonksiyonlar" hücresinin birebir karşılığıdır;
eğitim/testteki ön işlemeden sapmamak kritik, bu yüzden formüller değiştirilmedi.
"""
from __future__ import annotations

import io
from typing import List

import librosa
import numpy as np


class VoiceActivityDetector:
    """Enerji tabanlı basit VAD — sessiz bölümleri atar."""

    def __init__(self, frame_duration_ms: int = 30, energy_threshold: float = 0.02,
                 min_speech_duration_ms: int = 100):
        self.frame_duration_ms = frame_duration_ms
        self.energy_threshold = energy_threshold
        self.min_speech_duration_ms = min_speech_duration_ms

    def detect_speech(self, audio: np.ndarray, sr: int) -> np.ndarray:
        frame_length = int(sr * self.frame_duration_ms / 1000)
        hop_length = frame_length // 2
        if len(audio) <= frame_length:
            return audio
        energy = np.array([
            np.sum(audio[i:i + frame_length] ** 2)
            for i in range(0, len(audio) - frame_length, hop_length)
        ])
        if energy.size == 0:
            return audio
        if np.max(energy) > 0:
            energy = energy / np.max(energy)
        speech_frames = energy > self.energy_threshold
        min_frames = int(self.min_speech_duration_ms / self.frame_duration_ms * 2)

        speech_audio: List[np.ndarray] = []
        consecutive_speech = 0
        speech_start = None
        for i, is_speech in enumerate(speech_frames):
            if is_speech:
                if speech_start is None:
                    speech_start = i
                consecutive_speech += 1
            else:
                if consecutive_speech >= min_frames and speech_start is not None:
                    start_sample = speech_start * hop_length
                    end_sample = min(i * hop_length + frame_length, len(audio))
                    speech_audio.append(audio[start_sample:end_sample])
                speech_start = None
                consecutive_speech = 0
        if consecutive_speech >= min_frames and speech_start is not None:
            speech_audio.append(audio[speech_start * hop_length:])
        return np.concatenate(speech_audio) if speech_audio else audio


def chunk_audio(audio: np.ndarray, chunk_samples: int, overlap: float = 0.5) -> List[np.ndarray]:
    """Sesi %50 örtüşmeli sabit uzunlukta parçalara böler (notebook ile aynı)."""
    hop_samples = int(chunk_samples * (1 - overlap))
    chunks: List[np.ndarray] = []
    for start in range(0, len(audio) - chunk_samples + 1, hop_samples):
        chunks.append(audio[start:start + chunk_samples])
    remaining = audio[-(len(audio) % chunk_samples):] if len(audio) % chunk_samples != 0 else None
    if remaining is not None and len(remaining) >= chunk_samples // 2:
        padded = np.pad(remaining, (0, chunk_samples - len(remaining)), mode="constant")
        chunks.append(padded)
    if len(chunks) == 0:
        chunks.append(np.pad(audio, (0, max(0, chunk_samples - len(audio))), mode="constant"))
    return chunks


class LFCCExtractor:
    """Lineer filtre bankası üzerinden LFCC + delta + delta-delta (60*3 = 180 satır)."""

    def __init__(self, sr: int = 16000, n_lfcc: int = 60, n_fft: int = 512,
                 hop_length: int = 160, win_length: int = 400, n_filters: int = 128):
        self.sr = sr
        self.n_lfcc = n_lfcc
        self.n_fft = n_fft
        self.hop_length = hop_length
        self.win_length = win_length
        self.n_filters = n_filters
        self.filter_bank = self._create_linear_filterbank()

    def _create_linear_filterbank(self) -> np.ndarray:
        low_freq, high_freq = 0, self.sr // 2
        center_freqs = np.linspace(low_freq, high_freq, self.n_filters + 2)
        bin_freqs = np.floor((self.n_fft + 1) * center_freqs / self.sr).astype(int)
        filter_bank = np.zeros((self.n_filters, self.n_fft // 2 + 1))
        for i in range(self.n_filters):
            for j in range(bin_freqs[i], bin_freqs[i + 1]):
                filter_bank[i, j] = (j - bin_freqs[i]) / (bin_freqs[i + 1] - bin_freqs[i])
            for j in range(bin_freqs[i + 1], bin_freqs[i + 2]):
                filter_bank[i, j] = (bin_freqs[i + 2] - j) / (bin_freqs[i + 2] - bin_freqs[i + 1])
        return filter_bank

    def extract(self, audio: np.ndarray) -> np.ndarray:
        if len(audio.shape) > 1:
            audio = np.mean(audio, axis=1)
        stft = librosa.stft(audio, n_fft=self.n_fft, hop_length=self.hop_length,
                            win_length=self.win_length, window="hamming")
        power_spectrum = np.abs(stft) ** 2
        linear_spectrum = np.dot(self.filter_bank, power_spectrum)
        linear_spectrum = np.where(linear_spectrum == 0, np.finfo(float).eps, linear_spectrum)
        log_spectrum = np.log(linear_spectrum)
        lfcc = librosa.feature.mfcc(S=log_spectrum, n_mfcc=self.n_lfcc, dct_type=2)
        delta = librosa.feature.delta(lfcc)
        delta2 = librosa.feature.delta(lfcc, order=2)
        return np.concatenate([lfcc, delta, delta2], axis=0)


def decode_audio(raw: bytes, target_sr: int = 16000) -> np.ndarray:
    """Yüklenen dosyayı (wav/mp3/m4a/ogg) 16 kHz mono float32'ye çevirir."""
    audio, _ = librosa.load(io.BytesIO(raw), sr=target_sr, mono=True)
    return audio.astype(np.float32)


def pcm16_to_float(raw: bytes) -> np.ndarray:
    """Telefondan gelen ham 16-bit little-endian PCM -> float32 [-1, 1]."""
    if len(raw) % 2:
        raw = raw[:-1]
    return (np.frombuffer(raw, dtype="<i2").astype(np.float32) / 32768.0)


def rms(audio: np.ndarray) -> float:
    if audio.size == 0:
        return 0.0
    return float(np.sqrt(np.mean(np.square(audio))))
