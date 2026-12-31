# sesin_parmak_izi

**İlk kez kuruyorsanız [Başla buradan](BASLA_BURADAN.md) yönergesini açın.** Sunucuyu ve Android uygulamasını çalıştırmak için adımlar burada sırasıyla anlatılır.

Telefon görüşmelerinde yapay ses ve konuşma içeriğindeki dolandırıcılık riskini ayrı göstergelerle değerlendiren Flutter ve FastAPI tabanlı prototip.

## Hızlı başlangıç

Depo herkese açıktır. İndirmek için GitHub hesabı gerekmez. Windows üzerinde sıfırdan kurulum, Git LFS ile model indirme, sunucuyu başlatma ve Android uygulamasını çalıştırma adımları [Windows kurulum kılavuzunda](docs/kurulum_windows.md) yer alır.

1. Git ve Git LFS ile depoyu klonlayın.
2. Python 3.11 ile sunucu bağımlılıklarını kurun ve sunucuyu başlatın.
3. Flutter SDK, Android Studio ve Android SDK ile mobil uygulamayı çalıştırın.
4. Uygulama ayarlarında sunucu adresini girin.

## Proje yapısı

| Yol | İçerik |
| --- | --- |
| `app_flutter/` | Flutter mobil uygulaması ve Android bileşenleri |
| `server/app/` | FastAPI, ses analizi, konuşma tanıma ve metin analizi |
| `server/models/` | Model ağırlıkları ve yapılandırma dosyaları |
| `docs/performance.md` | Projede kayıtlı performans bulguları |
| `docs/kurulum_windows.md` | Kurulum ve kullanım adımları |
| `docs/github_kurulum_rapor.md` | Proje raporuna eklenebilecek kurulum açıklaması |

## Model dosyaları

`TwoStream_complete.pth` ve `fraud_tfidf/model.pt` Git LFS ile yönetilir. Depoyu indirdikten sonra `git lfs pull` çalıştırın. Model dosyaları olmadan ilgili analiz hatları çalışmaz.

## Veri işleme

Canlı analizde ses kayıt dosyası oluşturulmaz. Mikrofon akışı analiz için sunucuya iletilir ve geçici olarak bellekte işlenir. Konuşma metni aktif oturumda işlenebilir. Risk puanları kişinin kimliğini veya suç işlediğini belirlemez.

## Cihaz ve bağlantı

Android’de mikrofon ve erişilebilirlik izinleri gerekir. Çağrı sırasında sesin mikrofona ulaşması cihazın ses yönlendirmesine bağlıdır. Gerçek cihaz ile sunucunun aynı ağa erişebilmesi gerekir. Ayrıntılar kurulum kılavuzundadır.

Bu depo kaynak kodunu ve kurulum dosyalarını dağıtır. Sunucunun ayrıca çalıştırılması gerekir.
