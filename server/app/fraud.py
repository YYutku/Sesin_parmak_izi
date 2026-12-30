"""Turkish transcript fraud classifier runtime for sesin_parmak_izi."""
from __future__ import annotations
import json
import os
import threading
from pathlib import Path

import torch
import torch.nn as nn
import joblib
from transformers import AutoConfig, AutoModel, AutoTokenizer

from .config import SERVICE_CONFIG

class FraudClassifier(nn.Module):
    def __init__(self, config, pooling="cls"):
        super().__init__()
        self.encoder = AutoModel.from_config(config)
        self.pooling = pooling
        hidden = self.encoder.config.hidden_size
        self.head = nn.Sequential(nn.Dropout(0.1), nn.Linear(hidden, hidden), nn.Tanh(),
                                  nn.Dropout(0.1), nn.Linear(hidden, 2))

    def forward(self, input_ids, attention_mask):
        states = self.encoder(input_ids=input_ids, attention_mask=attention_mask).last_hidden_state
        if self.pooling == "mean":
            mask = attention_mask.unsqueeze(-1).to(states.dtype)
            pooled = (states * mask).sum(1) / mask.sum(1).clamp(min=1)
        else:
            pooled = states[:, 0]
        return self.head(pooled.float())

def normalize(text: str) -> str:
    import re
    text = str(text).replace("I", "ı").replace("İ", "i").lower().replace("i̇", "i")
    text = re.sub(r"[^\w\s']", " ", text, flags=re.UNICODE)
    return re.sub(r"\s+", " ", text).strip()

class TranscriptFraudDetector:
    def __init__(self, model_dir: str):
        root = Path(model_dir)
        if not (root / "fraud_config.json").is_file():
            raise FileNotFoundError(f"Dolandırıcılık metin modeli bulunamadı: {root}")
        self.meta = json.loads((root / "fraud_config.json").read_text(encoding="utf-8"))
        self.kind = self.meta.get("model_kind", "berturk")
        self.device = torch.device("cuda" if torch.cuda.is_available() and SERVICE_CONFIG.device != "cpu" else "cpu")
        self.vectorizer = self.classifier = None
        self.model = self.tokenizer = None
        if self.kind == "tfidf_char_logistic_regression":
            bundle = joblib.load(root / "model.joblib")
            self.vectorizer, self.classifier = bundle["vectorizer"], bundle["classifier"]
            self.device = torch.device("cpu")
        else:
            if not (root / "model.pt").is_file():
                raise FileNotFoundError(f"BERTurk ağırlıkları bulunamadı: {root / 'model.pt'}")
            config = AutoConfig.from_pretrained(str(root), local_files_only=True)
            self.tokenizer = AutoTokenizer.from_pretrained(str(root), local_files_only=True)
            self.model = FraudClassifier(config, self.meta.get("pooling", "cls"))
            state = torch.load(root / "model.pt", map_location="cpu", weights_only=True)
            self.model.load_state_dict(state, strict=True)
            self.model.to(self.device).eval()
        self.lock = threading.Lock()

    @torch.inference_mode()
    def predict(self, text: str) -> dict:
        text = normalize(text)
        if not text:
            raise ValueError("Metin boş veya yalnızca noktalama işaretlerinden oluşuyor.")
        with self.lock:
            if self.kind == "tfidf_char_logistic_regression":
                p = float(self.classifier.predict_proba(self.vectorizer.transform([text]))[0, 1])
            else:
                tokens = self.tokenizer(text, truncation=True, max_length=int(self.meta.get("max_len", 192)),
                                        return_tensors="pt")
                # The fast BERTurk tokenizer also returns token_type_ids, but
                # this classifier wrapper only forwards input_ids/mask.
                tokens = {
                    k: v.to(self.device)
                    for k, v in tokens.items()
                    if k in ("input_ids", "attention_mask")
                }
                p = float(torch.softmax(self.model(**tokens), dim=-1)[0, 1].cpu())
        threshold = float(os.getenv("FRAUD_THRESHOLD", str(self.meta.get("threshold", 0.5))))
        return {"verdict": "FRAUD_RISK" if p >= threshold else "NO_FRAUD_SIGNAL",
                "risk_score": round(100 * p, 1), "probability_fraud": round(p, 6),
                "threshold": threshold, "model": self.kind, "device": str(self.device),
                "text": text}

_detector = None
_detector_lock = threading.Lock()
def get_fraud_detector():
    global _detector
    if _detector is None:
        with _detector_lock:
            if _detector is None:
                path = os.getenv("FRAUD_MODEL_PATH", "models/fraud_tfidf")
                _detector = TranscriptFraudDetector(path)
    return _detector
