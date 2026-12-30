# sesin_parmak_izi — Flutter uygulaması

Görüşme sırasında karşı taraftan gelen sesi çıkarım servisine akıtan ve risk
göstergesini gerçek zamanlı güncelleyen mobil istemci.

## Kurulum

```bash
flutter create . --platforms=android,ios --org com.sesin_parmak_izi
flutter pub get
flutter run
```

`flutter create` platform klasörlerini üretir; bu depodaki
`android/app/src/main/AndroidManifest.xml` ve `ios/Runner/Info.plist` dosyalarını
üretilenlerin üzerine kopyalayın. Android ayarları: `../docs/android_build_notes.md`.

## Canlı görüşme koruması

Önce `../server` içinden API servisini çalıştırın. Mobil uygulamada **Ayarlar →
Çıkarım servisi adresi** alanına Android emülatöründe `http://10.0.2.2:8000`,
gerçek telefonda bilgisayarın yerel IP adresini yazın. Telefon ve bilgisayar aynı
ağda olmalı.

Canlı **Görüşmeyi koru** akışında sunucu deepfake ses modelini 4 saniyelik
parçalarla, Whisper ve dolandırıcılık metin modelini her 10 saniyede bir
çalıştırır; son metin penceresi ve içerik risk yüzdesi canlı ekranda güncellenir.
İlk otomatik döküm isteğinde sunucu Whisper `base` ağırlıklarını indirir; ilk kez
kullanmadan önce sunucunun internet erişimi gerekir.

## Kaynak yapısı

```
lib/
├── main.dart                     uygulama girişi, provider kurulumu
├── core/
│   ├── app_config.dart           sunucu adresi, eşikler, erişilebilirlik (kalıcı)
│   └── app_theme.dart            yüksek kontrast, büyük tipografi
├── models/risk_models.dart       RiskState, ChunkResult, FileAnalysis, CallRecord
├── services/
│   ├── api_client.dart           REST çağrıları
│   ├── audio_capture.dart        16 kHz PCM mikrofon akışı
│   ├── call_monitor.dart         akış + WebSocket + uyarı orkestrasyonu
│   └── history_store.dart        cihaz içi geçmiş (ses içermez)
├── screens/                      ana ekran, canlı koruma, dosya analizi, geçmiş, ayarlar
└── widgets/                      risk göstergesi, parça şeridi, uyarı kutusu
```

## Ses yakalama hakkında

`audio_capture.dart` içinde yankı engelleme (`echoCancel`) ve gürültü bastırma
bilerek **kapalıdır** ve Android ses kaynağı `MIC` seçilmiştir. Görüşme hoparlördeyken
karşı tarafın sesi mikrofona hoparlörden ulaşır; AEC açık olsaydı işletim sistemi
bu sesi yankı sayıp bastırır ve analiz edilecek sinyal kaybolurdu.

## Erişilebilirlik

Hedef kullanıcı grubu yaşlılar ve teknolojiye uzak kişiler olduğu için:
büyük yazı seçeneği, tam genişlikte büyük düğmeler, renk + ikon + yazı ile
üç katmanlı durum gösterimi, Türkçe sesli uyarı ve titreşim.
