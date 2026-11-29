# Geliştirme sonucunun kontrolü — 23 Kasım 2026

Girdi ve çalıştırılan kod SHA-256 değerleri sonuç paketiyle eşleşti.
Dört CV bölmesinin her birinde 8 iç değerlendirme grubu /24 eğitim grubu var;
grubun dört koşulu ayrılmıyor. Kat ortalamaları ve standart sapmaları doğrulandı.
84 özellik: 96/128 doğru. 12 özellik:123/128 doğru. 96 özellik:123/128 doğru.
12 ve 96 özellikli modellerin dört ortak hatası var. Yalnızca 12 özellikli
model u56_023_referans kaydında, yalnızca 96 özellikli model
u56_020_sebeke_yuk kaydında hata yapıyor. Bunlar özellik gruplarından birinin
kesin üstünlüğünü göstermez. Önceden tanımlanan seçim kuralı 96 özelliği seçti.
Seçilen model 24 geliştirme doğrulama kaydının tamamını doğru sınıflandırdı.
Bu 24 kayıt yeni bağımsız test değildir.

Seçilen model ve özellik tasarımı artık sabit tutulmalıdır. 192 eski test/
hafif-grup/karşılaştırma kaydına uygulamak ancak geliştirme sonrası betimsel
karşılaştırmadır; özellik tasarımı önceki test hatalarından etkilenmiştir.
Bu değerlendirmeye göre yeniden ayar seçip aynı verilerde bağımsız başarı
iddiası kurulamaz. Yeni özellikler ek olay öncesi bağlam ve bilinen simülasyon
başlangıcı kullanır. Fiziksel neden sınıfları doğrudan sag/swell etiketleri değildir.

bitirme_degisim_karsilastirma_192.m, önceki özellik çıkarma koduyla AYNI
12 değişim özelliğini kalan 192 kayıttan çıkarır. Pencere veya özellik formülü
değişmez. Eğitim veya tahmin yapmaz. MATLAB'de çalıştırılmalıdır.
Önce partition_plan_727.csv, sonra kayit_envanteri_727.csv seçilir.
Yeni klasöre delta_rms_comparison_192.csv ve delta_rms_diagnostics_192.csv
kaydedilir. Kaynak veriler ve mevcut model değiştirilmez.
