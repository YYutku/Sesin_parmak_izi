# Windows üzerinde kurulum

Bu kılavuz, sunucu ve Android uygulamasını yeni bir Windows bilgisayarda kurmak içindir. Uygulama Android telefonda veya Android emülatöründe çalıştırılabilir. Canlı telefon görüşmesi özelliği için gerçek Android cihazı kullanın.

## 1. Gerekli yazılımlar

- Git ve Git LFS: https://git-scm.com/download/win ve https://git-lfs.com/
- Python 3.11, 64 bit: https://www.python.org/downloads/ Windows kurulumunda Python Launcher seçeneğini etkinleştirin.
- Flutter SDK: https://docs.flutter.dev/install SDK'nın `bin` klasörünü PATH içine ekleyin.
- Android Studio ve Android SDK: https://docs.flutter.dev/platform-integration/android/setup SDK Manager üzerinden Android SDK ve platform araçlarını kurun. JDK 17 veya Flutter ve Android Gradle sürümleriyle uyumlu bir JDK kullanın.

PowerShell açıp kurulumları kontrol edin.

```powershell
git --version
git lfs version
py -3.11 --version
flutter doctor -v
flutter doctor --android-licenses
```

## 2. Depoyu indirme

Depo herkese açıktır. Kaynak kodunu indirmek için GitHub hesabı gerekmez. Değişiklik göndermek için yazma yetkisi olan bir hesapla giriş yapılmalıdır. Depo adı değiştiyse GitHub'daki Code bölümünden HTTPS adresini alın.

```powershell
git lfs install
git clone https://github.com/YYutku/Sesin_parmak_izi.git
cd Sesin_parmak_izi
git lfs pull
git lfs ls-files
```

Model dosyalarının boyutunu görün.

```powershell
Get-Item .\server\models\TwoStream_complete.pth, .\server\models\fraud_tfidf\model.pt | Select-Object Name,Length
```

Dosyalar yalnızca birkaç yüz baytsa LFS içeriği indirilmemiş olabilir. GitHub hesabının LFS indirme ve depolama kotasını kontrol edin.

## 3. Sunucuyu kurma ve başlatma

Proje kökünde aşağıdaki komutları çalıştırın.

```powershell
.\server\setup_server.cmd
.\server\start_server.cmd
```

İlk komut Python sanal ortamını oluşturur ve bağımlılıkları indirir. İkinci komut sunucuyu 8000 portunda başlatır. Terminali açık tutun. PowerShell etkinleştirme betiği çalıştırılmaz. İlk model yükleme ve ısınma işlemi zaman alabilir. Whisper modeli ilk konuşma tanımada internetten indirilebilir.

Başka bir PowerShell penceresinde sağlık durumunu kontrol edin.

```powershell
Invoke-RestMethod http://127.0.0.1:8000/health
```

`status` alanı `ok` olmalıdır. `model_unavailable` görünüyorsa sunucu günlüğünü ve model yollarını inceleyin. API belgeleri http://127.0.0.1:8000/docs adresindedir.

API anahtarı kullanacaksanız sunucuyu başlatmadan önce aynı terminalde `$env:API_KEY` değişkenini kendiniz belirleyin ve uygulama ayarlarına aynı değeri girin. Anahtarı depoya yazmayın.

## 4. Android uygulamasını çalıştırma

Yeni bir terminalde proje köküne gelin.

```powershell
cd app_flutter
flutter pub get
flutter devices
flutter run
```

Gerçek telefonda geliştirici seçeneklerini ve USB hata ayıklamayı açıp bilgisayara bağlayın. Birden fazla cihaz varsa `flutter run -d CIHAZ_KIMLIGI` kullanın. Cihaz kimliğini `flutter devices` çıktısından alın.

## 5. Sunucu bağlantısı

Bilgisayarda `ipconfig` çalıştırıp etkin ağ bağdaştırıcısının IPv4 adresini bulun. Telefonu aynı ağa bağlayın. Uygulamada sağ üstteki menüden Ayarlar bölümüne girip örneğin `http://192.168.1.25:8000` adresini yazın. Adresi kendi bilgisayarınızın IP adresiyle değiştirin. Android emülatörü için adres `http://10.0.2.2:8000` olur.

Bağlantı kurulamazsa sunucunun açık olduğunu, IP adresini ve Windows Güvenlik Duvarı’nın özel ağda 8000 portuna izin verdiğini kontrol edin. Güvenilmeyen ağlarda sunucuyu doğrudan internete açmayın. Üretim kullanımında HTTPS/WSS ve uygun erişim denetimi yapılandırın.

## 6. Canlı kullanım

Mikrofon iznini ve uygulamanın erişilebilirlik ayarlarında gösterdiği hizmeti kullanıcı olarak etkinleştirin. Telefon görüşmesini hoparlöre alıp analizi başlatın. Android cihazları çağrı sırasında mikrofon erişimini farklı biçimde yönetebilir. Erişilebilirlik izni, karşı tarafın çağrı sesine doğrudan erişimi garanti etmez.

Canlı analiz ses kayıt dosyası oluşturmaz. Ses, analiz için sunucuya gönderilir ve geçici bellek tamponlarında işlenir. Ses ve dolandırıcılık içerik riskleri ayrı gösterilir.

## Sorun giderme

- `py` bulunamıyorsa Python 3.11 ve Python Launcher kurulumunu kontrol edin.
- `flutter` bulunamıyorsa Flutter SDK'nın `bin` yolunu PATH içine ekleyip terminali yeniden açın.
- Model yüklenmiyorsa `git lfs pull` ile ağırlıkları indirin ve `/health` durumunu inceleyin.
- İlk bağımlılık kurulumu ve Whisper indirmesi için internet bağlantısı gerekir.
- Sunucu CPU üzerinde ilk açılışta uzun süre ısınabilir. Eşzamanlı kullanım ve cihaz ses yolu ayrıca değerlendirilmelidir.
