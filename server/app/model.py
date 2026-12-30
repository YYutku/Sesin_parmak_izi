"""
Two-Stream Deepfake Detector — mimari tanımı.

UYARI: Bu dosyadaki katman isimleri ve sıralaması `TwoStream_complete.pth`
checkpoint'i ile birebir uyumludur (model_test.ipynb "4. Model Mimarisi"
hücrelerinin birebir kopyası). Değiştirilirse ağırlıklar yüklenmez.
"""
from __future__ import annotations

from pathlib import Path

import torch
import torch.nn as nn
import torch.nn.functional as F
from transformers import Wav2Vec2Config, Wav2Vec2Model

# facebook/wav2vec2-xls-r-300m config'inin yerel kopyası.
# Ağırlıkların tamamı checkpoint'ten geldiği için temel modelin 1,2 GB'lık
# ağırlık dosyasını ayrıca indirmeye gerek yoktur: yalnızca iskelet kurulur ve
# üzerine checkpoint yazılır. Servis böylece internet erişimi olmadan da açılır.
LOCAL_BACKBONE_CONFIG = Path(__file__).with_name("wav2vec2_xlsr_300m_config.json")


# ----------------------------------------------------------------------
# KOL A: Wav2Vec 2.0 XLS-R stream
# ----------------------------------------------------------------------
class Wav2VecStream(nn.Module):
    def __init__(self, model_name: str = "facebook/wav2vec2-xls-r-300m",
                 hidden_dim: int = 256, dropout: float = 0.5,
                 freeze_feature_extractor: bool = True,
                 pretrained: bool = False):
        super().__init__()
        if pretrained:
            # Yeniden eğitim / ince ayar için ön-eğitimli ağırlıkları indirir.
            self.wav2vec = Wav2Vec2Model.from_pretrained(model_name)
        elif LOCAL_BACKBONE_CONFIG.exists():
            self.wav2vec = Wav2Vec2Model(
                Wav2Vec2Config.from_json_file(str(LOCAL_BACKBONE_CONFIG)))
        else:
            self.wav2vec = Wav2Vec2Model(Wav2Vec2Config.from_pretrained(model_name))

        if freeze_feature_extractor:
            for param in self.wav2vec.feature_extractor.parameters():
                param.requires_grad = False
            for i, layer in enumerate(self.wav2vec.encoder.layers):
                if i < len(self.wav2vec.encoder.layers) // 2:
                    for param in layer.parameters():
                        param.requires_grad = False

        wav2vec_dim = self.wav2vec.config.hidden_size  # 1024

        self.classifier = nn.Sequential(
            nn.Linear(wav2vec_dim, hidden_dim),
            nn.LayerNorm(hidden_dim),
            nn.GELU(),
            nn.Dropout(dropout),
            nn.Linear(hidden_dim, hidden_dim),
            nn.LayerNorm(hidden_dim),
            nn.Dropout(dropout * 0.5),
        )
        self.output_dim = hidden_dim

    def forward(self, audio: torch.Tensor) -> torch.Tensor:
        outputs = self.wav2vec(audio).last_hidden_state
        pooled = outputs.mean(dim=1)
        return self.classifier(pooled)


# ----------------------------------------------------------------------
# KOL B: LFCC + LCNN stream
# ----------------------------------------------------------------------
class MFM(nn.Module):
    """Max-Feature-Map aktivasyonu."""

    def __init__(self, in_channels, out_channels, kernel_size=3, stride=1, padding=1):
        super().__init__()
        self.conv = nn.Conv2d(in_channels, out_channels * 2, kernel_size, stride, padding)

    def forward(self, x):
        x = self.conv(x)
        x1, x2 = x.chunk(2, dim=1)
        return torch.max(x1, x2)


class LCNNBlock(nn.Module):
    def __init__(self, in_channels, out_channels, dropout=0.2):
        super().__init__()
        self.mfm1 = MFM(in_channels, out_channels, kernel_size=3, padding=1)
        self.bn1 = nn.BatchNorm2d(out_channels)
        self.dropout1 = nn.Dropout2d(dropout)
        self.mfm2 = MFM(out_channels, out_channels, kernel_size=3, padding=1)
        self.bn2 = nn.BatchNorm2d(out_channels)
        self.dropout2 = nn.Dropout2d(dropout)
        if in_channels != out_channels:
            self.shortcut = nn.Conv2d(in_channels, out_channels, kernel_size=1)
        else:
            self.shortcut = nn.Identity()

    def forward(self, x):
        identity = self.shortcut(x)
        out = self.mfm1(x)
        out = self.bn1(out)
        out = self.dropout1(out)
        out = self.mfm2(out)
        out = self.bn2(out)
        out = self.dropout2(out)
        if out.shape != identity.shape:
            identity = F.adaptive_avg_pool2d(identity, out.shape[2:])
        return out + identity


class LFCCStream(nn.Module):
    def __init__(self, n_lfcc: int = 60, hidden_dim: int = 256, dropout: float = 0.5):
        super().__init__()
        self.conv1 = MFM(1, 32, kernel_size=5, padding=2)
        self.pool1 = nn.MaxPool2d(2, 2)
        self.bn1 = nn.BatchNorm2d(32)
        self.drop1 = nn.Dropout2d(dropout * 0.4)

        self.block1 = LCNNBlock(32, 48, dropout=dropout * 0.3)
        self.pool2 = nn.MaxPool2d(2, 2)
        self.block2 = LCNNBlock(48, 96, dropout=dropout * 0.3)
        self.pool3 = nn.MaxPool2d(2, 2)
        self.block3 = LCNNBlock(96, 128, dropout=dropout * 0.3)

        self.adaptive_pool = nn.AdaptiveAvgPool2d((4, 4))

        self.classifier = nn.Sequential(
            nn.Flatten(),
            nn.Linear(128 * 4 * 4, hidden_dim),
            nn.LayerNorm(hidden_dim),
            nn.GELU(),
            nn.Dropout(dropout),
            nn.Linear(hidden_dim, hidden_dim),
            nn.LayerNorm(hidden_dim),
            nn.Dropout(dropout * 0.5),
        )
        self.output_dim = hidden_dim

    def forward(self, lfcc: torch.Tensor) -> torch.Tensor:
        x = lfcc.unsqueeze(1)
        x = self.conv1(x)
        x = self.pool1(x)
        x = self.bn1(x)
        x = self.drop1(x)
        x = self.block1(x)
        x = self.pool2(x)
        x = self.block2(x)
        x = self.pool3(x)
        x = self.block3(x)
        x = self.adaptive_pool(x)
        return self.classifier(x)


# ----------------------------------------------------------------------
# Attention fusion + ana model
# ----------------------------------------------------------------------
class AttentionFusion(nn.Module):
    def __init__(self, input_dim: int = 256, hidden_dim: int = 64, dropout: float = 0.3):
        super().__init__()
        self.attention = nn.Sequential(
            nn.Linear(input_dim * 2, hidden_dim),
            nn.Tanh(),
            nn.Dropout(dropout),
            nn.Linear(hidden_dim, 2),
            nn.Softmax(dim=-1),
        )

    def forward(self, s1, s2):
        combined = torch.cat([s1, s2], dim=-1)
        weights = self.attention(combined)
        fused = weights[:, 0:1] * s1 + weights[:, 1:2] * s2
        return fused, weights


class TwoStreamDeepfakeDetector(nn.Module):
    def __init__(self, config, wav2vec_model: str = "facebook/wav2vec2-xls-r-300m",
                 pretrained_backbone: bool = False):
        super().__init__()
        self.wav2vec_stream = Wav2VecStream(
            model_name=wav2vec_model,
            hidden_dim=config.HIDDEN_DIM,
            dropout=config.DROPOUT,
            freeze_feature_extractor=True,
            pretrained=pretrained_backbone,
        )
        self.lfcc_stream = LFCCStream(
            n_lfcc=config.N_LFCC,
            hidden_dim=config.HIDDEN_DIM,
            dropout=config.DROPOUT,
        )
        self.feature_dropout = nn.Dropout(config.DROPOUT * 0.3)
        self.fusion = AttentionFusion(
            input_dim=config.HIDDEN_DIM, hidden_dim=64, dropout=config.DROPOUT * 0.5
        )
        self.classifier = nn.Sequential(
            nn.Linear(config.HIDDEN_DIM, config.HIDDEN_DIM // 2),
            nn.LayerNorm(config.HIDDEN_DIM // 2),
            nn.GELU(),
            nn.Dropout(config.DROPOUT),
            nn.Linear(config.HIDDEN_DIM // 2, config.HIDDEN_DIM // 4),
            nn.LayerNorm(config.HIDDEN_DIM // 4),
            nn.GELU(),
            nn.Dropout(config.DROPOUT * 0.5),
            nn.Linear(config.HIDDEN_DIM // 4, config.NUM_CLASSES),
        )

    def forward(self, audio: torch.Tensor, lfcc: torch.Tensor):
        w = self.wav2vec_stream(audio)
        l = self.lfcc_stream(lfcc)
        w = self.feature_dropout(w)
        l = self.feature_dropout(l)
        fused, attn = self.fusion(w, l)
        logits = self.classifier(fused)
        probs = F.softmax(logits, dim=-1)
        return logits, probs, attn
