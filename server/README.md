# sesin_parmak_izi çıkarım servisi

`TwoStream_complete.pth` checkpoint'ini yükleyip REST ve WebSocket üzerinden
sentetik ses tespiti sunan FastAPI uygulaması.

## Kurulum

```bash
pip install -r requirements.txt
export MODEL_PATH=/yol/TwoStream_complete.pth      # Windows: $env:MODEL_PATH=...
uvicorn app.main:app --host 0.0.0.0 --port 8000
```

İnteraktif API dokümanı: `http://127.0.0.1:8000/docs`

## Ses + konuşma içeriği risk analizi

`models/fraud_tfidf/` içinde eğitilmiş Türkçe TF-IDF + lojistik regresyon modeli
vardır. `TwoStream_complete.pth` sesin yapay üretim riskini, bu metin modeli
verilen konuşma dökümündeki dolandırıcılık örüntüsü riskini ayrı hesaplar.
Sunucu bu iki olasılığı tek skorda birleştirmez; aynı görüşmede iki kanıtı
birlikte incelemek için `POST /v1/analyze/multimodal` kullanılır.

- `POST /v1/analyze/transcript`: multipart `text` alanıyla yalnızca metin analizi.
- `POST /v1/analyze/multimodal`: multipart `file` (ses dosyası) ve isteğe bağlı
  `transcript` alanlarıyla iki analiz. `transcript` boşsa sunucu Whisper ile
  Türkçe dökümü otomatik çıkarır.

PowerShell örneği:

```powershell
Invoke-RestMethod -Method Post -Uri http://127.0.0.1:8000/v1/analyze/multimodal `
  -Form @{ file = Get-Item ".\call.wav"; transcript = "Konuşmanın Türkçe dökümü" }
```

Otomatik döküm için `openai-whisper` bağımlılığı `requirements.txt` içindedir.
İlk kullanımda Whisper `base` ağırlıkları indirilir; `WHISPER_MODEL` ile model
seçilebilir. Hazır döküm verirseniz Whisper indirmesi/çalıştırması atlanır.
Canlı WebSocket akışında deepfake modeli 4 saniyelik ses parçalarını analiz
eder. Whisper her 10 saniyelik ses penceresini metne çevirir ve dolandırıcılık
modeli son beş metin penceresini birlikte puanlar. Görüşme bitiminde kalan
kısa pencere de işlenir. Tam döküm yalnızca aktif oturum belleğinde tutulur;
puanlama son beş metin penceresini kullanır. Oturum bitince veriler silinir.
Dolandırıcılık modeli sentetik metinlerle eğitildi;
çıktısı kişinin kimliğine dair karar değildir ve gerçek görüşmelerde saha
doğrulaması gerektirir. Model yolu `FRAUD_MODEL_PATH`, eşik `FRAUD_THRESHOLD`
ortam değişkenleriyle değiştirilebilir.

## Mimari ile ilgili kritik not

`app/model.py` dosyasındaki katman adları, sıraları ve boyutları checkpoint ile
birebir aynıdır (`model_test.ipynb` "4. Model Mimarisi" hücrelerinden alınmıştır).
Ağırlıklar `strict=True` ile yüklenir: tek bir katman bile uyuşmazsa servis
başlamaz. Mimariyi değiştirmeniz gerekiyorsa modeli yeniden eğitmeniz gerekir.

Aynı şekilde `app/audio.py` içindeki VAD, parçalama ve LFCC formülleri eğitimdeki
ön işlemenin birebir kopyasıdır. Buradaki bir sapma, model doğru yüklense bile
başarımı sessizce düşürür.

## Temel model indirilmez

Wav2Vec2 XLS-R kolunun ağırlıkları da checkpoint'in içindedir. Bu yüzden servis
temel modelin 1,2 GB'lık ağırlık dosyasını indirmez; yalnızca
`app/wav2vec2_xlsr_300m_config.json` dosyasından iskeleti kurar ve üzerine
checkpoint'i yazar. Servis internet erişimi olmadan da açılır.

Modeli yeniden eğitirken ön-eğitimli ağırlıklar gerekir; o durumda
`DetectorEngine(pretrained_backbone=True)` kullanın.

## Ölçek ve maliyet

- Çıkarım `torch.inference_mode()` içinde ve tek model örneğiyle yapılır; eşzamanlı
  istekler bir kilit üzerinden sıralanır. Yoğunlukta birden çok kopya (replica)
  çalıştırıp önüne yük dengeleyici koyun.
- Model 317 milyon parametrelidir ve ağırlığın tamamına yakını Wav2Vec2 kolundadır.
  Isınmış CPU'da parça başına ~0,85 sn ölçüldü; tek kullanıcı için gerçek zamanlıdır,
  eşzamanlı görüşmeler için GPU gerekir. Ayrıntı: `../docs/performance.md`.
- Sessiz parçalar modele hiç gönderilmez (`SILENCE_RMS`), bu da gerçek görüşmelerde
  işlenen parça sayısını belirgin biçimde azaltır.
