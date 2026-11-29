# Dört koşullu XGBoost: sonuç incelemesi — 23 Kasım 2026

Bu inceleme mevcut model ve bölüm planını değiştirmez. Yeni eğitim yapılmadı.

## Doğrulama

Özellik CSV'si, bölüm planı ve paketteki eğitim kodunun SHA-256 değerleri,
experiment_info.json içindeki değerlerle eşleşti. Kayıt tahminlerinden yeniden
oluşturulan dört confusion matrix dosyalarla eşleşti. Aynı group_id birden
fazla bölüme dağılmıyor. Model yalnızca 84 sinyal özelliği kullanıyor.
Bu kontroller fiziksel girdilerin tüm olası bağımlılıklarını kanıtlamaz.

Validation 22/24, test 24/24, hafif grup değerlendirmesi 79/88,
ayrı çalışma noktası karşılaştırması 76/80. Bu kümeler farklı amaçlarla
kullanıldığından tek bir toplam başarı oranında birleştirilmedi.

## Hata örüntüsü

Validation: iki hata, her iki yönde sebeke <-> sebeke_yuk.
Test: hata yok; yalnızca altı bağımsız eşleşmiş grup mevcut.
Hafif gruplar: dokuz hata, hepsi sebeke_yuk -> sebeke.
Ayrı çalışma noktaları: dört hata, her iki yönde sebeke <-> sebeke_yuk.

Hafif birleşik olaylarda yanlış sınıflandırılan dokuz kaydın yük artışı
2.015–5.767 kW, medyan 4.377 kW. Doğru sınıflandırılan 13 kayıtta
4.321–9.384 kW, medyan 7.425 kW. Aralıklar örtüşür; tek bir yük eşiği
veya kanıtlanmış fiziksel neden ileri sürülemez. Diğer çalışma noktası
parametreleri de değişmektedir. Bu, sonradan yapılan betimsel bir analizdir.

Hatalar her iki düşüş süresinde görülüyor: 155 ms için 5/11 birleşik olay,
230 ms için 4/11 birleşik olay yanlış. Süre tek başına hata açıklaması değil.
Hafif birleşik olay recall =13/22=59.09%; tüm hafif grubun accuracy'si
%89.77 olması bu sınıfa özgü sınırlamayı gizlememeli.

## Dosyalar ve sonraki kontrol

misclassified_15_with_parameters.csv: 15 hatanın parametreleri.
planned_load_step_W grubun planlanan adımıdır; yalnızca sebeke koşulunda
bu yük adımı uygulanmamıştır. applied_load_step_W bunu açıkça ayırır.
mild_combined_all_22.csv: hata ve doğru kayıtları birlikte gösterir.

bitirme_727_hata_gorselleri.m gerçek MAT dalga biçimlerinden MATLAB'de
iki görsel üretir. Grup 013 yanlış tanınan, grup 007 doğru tanınan bir
hafif birleşik olay örneğidir. Bu iki örnek başarı bilindikten sonra
betimleme amacıyla seçildi; yeni bağımsız test veya kontrollü yalnızca-yük
karşılaştırması değildir. Gruplar arası ışınım, rüzgâr, başlangıç yükü ve
olay zamanı da farklıdır. Her grubun kendi dört koşulu eşleşmiştir.
Grafikler faz A için 20 ms örtüşmeyen blok RMS değerlerini gösterir;
rapordaki olay dedektörü veya IEC RMS yenileme algoritması değildir.
Dikey çizgiler dayatılan olay başlangıcını ve kaynak düşüşünün bitişini
gösterir; yük artışı düşüşün bitişinde geri alınmaz.

Çalıştırma: .m dosyasını MATLAB'in mevcut klasörüne kaydet,
bitirme_727_hata_gorselleri yaz. Varsayılan veri konumu bulunmazsa
uzun_uretim_264 klasörü seçilir. Yeni simülasyon/eğitim yok; eski veriler
korunur. İki şekil PNG/PDF/FIG ve ilgili sayısal CSV'ler olarak yeni
klasöre kaydedilir. Grafik kodu burada MATLAB'de çalıştırılmadı.

Bu sonuçlar tam 10 s özetlerine ait. Olay öncesi kontrol, zaman penceresi
karşılaştırması, grup düzeyinde belirsizlik ve dedektör kontrolleri ayrıca
yapılmalı. XGBoost önem sıralaması SHAP veya nedensellik kanıtı değildir.
Gözlemlenen test sonuçlarına göre model ayarları değiştirilip aynı testler
yeni bağımsız başarı iddiası için yeniden kullanılmamalı.
