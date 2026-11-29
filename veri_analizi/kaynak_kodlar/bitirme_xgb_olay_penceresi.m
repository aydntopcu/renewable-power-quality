%% Bitirme projesi - PCC kosularindan XGBoost ozellik tablosu
veriKlasoru = 'C:\Users\ayzet\Desktop\Bitirme_Veri_Yedek';
ciktiKlasoru = 'C:\Users\ayzet\Desktop\Bitirme_XGBoost';

siniflar = ["sebeke_cukuru"; "yuk_adimi"];
sinifAdetleri = [60; 60];
Fs = 12800;

nToplam = sum(sinifAdetleri);
kosuID = strings(nToplam, 1);
neden = strings(nToplam, 1);
bolum = strings(nToplam, 1);
ozellikler = [];
ozellikAdlari = strings(1, 0);

% Her ana sinifta 42 egitim, 9 dogrulama, 9 test kosusu.
bolmeRng = RandStream('mt19937ar', 'Seed', 20261116);
satir = 0;

for k = 1:numel(siniflar)
    nSinif = sinifAdetleri(k);
    sinifBolumu = repmat("pilot", nSinif, 1);

    if k <= 3
        sira = randperm(bolmeRng, nSinif);
        sinifBolumu(sira(1:42)) = "train";
        sinifBolumu(sira(43:51)) = "validation";
        sinifBolumu(sira(52:60)) = "test";
    end

    for n = 1:nSinif
        satir = satir + 1;
        kimlik = sprintf('%s_%04d', char(siniflar(k)), n);
        dosya = fullfile(veriKlasoru, [kimlik '.mat']);

        try
            [v, i] = pccOku(dosya, Fs);
            olayVerisi = load(dosya, 'olay');
if siniflar(k) == "sebeke_cukuru"
    profil = olayVerisi.olay.sebeke;
    ilkDegisim = find(profil(:, 2) ~= 1, 1);
    assert(~isempty(ilkDegisim), 'Sebeke degisimi bulunamadi: %s', kimlik);
    baslangic = profil(ilkDegisim, 1);
else
    profil = olayVerisi.olay.yuk;
    ilkDegisim = find(any(profil(:, 2:3) ~= profil(1, 2:3), 2), 1);
    assert(~isempty(ilkDegisim) && ilkDegisim > 1, ...
        'Yuk adimi bulunamadi: %s', kimlik);
    baslangic = profil(ilkDegisim - 1, 1);
end
ilkOrnek = round((baslangic - 0.2) * Fs) + 1;
sonOrnek = ilkOrnek + 2 * Fs - 1;
assert(ilkOrnek >= 1 && sonOrnek <= size(v, 1), ...
    'Olay penceresi kayit disina cikiyor: %s', kimlik);
pencere = ilkOrnek:sonOrnek;
            [degerler, adlar] = kosuOzellikleri([v(pencere, :) i(pencere, :)], Fs);
            if satir == 1
                ozellikAdlari = adlar;
                ozellikler = zeros(nToplam, numel(degerler));
            end

            assert(all(isfinite(degerler)), 'Sonlu olmayan ozellik var.');
            ozellikler(satir, :) = degerler;
            kosuID(satir) = string(kimlik);
            neden(satir) = siniflar(k);
            bolum(satir) = sinifBolumu(n);
        catch hata
            error('Ozellik cikarimi durdu | %s | %s', kimlik, hata.message);
        end
    end

    fprintf('%s: %d kosu islendi.\n', char(siniflar(k)), nSinif);
end

meta = table(kosuID, neden, bolum, ...
    'VariableNames', {'run_id', 'cause_label', 'split'});
sayisal = array2table(ozellikler, 'VariableNames', cellstr(ozellikAdlari));
tablo = [meta sayisal];

if ~isfolder(ciktiKlasoru)
    mkdir(ciktiKlasoru);
end

assert(height(tablo) == 120 && width(sayisal) == 84, ...
    '120 kosu ve 84 sayisal ozellik bekleniyor.');

writetable(tablo, fullfile(ciktiKlasoru, 'xgb_pcc_event_aligned_features.csv'));

fprintf('Olay penceresi: %d train | %d validation | %d test | %d ozellik\n', ...
    nnz(bolum == "train"), nnz(bolum == "validation"), ...
    nnz(bolum == "test"), width(sayisal));

%% Yerel fonksiyonlar

function [v, i] = pccOku(dosya, Fs)
    veri = load(dosya);
    adlar = fieldnames(veri);

    % Pilot kaydinda sonuc degiskeninin adi farkli olabilir.
    for j = 1:numel(adlar)
        aday = veri.(adlar{j});
        if ~isstruct(aday) || ~isscalar(aday) || ~isfield(aday, 'kayit')
            continue
        end

        kayit = aday.kayit;
        if ~isstruct(kayit) || ~all(isfield(kayit, {'V_sag', 'pq_IPCC'}))
            continue
        end

        v = double(kayit.V_sag.x);
        i = double(kayit.pq_IPCC.x);
        tv = double(kayit.V_sag.t(:));
        ti = double(kayit.pq_IPCC.t(:));

        assert(isequal(size(v), [128000 3]) && ...
               isequal(size(i), [128000 3]), 'Beklenmeyen kanal boyutu.');
        assert(numel(tv) == 128000 && isequal(tv, ti) && ...
               all(isfinite(tv)) && max(abs(diff(tv) - 1/Fs)) < 1e-8, ...
               'Ortak 12.8 kHz zaman ekseni dogrulanamadi.');
        assert(all(isfinite(v(:))) && all(isfinite(i(:))), ...
               'PCC kaydinda NaN veya Inf var.');
        return
    end

    error('PCC gerilim ve akim kanallari bulunamadi.');
end

function [degerler, adlar] = kosuOzellikleri(x, Fs)
    kanallar = ["v_a", "v_b", "v_c", "i_a", "i_b", "i_c"];
    metrikler = ["rms_median", "rms_min", "rms_max", "rms_std", ...
                 "thd_median_pct", "thd_max_pct", ...
                 "h5_median_pct", "h7_median_pct", ...
                 "haar_d" + string(1:6) + "_energy_ratio"];
    degerler = zeros(1, numel(kanallar) * numel(metrikler));
    adlar = strings(size(degerler));

    nPeriyot = Fs / 50;
    nFFT = Fs / 5;                 % 0.2 s = 10 nominal periyot
    harmonikBin = 1 + (1:50) * 10;  % 50 Hz temel, 5 Hz FFT adimi

    for c = 1:numel(kanallar)
        y = x(:, c);

        rms50 = sqrt(mean(reshape(y, nPeriyot, []).^2, 1));

        spektrum = abs(fft(reshape(y, nFFT, []), [], 1));
        harmonikler = spektrum(harmonikBin, :);
        temel = harmonikler(1, :);
        assert(all(temel > 0), 'Bir FFT penceresinde 50 Hz temel sifir.');

        thd = 100 * sqrt(sum(harmonikler(2:50, :).^2, 1)) ./ temel;
        h5 = 100 * harmonikler(5, :) ./ temel;
        h7 = 100 * harmonikler(7, :) ./ temel;

        % Ortonormal Haar DWT. Her detay seviyesinin enerjisi,
        % ortalamasi cikarilmis sinyalin toplam enerjisine oranlanir.
        a = y - mean(y);
        toplamEnerji = sum(a.^2);
        assert(toplamEnerji > 0, 'Kanal enerjisi sifir.');
        oranlar = zeros(1, 6);

        for seviye = 1:6
            tek = a(1:2:end);
            cift = a(2:2:end);
            detay = (tek - cift) / sqrt(2);
            a = (tek + cift) / sqrt(2);
            oranlar(seviye) = sum(detay.^2) / toplamEnerji;
        end

        idx = (c-1) * numel(metrikler) + (1:numel(metrikler));
        degerler(idx) = [median(rms50), min(rms50), max(rms50), ...
                        std(rms50), median(thd), max(thd), ...
                        median(h5), median(h7), oranlar];
        adlar(idx) = kanallar(c) + "_" + metrikler;
    end
end