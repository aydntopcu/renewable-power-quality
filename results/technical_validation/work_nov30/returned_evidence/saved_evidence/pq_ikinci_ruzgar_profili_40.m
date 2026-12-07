%% Ikinci ruzgar profili: 20 eslestirilmis referans/hamle grubu
% Bu kayitlar egitime eklenmez; ayri genelleme testi icindir.
% Profil: sonlu sureli, yumusak kosinus darbesi.
% IEC EOG veya Kaimal profili olarak adlandirilmaz.

okul = 'C:\Users\USER\Desktop\Aydan Topçu Bitirme Projesi MATLAB';
cd(okul);
addpath(okul, '-begin');

assert(startsWith(tempdir, 'D:\', 'IgnoreCase', true), ...
    'MATLAB gecici klasoru D: diskinde olmali.');

kosuBetigi = fullfile(okul, 'pq_ornek_kos_accel.m');
assert(strcmpi(which('pq_ornek_kos_accel'), kosuBetigi), ...
    'Beklenen tek kosu fonksiyonu bulunamadi.');

kosuKodu = fileread(kosuBetigi);
assert(contains(kosuKodu, 'Simulink.sdi.clear'), ...
    'Tek kosu fonksiyonunda gecici depo temizligi bulunamadi.');

mdl = 'grid_pq_master';
modelYolu = fullfile(okul, [mdl '.slx']);

if ~bdIsLoaded(mdl)
    load_system(modelYolu);
end

assert(strcmpi(get_param(mdl, 'FileName'), modelYolu) && ...
    strcmpi(get_param(mdl, 'SimulationMode'), 'accelerator') && ...
    strcmp(get_param([mdl '/PV_Evirici'], 'ModelType'), ...
    'Switching devices'), ...
    'Beklenen anahtarlamali Accelerator modeli acik olmali.');

assert(strcmp(get_param(mdl, 'Dirty'), 'off'), ...
    'Modelde kaydedilmemis degisiklik var.');

cikti = fullfile(okul, 'ikinci_ruzgar_profili_testi_40');
if ~isfolder(cikti)
    mkdir(cikti);
end

% Simulasyon kayitlarindan bagimsiz uretim bilgisi.
uretimBilgisi = struct();
uretimBilgisi.profil = 'finite_duration_raised_cosine';
uretimBilgisi.kullanim = 'held_out_profile_test';
uretimBilgisi.egitimeDahil = false;
uretimBilgisi.IEC_EOG = false;
uretimBilgisi.grupSayisi = 20;
uretimBilgisi.planlananKosu = 40;
uretimBilgisi.kosuKodu = kosuKodu;

% Betik kaydedilerek calistirildiginda kendi kaynak kodunu da sakla.
buBetik = mfilename('fullpath');
if ~isempty(buBetik) && isfile([buBetik '.m'])
    uretimBilgisi.uretimKodu = fileread([buBetik '.m']);
end

bilgiDosyasi = fullfile(cikti, 'uretim_bilgisi.mat');
if ~isfile(bilgiDosyasi)
    save(bilgiDosyasi, 'uretimBilgisi');
end

turler = {'referans', 'hamle'};
yeni = 0;
mevcut = 0;
sureSiniri = false;
bitis = datetime('now') + hours(10);

fprintf('Ikinci ruzgar profili | 20 grup | 40 kosu\n');
fprintf('Bu oturumun sure siniri: %s\n', char(bitis));

for grup = 1:20
    parametreTohumu = 420000 + grup;
    rastgele = RandStream('mt19937ar', 'Seed', parametreTohumu);
    u = rand(rastgele, 1, 3);

    deney = struct();
    deney.grup = grup;
    deney.parametreTohumu = parametreTohumu;
    deney.olcerTohumu = 421000 + grup;
    deney.profilAilesi = 'finite_duration_raised_cosine';
    deney.kullanim = 'held_out_profile_test';
    deney.egitimeDahil = false;
    deney.IEC_EOG = false;

    deney.temelRuzgar_ms = 11;
    deney.hamleGenligi_ms = 1 + 2*u(1);
    deney.hamleSuresi_s = 2 + 2*u(2);
    deney.hamleBaslangici_s = 3 + u(3);

    deney.isinim_Wm2 = 1000;
    deney.P0_W = 10000;
    deney.Q0_var = 3300;

    % 10 ms aralikli girdi; simulasyon fonksiyonu 5 s oturma ekler.
    tR = (0:0.01:10)';
    ruzgar = deney.temelRuzgar_ms * ones(size(tR));

    tau = (tR - deney.hamleBaslangici_s) / deney.hamleSuresi_s;
    etkin = tau >= 0 & tau <= 1;

    ruzgar(etkin) = deney.temelRuzgar_ms + ...
        0.5*deney.hamleGenligi_ms .* ...
        (1 - cos(2*pi*tau(etkin)));

    assert(all(isfinite(ruzgar)) && all(ruzgar > 0), ...
        'Ruzgar profili gecersiz.');

    ayar = struct( ...
        'oturma_s', 5, ...
        'olcer', true, ...
        'olcerSecim', struct('tohum', deney.olcerTohumu), ...
        'kayitlar', {{'V_sag', 'pq_IPCC'}});

    for tur = 1:2
        kosul = turler{tur};
        kimlik = sprintf('rp2_%02d_%s', grup, kosul);
        hedef = fullfile(cikti, [kimlik '.mat']);

        olay = struct();
        olay.ad = ['ikinci_ruzgar_' kosul];
        olay.sure_s = 10;
        olay.isinim = [0 deney.isinim_Wm2; ...
                      10 deney.isinim_Wm2];
        olay.sebeke = [0 1; 10 1];
        olay.yuk = [0 deney.P0_W deney.Q0_var; ...
                    10 deney.P0_W deney.Q0_var];

        if tur == 1
            olay.ruzgar = [0 deney.temelRuzgar_ms; ...
                          10 deney.temelRuzgar_ms];
        else
            olay.ruzgar = [tR ruzgar];
        end

        % Yeniden calistirilirsa tamamlanan kayitlari tekrar uretme.
        if isfile(hedef)
            eski = load(hedef, ...
                'olay', 'ayar', 'deney', 'modelYolu', 'kosul');

            assert(isfield(eski, 'olay') && ...
                isfield(eski, 'ayar') && ...
                isfield(eski, 'deney') && ...
                isfield(eski, 'modelYolu') && ...
                isfield(eski, 'kosul'), ...
                'Mevcut dosyada uretim bilgisi eksik: %s', kimlik);

            assert(isequaln(eski.olay, olay) && ...
                isequaln(eski.ayar, ayar) && ...
                isequaln(eski.deney, deney) && ...
                strcmpi(eski.modelYolu, modelYolu) && ...
                strcmp(eski.kosul, kosul), ...
                'Mevcut kaydin ayarlari farkli: %s', kimlik);

            mevcut = mevcut + 1;
            fprintf('Mevcut: %s\n', kimlik);
            continue
        end

        % Son kosuya yaklasik 16 dakika pay birak.
        if datetime('now') + minutes(16) >= bitis
            fprintf('\nSure siniri yaklasti. Siradaki: %s\n', kimlik);
            sureSiniri = true;
            break
        end

        % D: diskinde en az 30 GB bos alan bulunsun.
        disk = javaObject('java.io.File', 'D:\');
        bosGB = double(disk.getUsableSpace()) / 1024^3;
        assert(bosGB >= 30, ...
            'D: bos alani yetersiz: %.2f GB', bosGB);

        sira = 2*(grup-1) + tur;
        fprintf('\n[%d/40] Basladi: %s\n', sira, kimlik);

        kosuSaati = tic;
        sonuc = pq_ornek_kos_accel(olay, ayar);
        kosuSuresi_s = toc(kosuSaati);

        V = sonuc.kayit.V_sag;
        I = sonuc.kayit.pq_IPCC;
        tv = double(V.t(:));
        ti = double(I.t(:));

        assert(isequal(size(V.x), [128000 3]) && ...
            isequal(size(I.x), [128000 3]), ...
            'PCC kanal boyutlari hatali: %s', kimlik);

        assert(numel(tv) == 128000 && numel(ti) == 128000 && ...
            all(isfinite(tv)) && all(isfinite(ti)) && ...
            max(abs(tv-ti)) < 1e-10 && ...
            all(diff(tv) > 0) && ...
            max(abs(diff(tv)-1/12800)) < 1e-8 && ...
            tv(1) >= 0 && tv(1) < 1/12800 && ...
            abs(tv(end)-10) < 1/12800 && ...
            all(isfinite(V.x(:))) && all(isfinite(I.x(:))), ...
            'PCC kaydi dogrulanamadi: %s', kimlik);

        gecici = [tempname(cikti) '.mat'];
        save(gecici, 'sonuc', 'olay', 'ayar', ...
            'modelYolu', 'deney', 'kosul', 'kimlik', ...
            'kosuSuresi_s', '-v7.3');

        [tasindi, mesaj] = movefile(gecici, hedef);
        assert(tasindi, 'Kayit tasinamadi: %s', mesaj);

        yeni = yeni + 1;

        fprintf('Kaydedildi: %s | %.1f s | Uyari: %d\n', ...
            kimlik, kosuSuresi_s, sonuc.uyari);

        clear sonuc V I
    end

    if sureSiniri
        break
    end
end

fprintf('\nKuyruk sonu | Yeni: %d | Mevcut: %d | Kalan: %d\n', ...
    yeni, mevcut, 40-yeni-mevcut);