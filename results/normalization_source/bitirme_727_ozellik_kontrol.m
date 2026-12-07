function bitirme_727_ozellik_kontrol
% Read-only source processing. Writes new outputs to a fresh folder.
% Full 10 s features only. NO training, splitting, or final cause labels.
% RMS diagnostics below are non-overlapping block values, NOT the event detector.
[ad, klasor] = uigetfile('*.csv', 'kayit_envanteri_727.csv dosyasini secin');
if isequal(ad,0), disp('Islem iptal edildi.'); return; end
T = readtable(fullfile(klasor,ad), ...
    'Delimiter', ',', ...
    'TextType', 'string', ...
    'VariableNamingRule', 'preserve');
assert(all(ismember({'dosyaAdi','tamYol','kaynakKlasor'}, ...
    T.Properties.VariableNames)), 'Envanter sutunlari eksik.');
N = height(T);
assert(N==727, '727 satir bekleniyor.');
assert(numel(unique(T.tamYol))==N, 'Yinelenen dosya yolu var.');
assert(numel(unique(T.dosyaAdi))==N, 'Yinelenen dosya adi var.');
assert(all(isfile(T.tamYol)), 'Envanterde bulunamayan dosya var.');
Fs = 12800;
F = zeros(N,84);
family = strings(N,1);
stored_label = strings(N,1);
group_id = strings(N,1);
meter_seed = nan(N,1);
warning_count = nan(N,1);
v_rms_min_pu = zeros(N,3);
v_rms_max_pu = zeros(N,3);
i_rms_max_A = zeros(N,3);
held_out_profile = false(N,1);
for k=1:N
    try
        S = load(char(T.tamYol(k)));
        [v,i,warning_count(k)] = oku(S,Fs);
        [F(k,:),featureNames] = kosuOzellikleri([v i],Fs);
        assert(all(isfinite(F(k,:))), 'Sonlu olmayan ozellik.');
        assert(isfield(S,'olay') && isfield(S,'ayar'), 'Ustveri eksik.');
        [~,family(k)] = fileparts(char(T.kaynakKlasor(k)));
        if isfield(S,'kosul')
            stored_label(k) = string(S.kosul);
        elseif isfield(S.olay,'ad')
            stored_label(k) = string(S.olay.ad);
        end
        % Conservative grouping: never separate records with the same meter seed.
        assert(isfield(S.ayar,'olcerSecim') && ...
            isfield(S.ayar.olcerSecim,'tohum'), 'Olcer tohumu eksik.');
        seed = double(S.ayar.olcerSecim.tohum);
        assert(isscalar(seed) && isfinite(seed) && seed==fix(seed), ...
            'Olcer tohumu gecersiz.');
        meter_seed(k) = seed;
        group_id(k) = "meter_seed_" + string(seed);
        if isfield(S,'deney') && isfield(S.deney,'egitimeDahil')
            held_out_profile(k) = ~logical(S.deney.egitimeDahil);
        end
        % Explicitly preserve this held-out family even if metadata changes.
        held_out_profile(k) = held_out_profile(k) || ...
            family(k)=="ikinci_ruzgar_profili_testi_40";
        rv = reshape(sqrt(mean(reshape(v,256,[],3).^2,1)),[],3);
        ri = reshape(sqrt(mean(reshape(i,256,[],3).^2,1)),[],3);
        v_rms_min_pu(k,:) = min(rv,[],1)/(400/sqrt(3));
        v_rms_max_pu(k,:) = max(rv,[],1)/(400/sqrt(3));
        i_rms_max_A(k,:) = max(ri,[],1);
        clear S v i rv ri
    catch hata
        error('Kayit %d/%d | %s\n%s',k,N,char(T.dosyaAdi(k)),hata.message);
    end
    if mod(k,25)==0 || k==N
        fprintf('Kontrol ve 84 ozellik: %d / %d\n',k,N);
        drawnow;
    end
end
% stored_label is original metadata, NOT a verified final classification label.
meta = table(T.dosyaAdi,family,stored_label,group_id,meter_seed, ...
    held_out_profile,'VariableNames',{'file_name','family','stored_label', ...
    'group_id','meter_seed','held_out_profile'});
features = [meta array2table(F,'VariableNames',cellstr(featureNames))];
checks = [meta table(warning_count) ...
    array2table(v_rms_min_pu,'VariableNames', ...
    {'v_a_block_rms_min_pu','v_b_block_rms_min_pu','v_c_block_rms_min_pu'}) ...
    array2table(v_rms_max_pu,'VariableNames', ...
    {'v_a_block_rms_max_pu','v_b_block_rms_max_pu','v_c_block_rms_max_pu'}) ...
    array2table(i_rms_max_A,'VariableNames', ...
    {'i_a_block_rms_max_A','i_b_block_rms_max_A','i_c_block_rms_max_A'})];
cikti = tempname(klasor);
mkdir(cikti);
writetable(features,fullfile(cikti,'features_full_10s_727.csv'));
writetable(checks,fullfile(cikti,'signal_checks_727.csv'));
% Preserve the exact executed analysis code with the outputs.
copyfile([mfilename('fullpath') '.m'],fullfile(cikti,[mfilename '.m']));
fprintf('\nTamamlandi: %d kayit, %d sayisal ozellik.\n',N,size(F,2));
fprintf('Dalga bicimi yapisal kontrolunu gecen: %d / %d\n',N,N);
fprintf('Kayitli uyari sayisi > 0: %d\n',nnz(warning_count>0));
fprintf('Uyari bilgisi bulunamayan: %d\n',nnz(isnan(warning_count)));
fprintf('Egitim disi profil kaydi: %d\n',nnz(held_out_profile));
fprintf('Cikti klasoru: %s\n',cikti);
winopen(cikti);
end

function [v,i,w] = oku(S,Fs)
adlar = fieldnames(S);
bulunan = 0;
w = NaN;
for j=1:numel(adlar)
    a = S.(adlar{j});
    if ~isstruct(a) || ~isscalar(a) || ~isfield(a,'kayit'), continue; end
    if ~isstruct(a.kayit) || ...
            ~all(isfield(a.kayit,{'V_sag','pq_IPCC'})), continue; end
    bulunan = bulunan+1;
    v = double(a.kayit.V_sag.x);
    i = double(a.kayit.pq_IPCC.x);
    tv = double(a.kayit.V_sag.t(:));
    ti = double(a.kayit.pq_IPCC.t(:));
    assert(isequal(size(v),[128000 3]) && ...
        isequal(size(i),[128000 3]), 'Kanal boyutu farkli.');
    assert(numel(tv)==128000 && isequal(tv,ti) && isreal(tv) && ...
        all(isfinite(tv)) && all(diff(tv)>0) && ...
        max(abs(diff(tv)-1/Fs))<1e-8, '12.8 kHz ortak zaman ekseni farkli.');
    assert(isreal(v) && isreal(i) && ...
        all(isfinite(v(:))) && all(isfinite(i(:))), 'Gecersiz dalga bicimi.');
    if isfield(a,'uyari') && isnumeric(a.uyari) && ...
            isscalar(a.uyari) && isfinite(a.uyari) && a.uyari>=0
        w = double(a.uyari);
    end
end
assert(bulunan==1, 'Tek bir PCC kayit yapisi bekleniyor.');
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