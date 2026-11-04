# Yenilenebilir Enerji Sistemlerinde Güç Kalitesi Analizi

Zehra Aydan Topçu — Bitirme Projesi
Danışman: Öğr. Gör. Basri Erdoğan

## Amaç
PV ve rüzgâr kaynaklı fiziksel değişimlerin güç kalitesine etkisini modellemek ve fiziksel nedenlerin veri odaklı ayırt edilebilirliğini araştırmak.

## Güncel sürüm
Bu kayıt, danışmana gönderilen 2 Kasım 2026 sürümüdür.
Ana model grid_pq_master.slx dosyasıdır. Aynı şebekede ortalama ve anahtarlamalı PV seçenekleri ile ortak ortalama Type 4 rüzgâr kolu bulunur.
3 Kasım danışman iyileştirmeleri bu başlangıç sürümüne henüz uygulanmamıştır.

## Gereksinimler
MATLAB R2024b, Simulink ve Simscape Electrical Specialized Power Systems.
Danışman, 2 Kasım modelini R2025b ortamında da çalıştırmış ve ortalama model sonuçlarını yeniden elde etmiştir.

## Çalıştırma sırası
Depoyu klonlayın ve MATLAB Current Folder olarak depo kökünü seçin.

```matlab
addpath(pwd,'-begin');
pq_durum = pq_tek_model('kontrol');
```

Kontrol komutu simülasyon başlatmaz.
İsteğe bağlı kısa başlangıç testleri:

```matlab
pq_kisa_ort = pq_tek_model('kisa','ortalama');
pq_kisa_pwm = pq_tek_model('kisa','anahtarlamali');
```

Her kısa test 0.1 s simülasyondur; kararlı durum doğrulaması değildir.
İsteğe bağlı 2.3 s ışınım deneyleri:

```matlab
pq_ort = pq_tek_model('isinim','ortalama');
pq_pwm = pq_tek_model('isinim','anahtarlamali');
```

Deney ve mod seçimi işlemleri model seçeneğini kaydedebilir; sonuçlar sonuclar klasörüne yazılır.

## Teknik açıklamalar ve sonuçlar
- Model_Kullanim_Kilavuzu.txt: kullanım ve yeniden çalıştırma açıklamaları.
- Model_Gelistirme_ve_Deney_Sonuclari.md: değişiklikler, deneyler ve yorum sınırları.
- PARAMETRE_KAYNAKLARI.csv: parametreler, kaynaklar ve uyarlamalar.
- kanitlar/: seçilmiş sonuç tabloları, grafikler ve küçük MAT özetleri.

Büyük ham simülasyon kayıtları depoya dahil değildir. Ham kayıttan analiz yapan betikler ilgili sonuç dosyalarını ayrıca gerektirir.

## Teknik durum
PLL, dq akım ve DC gerilim kontrolü uygulanmıştır; sabit DC referansı 870 V olup MPPT uygulanmamıştır.
Şebeke parametreleri kaynaklı uyarlamalarla düzenlenmiş; sayısal davranış, zaman adımı, iki PV seçeneği, fiziksel olaylar, harmonikler ve dedektör için seçilmiş testler yapılmıştır.
Bu başlangıç sürümünün akım referansı sınırı 170 A değerindedir. Danışman düşük şebeke geriliminde bu sınırın yetersizliğini belirlemiştir; düzeltme sonraki geliştirmede ele alınacaktır.
Model tabanlı standart karşılaştırmaları tam uygunluk kararı değildir; TDD hesabındaki yük tabanı varsayımsaldır.
Veri seti üretimi ve makine öğrenmesi eğitimi henüz başlamamıştır.

## Önceki sürüm dosyaları
grid_pq_model.slx, proje_analizi.m ve referanslari_uygula.m önceki model sürümüne aittir.
Bu dosyalar güncel master modelin çalıştırma sırasına dahil değildir; referanslari_uygula.m güncel modele uygulanmamalıdır.
