# Yenilenebilir Enerji Sistemlerinde Güç Kalitesi Analizi

Zehra Aydan Topçu — Bitirme Projesi
Danışman — Öğr. Gör. Basri Erdoğan

Proje, PV ve rüzgâr üretimi içeren bir dağıtım şebekesinde güç kalitesi olaylarını ve fiziksel nedenlerin PCC gerilim ve akım kayıtlarından ayırt edilebilirliğini inceler.

## Ana model

[**Anahtarlamalı PV modeli — MATLAB R2024b, Accelerator**](dogrulama_r2024b/grid_pq_master.slx)

Bitirme projesinin güncel simülasyon ve deney modeli `dogrulama_r2024b/grid_pq_master.slx` dosyasıdır. Model, danışmanın yedi iyileştirmesini içerir. PV eviricisi `Switching devices`, simülasyon modu `Accelerator` olarak ayarlanmıştır. Rüzgâr kolu ortalama Tip 4 modelidir.

Accelerator modu önce 2 Kasım çalışma kopyasında denendi, ardından iyileştirilmiş anahtarlamalı modele uygulandı. Ev bilgisayarında aynı rüzgâr hamlesi senaryosunun kayıt dahil süresi Normal modda 64 dk 34 sn, Accelerator tekrarında 26 dk 28 sn oldu. Okul bilgisayarındaki dört pilot deney de bu anahtarlamalı modelle tamamlandı.

### R2024b ile kısa doğrulama

MATLAB R2024b, Simulink, Simscape, Simscape Electrical (Specialized Power Systems) ve Stateflow gerekir.

Yeni bir MATLAB oturumu açın. Current Folder olarak `dogrulama_r2024b` klasörünü seçin ve şu komutları çalıştırın:

```matlab
load_system(fullfile(pwd, 'grid_pq_master.slx'));
olay = struct('ad', 'kisa_kontrol', 'sure_s', 0.3);
ayar = struct('oturma_s', 0.2, 'olcer', true, ...
    'kayitlar', {{'V_sag', 'pq_IPCC'}});
sonuc = pq_ornek_kos_accel(olay, ayar);
save('kisa_kontrol.mat', 'sonuc', '-v7.3');
```

Beklenen çıktı, PCC'nin üç faz gerilimi ve net akımı için 12,8 kHz'de faz başına 3.840 örnektir. Bu kısa koşu modelin açıldığını, simülasyonun çalıştığını ve ölçüm kayıtlarının yazıldığını kontrol eder.

## Arşiv

### 2 Kasım 2026 teslimi

[`grid_pq_master.slx`](arsiv/2026-11-02/grid_pq_master.slx), danışmana gönderilen 2 Kasım sürümüdür. Ortalama ve anahtarlamalı PV seçeneklerini içerir. Bu teslimde DC bara referansı 870 V, aktif akım referansı sınırı 170 A'dır. Güncel çalışma modelinde sınır 200 A olarak uygulanmıştır.

- [Model kullanım kılavuzu](arsiv/2026-11-02/Model_Kullanim_Kilavuzu.txt)
- [Model geliştirme ve deney sonuçları](arsiv/2026-11-02/Model_Gelistirme_ve_Deney_Sonuclari.md)
- [Parametre kaynakları](arsiv/2026-11-02/PARAMETRE_KAYNAKLARI.csv)
- [Doğrulama kayıtları](arsiv/2026-11-02/kanitlar/)
- [Dosya özetleri](arsiv/2026-11-02/SHA256SUMS.txt)

### 2 Kasım deneylerini yeniden çalıştırma

Yeni bir MATLAB oturumunda Current Folder olarak `arsiv/2026-11-02` klasörünü seçin:

```matlab
addpath(pwd,'-begin');
pq_durum = pq_tek_model('kontrol');
```

Kontrol komutu simülasyon başlatmaz. İsteğe bağlı 0,1 s başlangıç ve 2,3 s ışınım deneyleri:

```matlab
pq_kisa_ort = pq_tek_model('kisa','ortalama');
pq_kisa_pwm = pq_tek_model('kisa','anahtarlamali');
pq_ort = pq_tek_model('isinim','ortalama');
pq_pwm = pq_tek_model('isinim','anahtarlamali');
```

Deney ve mod seçimi işlemleri model seçeneğini kaydedebilir. Sonuçlar `sonuclar` klasörüne yazılır. Ham kayıttan analiz yapan betikler ilgili sonuç dosyalarını ayrıca gerektirir.

### Önceki model dosyaları

[Önceki model ve çalıştırma betikleri](arsiv/onceki_surum/) aynı klasörde bulunur. Bu sürümü çalıştırmak için MATLAB Current Folder olarak arşiv klasörünü seçin.
