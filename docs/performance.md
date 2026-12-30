# Ölçülen başarım ve gecikme

Bu depodaki servis kodu `TwoStream_complete.pth` ile çalıştırılarak doğrulandı.
Donanım: 16 çekirdekli CPU, 8 torch iş parçacığı, **GPU yok**.

## Model yükleme

| Ölçüm | Değer |
|---|---|
| Checkpoint yükleme | 5,9 – 7,5 sn (`strict=True`, tüm katmanlar eşleşti) |
| Toplam parametre | 317.290.580 (~300M'i Wav2Vec2 XLS-R kolunda) |

## Çıkarım gecikmesi

| Durum | Süre |
|---|---|
| Soğuk ilk çıkarım (3 parçalık ilk yığın) | 37,8 sn — tek seferlik ısınma maliyeti |
| Isınmış, canlı akış (parça başına) | **0,83 – 0,86 sn** |
| Isınmış, dosya analizi (3 parça, toplu) | 2,35 sn (~0,78 sn/parça) |

Servis açılışta bir boş parçayla ısınma turu yapar (`@app.on_event("startup")`),
bu yüzden soğuk maliyet ilk kullanıcı isteğine yansımaz.

### Gerçek zamanlılık bütçesi

Canlı akışta %50 örtüşmeyle her **2 saniyede** bir yeni parça üretilir; çıkarımın
bu sürenin altında tamamlanması gerekir. Isınmış CPU'da ölçülen ~0,85 sn bu bütçeyi
yaklaşık 2,4 kat marjla karşılar: **tek kullanıcı için GPU olmadan da gerçek zamanlı
çalışır.**

GPU yine de önerilir, çünkü:
- Tek model örneği eşzamanlı istekleri bir kilit üzerinden sıralar; aynı anda birden
  çok görüşme izlenecekse CPU marjı hızla tükenir.
- Mobil cihazda değil, sunucuda çalıştığı için gecikmeye ağ gecikmesi de eklenir.
- Sessiz parçalar modele hiç gönderilmediğinden (`SILENCE_RMS`) gerçek görüşmelerde
  işlenen parça sayısı ölçüm senaryosundan düşüktür; bu da CPU lehine bir pay bırakır.

## Doğrulanan uçlar

Süreç içi test istemcisiyle tüm uçlar çalıştırıldı:

| Uç | Sonuç |
|---|---|
| `GET /health` | `status: ok`, model yüklü |
| `POST /v1/analyze` | 9 sn ses → 3 parça, karar + parça dökümü |
| `POST /v1/sessions` | oturum açıldı, eşikler döndü |
| `POST /v1/sessions/{id}/segments` | risk skoru güncellendi |
| `POST /v1/sessions/{id}/end` | özet + `behaviour_layer: not_implemented` |
| `WS /v1/stream` | parça başına risk güncellemesi, `end` → özet |

Testte kullanılan ses sentetik bir sinyaldir; REAL/FAKE çıktısı anlamlı değildir,
amaç zincirin (VAD → parçalama → LFCC → iki akış → fusion → risk skoru) çalıştığını
doğrulamaktı.

## Modelin sınıflandırma başarımı

Eğitim notebook'unun değerlendirme hücrelerinden (dosya bazlı bölmeyle ayrılmış
4.167 parçalık test kümesi):

| Metrik | Değer |
|---|---|
| Doğruluk | 0,9894 |
| Kesinlik | 0,9839 |
| Duyarlılık | 0,9807 |
| F1 | 0,9823 |
| AUC-ROC | 0,9976 |
| EER | %1,57 (eşik 0,1761) |

Bu küme eğitim verisiyle aynı kaynaklardan gelir. Görülmemiş TTS motorlarında,
telefon hattının dar bantlı kodeki altında ve hoparlör-mikrofon yolunda başarımın
daha düşük olmasını bekleyin; saha doğrulaması yapılmalıdır.
