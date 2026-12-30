# Android derleme notları

`flutter create . --platforms=android,ios` ile platform klasörleri oluşturulduktan sonra
aşağıdaki ayarları yapın; paketlerin (record, permission_handler, flutter_tts) çalışması için gereklidir.

## 1. `android/app/build.gradle` → `defaultConfig`

```gradle
defaultConfig {
    applicationId "com.sesin_parmak_izi.app"
    minSdkVersion 24          // record 5.x ve permission_handler 11.x için en az 23; 24 güvenli
    targetSdkVersion 34
    versionCode flutterVersionCode.toInteger()
    versionName flutterVersionName
}
```

## 2. `android/app/build.gradle` → Java 17

```gradle
compileOptions {
    sourceCompatibility JavaVersion.VERSION_17
    targetCompatibility JavaVersion.VERSION_17
}
kotlinOptions {
    jvmTarget = '17'
}
```

## 3. Manifest

Bu depodaki `app_flutter/android/app/src/main/AndroidManifest.xml` dosyasını,
`flutter create` tarafından üretilen dosyanın üzerine kopyalayın (izinler eklidir).

## 4. Çağrı sesi hakkında

Android 10'dan itibaren üçüncü taraf uygulamalar çağrı hattındaki karşı taraf sesini
doğrudan kaydedemez (`VOICE_CALL` / `VOICE_DOWNLINK` kaynakları yalnızca sistem ve
varsayılan telefon uygulamasına açıktır). Bu nedenle uygulama görüşme hoparlördeyken
`MIC` kaynağından gelen sesi analiz eder ve AEC/gürültü bastırma kapalı tutulur —
açık olsaydı sistem hoparlörden gelen sesi yankı sayıp bastırırdı.

Operatör entegrasyonu (şebeke tarafında ses kopyası) veya varsayılan telefon
uygulaması rolü (`RoleManager.ROLE_DIALER`) ile bu sınır aşılabilir; her ikisi de
kurumsal izin gerektirir ve yol haritasındadır.

## 5. Arka planda çalışma

`record` paketi uygulama arka plandayken kaydı sürdürebilmek için ön plan servisi
gerektirir. Manifestteki `FOREGROUND_SERVICE_MICROPHONE` izni eklenmiştir; kalıcı
bildirim göstermek için `flutter_foreground_task` gibi bir paket eklenebilir.
Mevcut sürümde koruma, uygulama ön plandayken çalışır.
