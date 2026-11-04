# Model Gelistirme ve Deney Sonuclari

Ogrenci: Zehra Aydan Topcu. Tarih: 2 Kasim 2026.
Bu not mevcut model duzeltmelerini ve secilen deney kanitlarini tanimlar. Tum proje veya standart uygunlugu tamamlandi anlamina gelmez. Veri seti uretimine gecilmedi.

## Sayisal davranis ve kapali cevrim
Eski 7 Ekim kaydi yaklasik 1019 V / 33.19 kW ve buyuk isaret degistiren PV akimi iceriyordu. Tarihsel once/sonra grafigindeki sonra izi 31 Ekim surumune aittir. Sebeke, kontrol, ruzgar tipi/hizi ve zaman adimi degistigi icin tek-parametre etkisi olarak yorumlanmaz.
Son PCC olcumlu anahtarlamali isinim kaydi 2 Kasim 00:15 kosusudur: uc pencerede ortalama DC gerilimi yaklasik 869.94 / 870.05 / 870.03 V, PV gucu 83.042 / 42.075 / 83.043 kW; negatif PV ornegi yok. Ayrintili calisma CSVsi secildi.
Yeni LCL ile ham PV akim RMS sapmalari onceki kontrolde yaklasik 0.0620 / 0.0151 / 0.0609 A; yari elektrik adiminda benzer duzeydedir. Bunlar akimin kendi ortalamasina gore sapmadir; THD veya referans takip hatasi degildir.
LCL2 yari-adim deneyi PWM=0.390625 us ve kontrol=50 us sabitken elektrik adimini 0.1953125 us yapti. En buyuk faz-temel genlik farki PCCde 0.000445 V, evirici tarafinda 0.03286 A; 20 ms ortalama DC gerilim gecis farki en cok 0.8451 V, PV guc farki 0.004893 kW. Bu secili metriklerde duyarlilik kontroludur; tum frekanslarda yakinssama kaniti degildir.
PLL, dq PI akim ve DC PI kontrolu mevcut; 870 V sabit referans kullanilir, MPPT yok. Akim PI hesabi uygulanan L1 ile eslenmistir. Akim referansi siniri 170 A ve degisim siniri iki yonde 5000 A/s.

## Sebeke ve ruzgar
Trafo 500 kVA / 25-0.4 kV, CIGRE kaynakli seri R=0.01 pu ve X=0.04 pu. Seri hat ve yukler kaynak tablosundaki uyarlamadir; tam benchmark kopyasi degildir. Yaklasik LV esdegeri R=0.00419756 ohm, L=43.0224371 uH, X/R=3.2199414 ve Ssc=11.3052613 MVA. Bu hesap manyetizasyon/paralel yukleri ihmal eder; IEC 60909 veya fiziksel kisa devre testi degildir.
Uretim tabanli SCR=111.2958088, PV STC gucunun 83.1285 kVA varsayimi ve ruzgar 18.45 kVA toplamina dayanir. Bu taban, IEEE 519 Isc/IL yuk oraniyla ayni kavram olarak sunulmaz.
Iki PV seceneginde ortak Type4 ortalama ruzgar vardir. Turbin H=5.097936158 s mekanik guc tabaninda, jenerator H=0.627706840 s VA tabanindadir. Toplam H=5.215849382 s, 18.45 kVA tabaninda. MathWorks 1.5 MW referansindan normalize edilmis uyarlamadir; tanimlanmis ticari kucuk turbinin olculmus verisi degildir.

## Fiziksel olaylar ve iki evirici secenegi
Ayni ortalama modelde 70 s sabit, kaynakli bulut ve EOG deneyleri tamamlandi. Sabit referans yeniden kullanildi. Ilgili kosu dokumlerinde matris/ornekleme uyari metni bulunmadigi bildirildi; bu sonuc yalniz o kayitlara aittir.
Bulut: Jiang ve Iqbal (2018), DOI 10.1155/2018/5409069 bolum 4.1 girisinin +25 s kaydirilmasi; 35-50 s 1000->500 ve 50-65 s geri donus. PV gucu yaklasik 83.04->42.09 kW; sabit kosuya gore en buyuk PCC farki -0.105055 yuzde nominal, guc tabanli tahmin -0.107440 yuzde. Sag olusmadi.
Ruzgar: 40-50.5 s IEC2005 EOG, secilmis IIB zarfi. D=70 m / hub=84 m buyuk referans geometri girdisidir; kucuk turbinin boyutlari veya sinif sertifikasi degildir. Giris 9.5298-15.0586 m/s, taban 11 m/s. PCC farki -0.005187 / +0.015421 yuzde nominal; tahmin -0.005292 / +0.015843 yuzde. Sag/swell olusmadi. Rotorun olay sonrasi sifir farka tam dondugu iddia edilmez.
Son surum ortalama/PWM karsilastirmasi 2 Kasim 16:12 ortalama ve 00:15 anahtarlamali kaynaklarindandir. Giris, LCL, kontrol zamanlamasi ve atalet kayitlari eslesti. En buyuk faz-temel genlik farki PCCde 0.0058471 V, evirici tarafinda 0.37901 A, net PCCde 0.37889 A; en buyuk faz farki 0.20867 derece. Karsilastirma 20 ms merkezli pencere/10 ms guncellemedir; THD esdegerligi anlamina gelmez.

## Harmonikler ve sönumleme
Son PCC olcumlu anahtarlamali kayitta evirici oncesi LCL akimi pq_Iinv ile net trafo/bara akimi pq_IPCC ayridir. PCC isareti sebekeden baraya ithalat pozitif.
Uc adet 200 ms pencerede 50 Hz temel ve 2-50 merkez harmonik THD hesaplandi; once/donus ayni 1000 W/m2 seviyesi, dusuk 500 W/m2. Iki farkli isletim noktasi vardir. Maksimum merkez-harmonik THD: PCC gerilimi 0.038836%, evirici tarafi akimi 0.98244%, net PCC akimi 0.95450%. 5-25 kHz bant RMS degerleri ayridir; THDye karistirilmaz.
PCC kosullu TDD, harmonik merkezleri ve komsu 5 Hz kutularinin alt gruplarindan hesaplanir. Brut 7.2 kW + 3.487119 kvar LV yukun 400 V nominal akimi 11.5470053 A payda varsayimi ile 4.6016-5.9517% elde edilir. Bu yuk, net PCC talep projeksiyonu degildir; filtre/konvertor reaktif kompanzasyonu ve kayiplari icermez. Bagimsiz gercek IL tanimli degil: dogrulanmis TDD NaN kalir. Uretim modeli tabani 146.615936 A ile bulunan baska yuzdeler TDD diye sunulmaz.
Model tabanli toplam/tekil harmonik on karsilastirmasinda 18 satirin tamami secilen sinirlarin altindadir: temel-disi RMS evirici tarafinda en cok 3.0066%, net PCCde 0.52318%; tekil harmonik/sinir orani en cok 0.35901 ve 0.29757. Bu degerler sirayla 119.985655 ve 146.615936 A model referanslarini kullanir; gercek AC plaka veya maksimum talep akimi olarak sunulmaz.
Son PCC ara-harmonik incelemesi mevcut ham kaydin 200 ms pencerelerinde yeniden hesaplandi. Harmoniklere komsu +/-5 Hz kutulari disarida tutularak 100-2450 Hz arasindaki 47 ic bandin RMS toplami, komsu harmonik sinirlarinin kucuguyle karsilastirildi; ayrintilar son_PCC_ara_harmonik kaydindadir. Bu sinirli bant incelemesi tam frekans kapsami veya sertifikasyon degildir. IEEE 1547deki harmonik-sira limitlerinin 50 Hz modelde uygulanmasi muhendislik karsilastirmasidir.
IEEE 519-2022 madde 5.2 evirici uretimi baskin tesisleri uygulanabilir IEEE 1547 gibi standartlara yonlendirir. IEEE 1547 bireysel harmonik on karsilastirmasi ve tum temel-disi RMS incelemesi kayitlidir; dogrulanmis AC plaka akimi/RPA tanimli degil, sertifikasyon karari yok. Kisa kosu ve 200 ms pencereler IEEE 519 gunluk/haftalik istatistikleri degildir; Type4 hala oturuyor olabilir.
Pasif LCL esdegerinin rezonansi 2289.729 Hz, sonum orani 0.16865, kutuplarin gercek kisimlari negatiftir. Rezonans ciftinin sonumlu frekansi 2256.93 Hz. 30.2525 W seri RC nominal 50 Hz kaybi, PWM dahil toplam kayip degildir. Pasif indirgenmis devre, sayisal PI/PLL/gecikmeler ve tum paralel kollarin kapali cevrim kararlilik kaniti degildir.

## Dedektor
Bir nominal cevrim RMS penceresi her yarim cevrimde yenilenir; sabit nominal gerilim tabani, cok fazli ilk gecis/son toparlanma, 2% histerezis, sag ve swell bulunur. Sabit nominal zaman izgara uygulamasidir; IEC Class A sertifikasi degildir.
Transient kanali onceki cevrim farki, esik, baslangic ve tepe zamanini verir. Esik nominal faz tepesinin 5%idir; 25 ms olu zaman yakin olaylari kacirabilir. Adaylar otomatik fiziksel kok neden etiketi degildir.
Dort sentetik etiketli test gecti. Eski paralel yuk/kesici modelinde bir aday: baslangic 25.0027109375 s, tepe 25.00490625 s, 27.4546 V. Bu, son modelde yeniden yapilmis kesici deneyi degildir.
Guncel isinim kaydinda 0.8-2.3 s, sabit/bulut/EOG ortalama kayitlarinda 30-70 s araliginda sag, swell veya transient adayi bulunmadi. Bu negatif kontroller tek basina genel algilama dogrulugu veya PWM transient testi degildir.

## Dosya tutarliligi ve acik sinirlar
Bu notla birlikte gomulu kod ve parametre dokumu mevcut SLXten yeniden okundu. Eski belgeler kontrol_noktasi altinda yedeklendi; elektrik devresi ve calistirici degistirilmedi. Buyuk ham kayitlar, eski kurulum betikleri, Workspace ve cache arsive alinmadi. collection_manifest.csv kaynak surumlerini ayirir; SHA256SUMS.txt yalniz secilen inceleme dosyalarini kapsar.
Yorum sinirlari: TDD yuk tabani ve DER akim tabani varsayimlari aciktir; bagimsiz ticari AC plaka verisi, uzun sureli standart istatistikleri ve tam sayisal kapali cevrim kararlilik ispati sunulmaz. Bunlar secili model testlerinden turetilmis bir sertifikasyon iddiasina donusturulmez. Mevcut duzeltmeler ve testler danismanin teknik degerlendirmesine sunulur.
Git/README, ara rapor, Gantt ve formlar bu teknik dosya duzenlemesinin kapsaminda degildir. Veri seti, siniflandirma ve gercek veriyle dogrulama sonraki proje asamalaridir.
