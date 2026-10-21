# Yenilenebilir Enerji Sistemlerinde Güç Kalitesi Analizi

Zehra Aydan Topçu — Bitirme Projesi
Danışman: Öğr. Gör. Basri Erdoğan

## Amaç
Yenilenebilir enerji sistemlerindeki fiziksel değişimlerin güç kalitesine etkisini modellemek ve fiziksel nedenlerin veri odaklı olarak ayırt edilebilirliğini araştırmak.

## Yazılım
MATLAB R2024b, Simulink ve Simscape Electrical
(Specialized Power Systems blokları).

## Dosyalar
- grid_pq_model.slx: Mevcut elektrik sistemi modeli.
- proje_analizi.m: Sabit girişli kontrol koşusu, RMS olay tespiti ve harmonik analizi.
- referanslari_uygula.m: Raporda önerilen parametre değişikliklerini uygulamak için hazırlanan, henüz çalıştırılarak doğrulanmamış kod.

## Çalıştırma
Dosyaları aynı klasöre indirin ve MATLAB Current Folder olarak bu klasörü seçin.
Command Window'a proje_analizi yazın.

referanslari_uygula.m mevcut model parametrelerini değiştirip kaydeder.
Mevcut kontrol koşusunu incelemek için bu dosyayı çalıştırmak gerekmez.

## Mevcut durum
Model ve analiz kodu danışman tarafından da çalıştırılmış ve aynı kontrol koşusu sonuçları elde edilmiştir. Fiziksel doğrulama devam etmektedir.

Öncelikli işler:
- PV akımındaki sayısal salınımın ve matris uyarılarının giderilmesi.
- Şebeke parametrelerinin düzenlenmesi.
- Kapalı çevrim evirici kontrolünün kurulması.

Veri seti üretimi ve makine öğrenmesi aşamaları henüz tamamlanmamıştır.
