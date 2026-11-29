function pq_ek_test_32saat
% PQ_EK_TEST_32SAAT 42 matched groups x 4 conditions; about 32 hours.
% Uses the existing school model/runner without modifying them.
% Output is a NEW folder. Re-running validates and skips saved runs.
% A source reduction is an input label, not automatically a detected PCC sag.
% Matched groups MUST stay together in later ML partitions.
%
% Design: three source-drop depths x two durations x seven operating points.
% Every group has its own operating point and a matched four-condition set.
% Fresh simulation realizations for evaluation of the FROZEN model only.
% Do not use these runs for model/feature/threshold selection or training.
% Same simulator and scenario families: NOT field validation.
% Fixed wind within each run; this is NOT a new turbulence dataset.
% Runtime is estimated, not guaranteed. Stop only between groups.
%
% Start: pq_ek_test_32saat

okul = 'C:\Users\admin\Desktop\Aydan Topçu Bitirme Projesi MATLAB';
assert(isfolder(okul), 'Proje klasoru bulunamadi: %s', okul);
cd(okul);
addpath(okul, '-begin');

mdl = 'grid_pq_master';
modelYolu = fullfile(okul, [mdl '.slx']);
runnerYolu = fullfile(okul, 'pq_ornek_kos_accel.m');
olcerYolu = fullfile(okul, 'pq_olcum_modeli.m');
assert(isfile(modelYolu) && isfile(runnerYolu) && isfile(olcerYolu), ...
    'Model, kosu fonksiyonu veya olcum fonksiyonu eksik.');
assert(strcmpi(which('pq_ornek_kos_accel'), runnerYolu), ...
    'Baska klasordeki kosu fonksiyonu secili.');
assert(strcmpi(which('pq_olcum_modeli'), olcerYolu), ...
    'Baska klasordeki olcum fonksiyonu secili.');
assert(contains(fileread(runnerYolu), 'Simulink.sdi.clear'), ...
    'Gecici kayit temizligi bulunan guncel runner gerekiyor.');
assert(startsWith(tempdir, 'D:\', 'IgnoreCase', true), ...
    'Beklenen gecici klasor D: diskinde olmali.');

if ~bdIsLoaded(mdl)
    load_system(modelYolu);
end
assert(strcmpi(get_param(mdl, 'FileName'), modelYolu), ...
    'Baska bir grid_pq_master modeli acik.');
assert(strcmp(get_param(mdl, 'Dirty'), 'off'), ...
    'Modelde kaydedilmemis degisiklik var. Once inceleyin.');
assert(strcmp(get_param([mdl '/PV_Evirici'], 'ModelType'), ...
    'Switching devices'), 'Anahtarlamali PV modeli gerekli.');

sablonYolu = fullfile(okul, 'veri_seti', 'sebeke_cukuru_0041.mat');
assert(isfile(sablonYolu), 'Ayar sablonu bulunamadi: %s', sablonYolu);
sablon = load(sablonYolu, 'ayar');
assert(isfield(sablon, 'ayar') && ...
    sablon.ayar.oturma_s == 5 && sablon.ayar.olcer, ...
    '5 s baslangic ve etkin olcum modeli bekleniyor.');
temelAyar = sablon.ayar;
if ~isfield(temelAyar, 'olcerSecim')
    temelAyar.olcerSecim = struct;
end
if isfield(temelAyar.olcerSecim, 'fs_Hz')
    assert(temelAyar.olcerSecim.fs_Hz == 12800, ...
        '12.8 kHz olcum ayari bekleniyor.');
end
if isfield(temelAyar, 'kayitlar')
    assert(all(ismember({'V_sag','pq_IPCC'}, temelAyar.kayitlar)), ...
        'Gerilim ve PCC akim kayitlari eksik.');
end

cikti = fullfile(okul, 'ek_test_32saat_20261128');
if ~isfolder(cikti), mkdir(cikti); end
provenans = fullfile(cikti, 'kod_ve_kaynak');
if ~isfolder(provenans), mkdir(provenans); end

uretimSurumu = 'supplementary_grid_load_test_v1_20261128';
modelSHA256 = dosyaHash(modelYolu);
runnerSHA256 = dosyaHash(runnerYolu);
olcerSHA256 = dosyaHash(olcerYolu);

% Confirm the simulator matches the dataset used before model freezing.
eskiYol = fullfile(okul, 'uzun_uretim_264', 'u56_001_referans.mat');
assert(isfile(eskiYol), 'Onceki uretim referansi eksik: %s', eskiYol);
eskiKaynak = load(eskiYol, 'modelSHA256', 'runnerSHA256', 'olcerSHA256');
assert(all(isfield(eskiKaynak, {'modelSHA256','runnerSHA256','olcerSHA256'})), ...
    'Onceki uretimin kaynak ozetleri eksik.');
assert(strcmp(modelSHA256, eskiKaynak.modelSHA256) && ...
    strcmp(runnerSHA256, eskiKaynak.runnerSHA256) && ...
    strcmp(olcerSHA256, eskiKaynak.olcerSHA256), ...
    'Model/runner/olcum kodu onceki veri setinden farkli. Uretim baslatilmadi.');

% Keep exact input code/model copies. Existing copies are never overwritten.
kopyalar = {modelYolu, runnerYolu, olcerYolu, ...
    [mfilename('fullpath') '.m']};
for k = 1:numel(kopyalar)
    [~, ad, uzanti] = fileparts(kopyalar{k});
    kopya = fullfile(provenans, [ad uzanti]);
    if isfile(kopya)
        assert(strcmp(dosyaHash(kopya), dosyaHash(kopyalar{k})), ...
            'Arsivlenmis kod/model farkli: %s. Eski klasoru degistirmeyin.', ad);
    else
        [ok, mesaj] = copyfile(kopyalar{k}, kopya);
        assert(ok, 'Kaynak kopyalanamadi: %s', mesaj);
    end
end

bosAlanKontrol(cikti, tempdir);
turler = {'referans','sebeke','yuk','sebeke_yuk'};
derinlikler = [0.08 0.151 0.19];  % source-amplitude reduction, not retained pu
sureler = [0.155 0.230];        % seconds
grupSayisi = 42;
toplam = 4 * grupSayisi;
butce_s = 32 * 3600;
yeni = 0;
mevcut = 0;
sureGecmisi = [];
oturum = tic;
gunluk = fullfile(cikti, 'uretim_gunlugu.txt');

yaz(gunluk, sprintf('\nBaslangic: %s | Hedef: %d kosu | Butce: 32 saat', ...
    datestr(now, 'yyyy-mm-dd HH:MM:SS'), toplam));
fprintf('YENI TEST: 42 grup, 168 kosu; yaklasik 32 saat.\n');
fprintf('Bu kayitlar yalnizca sabit model degerlendirmesi icindir.\n');
fprintf('Kayit klasoru: %s\n', cikti);
fprintf('Bir kosu yaklasik 12-14 dakika surebilir.\n');

for grup = 1:grupSayisi
    parametreTohumu = 9340000 + grup;
    akim = RandStream('mt19937ar', 'Seed', parametreTohumu);
    u = rand(akim, 1, 5);
    derinlikNo = mod(grup - 1, 3) + 1;
    sureNo = mod(floor((grup - 1)/3), 2) + 1;

    deney = struct;
    deney.grup = grup;
    deney.grupKimligi = sprintf('ek32_%03d', grup);
    deney.kullanim = 'supplementary_frozen_model_evaluation_only';
    deney.parametreTohumu = parametreTohumu;
    deney.olcerTohumu = 9350000 + grup;
    deney.P0_W = 8000 + 8000*u(1);
    deney.Q0_var = 0.33 * deney.P0_W;
    deney.isinim_Wm2 = 600 + 400*u(2);
    deney.ruzgar_m_s = 9 + 4*u(3);
    deney.olayBaslangici_s = 3 + 2*u(4);
    deney.kaynakDusus_pu = derinlikler(derinlikNo);
    deney.cukurSuresi_s = sureler(sureNo);
    deney.yukArtisi_W = 2000 + 8000*u(5);

    ayar = temelAyar;
    ayar.olcerSecim.tohum = deney.olcerTohumu;
    hedefler = cell(1,4);
    for tur = 1:4
        hedefler{tur} = fullfile(cikti, ...
            sprintf('ek32_%03d_%s.mat', grup, turler{tur}));
    end
    eksik = nnz(~cellfun(@isfile, hedefler));
    if eksik > 0
        if isempty(sureGecmisi)
            tahmin_s = 765;
        else
            tahmin_s = median(sureGecmisi(max(1,end-7):end));
        end
        % Do not begin a new group if it is unlikely to fit in this session.
        if toc(oturum) + 1.03*eksik*tahmin_s + 120 > butce_s
            yaz(gunluk, '32 saatlik butceye yaklasildi; yeni gruba girilmedi.');
            break
        end
        bosAlanKontrol(cikti, tempdir);
        assert(strcmp(dosyaHash(modelYolu), modelSHA256) && ...
            strcmp(dosyaHash(runnerYolu), runnerSHA256) && ...
            strcmp(dosyaHash(olcerYolu), olcerSHA256), ...
            'Uretim sirasinda kaynak dosyalardan biri degisti.');
    end

    for tur = 1:4
        sira = 4*(grup - 1) + tur;
        kosul = turler{tur};
        kimlik = sprintf('ek32_%03d_%s', grup, kosul);
        hedef = hedefler{tur};
        olay = struct;
        olay.ad = kosul;
        olay.sure_s = 10;
        olay.isinim = [0 deney.isinim_Wm2; 10 deney.isinim_Wm2];
        olay.ruzgar = [0 deney.ruzgar_m_s; 10 deney.ruzgar_m_s];
        olay.sebeke = [0 1; 10 1];
        olay.yuk = [0 deney.P0_W deney.Q0_var; ...
                    10 deney.P0_W deney.Q0_var];
        t0 = deney.olayBaslangici_s;
        if tur == 2 || tur == 4
            olay.sebeke = [t0 1-deney.kaynakDusus_pu; ...
                          t0+deney.cukurSuresi_s 1];
        end
        if tur == 3 || tur == 4
            P1 = deney.P0_W + deney.yukArtisi_W;
            Q1 = 0.33 * P1;
            olay.yuk = [0 deney.P0_W deney.Q0_var; ...
                        t0 deney.P0_W deney.Q0_var; ...
                        t0+0.02 P1 Q1; 10 P1 Q1];
        end

        try
            if isfile(hedef)
                eski = load(hedef);
                assert(isfield(eski, 'uretimSurumu') && ...
                    strcmp(eski.uretimSurumu, uretimSurumu) && ...
                    isequaln(eski.olay, olay) && ...
                    isequaln(eski.ayar, ayar) && ...
                    isequaln(eski.deney, deney) && ...
                    strcmp(eski.kosul, kosul) && ...
                    strcmp(eski.kimlik, kimlik) && ...
                    strcmpi(eski.modelYolu, modelYolu) && ...
                    strcmp(eski.modelSHA256, modelSHA256) && ...
                    strcmp(eski.runnerSHA256, runnerSHA256) && ...
                    strcmp(eski.olcerSHA256, olcerSHA256), ...
                    'Mevcut kayit beklenen ayarlarla uyusmuyor: %s', kimlik);
                pccKontrol(eski.sonuc, kimlik);
                mevcut = mevcut + 1;
                fprintf('Mevcut ve dogrulandi: %s\n', kimlik);
                clear eski
                continue
            end

            yaz(gunluk, sprintf('\n[%d/%d] Basladi: %s', sira, toplam, kimlik));
            kosuSaati = tic;
            sonuc = pq_ornek_kos_accel(olay, ayar);
            kosuSuresi_s = toc(kosuSaati);
            pccKontrol(sonuc, kimlik);
            assert(isfield(sonuc, 'uyari') && isnumeric(sonuc.uyari) && ...
                isscalar(sonuc.uyari) && sonuc.uyari == 0, ...
                'Kosuda uyari var; incelenmeden uretime devam edilmiyor: %s', kimlik);
            kayitZamani = datestr(now, 'yyyy-mm-dd HH:MM:SS');

            gecici = [tempname(cikti) '.mat'];
            save(gecici, 'sonuc', 'olay', 'ayar', 'modelYolu', ...
                'deney', 'kosul', 'kimlik', 'kosuSuresi_s', ...
                'uretimSurumu', 'modelSHA256', 'runnerSHA256', ...
                'olcerSHA256', 'kayitZamani', '-v7.3');
            % Verify the written file before assigning its final run name.
            kontrol = load(gecici, 'sonuc', 'kimlik');
            assert(strcmp(kontrol.kimlik, kimlik), 'Yazilan kimlik farkli.');
            pccKontrol(kontrol.sonuc, kimlik);
            clear kontrol
            assert(~isfile(hedef), 'Hedef dosya zaten mevcut: %s', hedef);
            [ok, mesaj] = movefile(gecici, hedef);
            assert(ok, 'Kayit tasinamadi: %s', mesaj);
            yeni = yeni + 1;
            sureGecmisi(end+1) = kosuSuresi_s; %#ok<AGROW>
            yaz(gunluk, sprintf('Kaydedildi: %s | %.1f s | Uyari: %d', ...
                kimlik, kosuSuresi_s, sonuc.uyari));
            clear sonuc
            % The MAT is now saved and re-read. Release temporary SDI data.
            Simulink.sdi.clear;
        catch hata
            yaz(gunluk, sprintf('DURDU: %s\n%s', kimlik, ...
                getReport(hata, 'extended', 'hyperlinks', 'off')));
            rethrow(hata);
        end
    end
end

bulunan = dir(fullfile(cikti, 'ek32_*.mat'));
yaz(gunluk, sprintf(['\nKuyruk sonu | Yeni: %d | Mevcut: %d | ' ...
    'Dosya: %d / %d | Kalan: %d | Oturum: %.2f saat'], ...
    yeni, mevcut, numel(bulunan), toplam, toplam-numel(bulunan), ...
    toc(oturum)/3600));
fprintf('Yeniden devam etmek icin: pq_ek_test_32saat\n');
end

function pccKontrol(sonuc, kimlik)
assert(isstruct(sonuc) && isfield(sonuc, 'kayit') && ...
    all(isfield(sonuc.kayit, {'V_sag','pq_IPCC'})), ...
    'PCC kanallari eksik: %s', kimlik);
V = sonuc.kayit.V_sag;
I = sonuc.kayit.pq_IPCC;
t = V.t(:);
assert(isequal(size(V.x), [128000 3]) && ...
    isequal(size(I.x), [128000 3]) && ...
    numel(t) == 128000 && isequal(t, I.t(:)) && ...
    all(isfinite(t)) && all(diff(t) > 0) && ...
    all(abs(diff(t)-1/12800) < 1e-8) && ...
    abs(t(1) - 0.5/12800) < 1e-7 && ...
    abs(t(end) - (10-0.5/12800)) < 1e-7 && ...
    all(isfinite(V.x(:))) && all(isfinite(I.x(:))), ...
    'PCC zaman/boyut/sonluluk kontrolu basarisiz: %s', kimlik);
end

function hash = dosyaHash(yol)
fid = fopen(yol, 'rb');
assert(fid >= 0, 'Dosya okunamadi: %s', yol);
kapat = onCleanup(@() fclose(fid)); %#ok<NASGU>
bayt = fread(fid, Inf, '*uint8');
md = java.security.MessageDigest.getInstance('SHA-256');
md.update(typecast(bayt, 'int8'));
hash = lower(reshape(dec2hex(typecast(md.digest(), 'uint8'), 2).', 1, []));
end

function bosAlanKontrol(cikti, geciciKlasor)
f1 = java.io.File(cikti);
f2 = java.io.File(geciciKlasor);
bos1 = double(f1.getUsableSpace())/2^30;
bos2 = double(f2.getUsableSpace())/2^30;
assert(bos1 >= 20 && bos2 >= 20, ...
    'Bos alan azaldi. Kayit diski: %.1f GiB; gecici disk: %.1f GiB.', ...
    bos1, bos2);
end

function yaz(gunluk, mesaj)
fprintf('%s\n', mesaj);
fid = fopen(gunluk, 'a');
assert(fid >= 0, 'Gunluk dosyasi acilamadi: %s', gunluk);
kapat = onCleanup(@() fclose(fid)); %#ok<NASGU>
fprintf(fid, '%s\n', mesaj);
end

