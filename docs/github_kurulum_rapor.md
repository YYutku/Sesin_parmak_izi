# Rapor için kurulum ve erişilebilirlik açıklaması

Projenin kaynak kodu, mobil uygulama ve sunucu bileşenleri ayrı klasörlerde düzenlenerek GitHub üzerinden başka bilgisayarlara aktarılabilecek biçimde hazırlanmıştır. Büyük model ağırlıkları Git Large File Storage (Git LFS) ile yönetilir. Böylece kaynak kodu ile model dosyaları aynı depo sürümü üzerinden edinilebilir. Python bağımlılıkları sunucu klasöründe, Flutter bağımlılıkları mobil uygulamanın yapılandırmasında tanımlanmıştır.

Yeni bir Windows bilgisayarda depo klonlandıktan sonra model dosyaları indirilir. Sunucu için Python sanal ortamı oluşturulur ve gerekli paketler kurulur. Android uygulaması Flutter ve Android geliştirme araçlarıyla çalıştırılır. Mobil uygulamadaki sunucu adresi, kullanılan bilgisayarın ağ adresine göre ayarlanır. Ayrıntılı adımlar proje deposundaki Windows kurulum kılavuzunda açıklanmıştır.

Canlı analizde ses kayıt dosyası oluşturulmaz. Ses akışı analiz amacıyla sunucuya iletilir ve geçici olarak işlenir. Uygulamanın çağrı sırasında ses alabilmesi Android cihazının izinlerine ve ses yönlendirmesine bağlıdır. Farklı cihazlarda çalışmanın ve uçtan uca başarımın doğrulanması için ek saha değerlendirmesi gerekir.

Bu bölüm dağıtım düzenini açıklar. Başka bir bilgisayarda gerçekleştirilen kurulumun tarihi, cihaz özellikleri ve gözlenen sonuçlar varsa proje günlüğüne ayrıca eklenmelidir.
