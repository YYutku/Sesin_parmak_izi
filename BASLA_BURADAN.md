# Başla buradan

Bu sayfa, projeyi GitHub’dan yeni bir Windows bilgisayara indirip sunucuyu ve Android uygulamasını çalıştırmak içindir.

## 1. Bir kez gerekli programları kurun

Git ve Git LFS, Python 3.11, Flutter SDK ve Android Studio kurulu olmalıdır.

- [Git for Windows](https://git-scm.com/download/win) ve [Git LFS](https://git-lfs.com/)
- [Python](https://www.python.org/downloads/) — Windows için 3.11 sürümünü ve Python Launcher’ı kurun.
- [Flutter kurulumu](https://docs.flutter.dev/install) ve [Android kurulumu](https://docs.flutter.dev/platform-integration/android/setup) — Flutter SDK’yı PATH’e ekleyin. Android Studio içinde Android SDK’yı kurun.

PowerShell’i açın ve komutları sırayla çalıştırın.

```powershell
git --version
git lfs version
py -3.11 --version
flutter doctor -v
flutter doctor --android-licenses
```

## 2. Projeyi indirin

Depo herkese açıktır. Projeyi indirmek için GitHub hesabına giriş yapmanız gerekmez. Aşağıdaki komutlar projeyi kullanıcı klasörünüze indirir. Değişiklik göndermek için depo yazma yetkisi ve kimlik doğrulama gerekir.

```powershell
cd $HOME
git lfs install
git clone https://github.com/YYutku/Sesin_parmak_izi.git
cd Sesin_parmak_izi
git lfs pull
```

Model dosyaları toplam yaklaşık 1,7 GB yer kaplar. İndirme tamamlanana kadar bekleyin. Depoyu daha önce indirdiyseniz yeniden klonlamak yerine proje klasöründe `git pull` ve `git lfs pull` çalıştırın.

## 3. Sunucuyu açın

Proje klasöründeki PowerShell penceresinde çalıştırın.

```powershell
.\server\setup_server.cmd
.\server\start_server.cmd
```

Kurulum ilk seferde yapılır. Sunucunun çalıştığı pencereyi açık tutun. Modelin ilk yüklenmesi zaman alabilir. Yeni bir PowerShell penceresinde `Invoke-RestMethod http://127.0.0.1:8000/health` komutunu çalıştırın. `status` değeri `ok` olmalıdır.

## 4. Android uygulamasını açın

Yeni bir PowerShell penceresinde proje klasörüne gidin. Projeyi 2. adımda indirdiyseniz şu komutları kullanın.

```powershell
cd "$HOME\Sesin_parmak_izi\app_flutter"
flutter pub get
flutter devices
flutter run
```

Gerçek telefon kullanıyorsanız geliştirici seçeneklerinde USB hata ayıklamayı açın, telefonu USB ile bağlayın ve bağlantıya izin verin. Android emülatörü de kullanabilirsiniz.

## 5. Uygulamayı sunucuya bağlayın

Bilgisayarda `ipconfig` yazın. Telefonu bilgisayarla aynı ağa bağlayın. Uygulamada sağ üstteki menüden Ayarlar bölümüne girin ve sunucu adresini yazın. Örnek adres `http://192.168.1.25:8000` şeklindedir. IP adresini bilgisayarınızın IPv4 adresiyle değiştirin. Android emülatöründe `http://10.0.2.2:8000` kullanın.

Mikrofon ve erişilebilirlik izinlerini uygulamanın yönlendirmesiyle açın. Görüşmeyi hoparlöre alın ve analizi başlatın. Çağrı sırasında ses erişimi Android cihazının ses yönlendirmesine bağlıdır.

## Bir sorun olursa

- Bağlantı kurulamıyorsa sunucunun açık olduğunu, IP adresini ve Windows güvenlik duvarının özel ağda 8000 portuna izin verdiğini kontrol edin.
- Model yüklenmiyorsa proje klasöründe `git lfs pull` çalıştırın.
- Ayrıntılar için [Windows kurulum kılavuzuna](docs/kurulum_windows.md) bakın.
