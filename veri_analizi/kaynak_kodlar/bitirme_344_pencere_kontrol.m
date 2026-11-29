function bitirme_344_pencere_kontrol
% Existing matched records only; no simulation, training, or repartitioning.
% Both windows contain 25600 samples. Known imposed onset is used.
% pre: nominal [t0-2.2,t0-0.2); event: nominal [t0-0.2,t0+1.8).
[ad,klasor]=uigetfile('*.csv','kayit_envanteri_727.csv dosyasini secin');
if isequal(ad,0), return; end
T=readtable(fullfile(klasor,ad),'Delimiter',',','TextType','string', ...
    'VariableNamingRule','preserve');
assert(all(ismember({'dosyaAdi','tamYol','kaynakKlasor'},T.Properties.VariableNames)), ...
    'Yanlis envanter secildi.');
sec=false(height(T),1);
for k=1:height(T)
    [~,aile]=fileparts(char(T.kaynakKlasor(k)));
    sec(k)=ismember(string(aile),["uzun_uretim_264","calisma_noktasi_testi_80"]);
end
T=T(sec,:); N=height(T); Fs=12800;
assert(N==344 && numel(unique(T.dosyaAdi))==344,'344 benzersiz kayit bekleniyor.');
assert(all(isfile(T.tamYol)),'Envanterdeki kayit dosyalarindan biri eksik.');
preF=zeros(N,84); eventF=zeros(N,84);
family=strings(N,1); stored_label=strings(N,1); group_id=strings(N,1);
meter_seed=zeros(N,1); held_out_profile=false(N,1);
preRaw=containers.Map('KeyType','char','ValueType','any');
preFeature=containers.Map('KeyType','char','ValueType','any');
maxV=containers.Map('KeyType','char','ValueType','double');
maxI=containers.Map('KeyType','char','ValueType','double');
maxF=containers.Map('KeyType','char','ValueType','double');
counts=containers.Map('KeyType','char','ValueType','double');
timing=zeros(N,4);
for k=1:N
    try
        S=load(char(T.tamYol(k)),'sonuc','deney','kosul','ayar','kimlik');
        assert(isfield(S,'sonuc') && isfield(S,'deney'),'Ustveri/kayit eksik.');
        v=double(S.sonuc.kayit.V_sag.x);
        i=double(S.sonuc.kayit.pq_IPCC.x);
        t=double(S.sonuc.kayit.V_sag.t(:));
        assert(isequal(size(v),[128000 3]) && isequal(size(i),[128000 3]),'Boyut farkli.');
        assert(isequal(t,double(S.sonuc.kayit.pq_IPCC.t(:))) && ...
            all(isfinite(t)) && max(abs(diff(t)-1/Fs))<1e-8,'Zaman ekseni farkli.');
        assert(isreal(v) && isreal(i) && all(isfinite(v(:))) && ...
            all(isfinite(i(:))),'Gecersiz sinyal.');
        t0=S.deney.olayBaslangici_s;
        ilkPre=round((t0-2.2)*Fs)+1;
        ilkEvent=round((t0-0.2)*Fs)+1;
        ip=ilkPre+(0:2*Fs-1); ie=ilkEvent+(0:2*Fs-1);
        assert(ip(1)>=1 && ie(end)<=numel(t),'Pencere kayit disinda.');
        assert(t(ip(end))<t0-0.19,'Olay oncesi pencere olaya fazla yakin.');
        xp=[v(ip,:) i(ip,:)]; xe=[v(ie,:) i(ie,:)];
        [preF(k,:),names]=kosuOzellikleri(xp,Fs);
        eventF(k,:)=kosuOzellikleri(xe,Fs);
        assert(all(isfinite(preF(k,:))) && all(isfinite(eventF(k,:))),'Gecersiz ozellik.');
        [~,aile]=fileparts(char(T.kaynakKlasor(k))); family(k)=string(aile);
        stored_label(k)=string(S.kosul);
        meter_seed(k)=double(S.ayar.olcerSecim.tohum);
        group_id(k)="meter_seed_"+string(meter_seed(k));
        key=char(group_id(k));
        if ~isKey(preRaw,key)
            preRaw(key)=xp; preFeature(key)=preF(k,:);
            maxV(key)=0; maxI(key)=0; maxF(key)=0; counts(key)=1;
        else
            ref=preRaw(key); delta=abs(xp-ref);
            maxV(key)=max(maxV(key),max(max(delta(:,1:3))));
            maxI(key)=max(maxI(key),max(max(delta(:,4:6))));
            maxF(key)=max(maxF(key),max(abs(preF(k,:)-preFeature(key))));
            counts(key)=counts(key)+1;
        end
        timing(k,:)=[t(ip(1))-t0,t(ip(end))-t0,t(ie(1))-t0,t(ie(end))-t0];
    catch hata
        error('Kayit %d/%d | %s\n%s',k,N,char(T.dosyaAdi(k)),hata.message);
    end
    if mod(k,25)==0 || k==N
        fprintf('Iki pencere kontrolu: %d / %d\n',k,N); drawnow;
    end
end
meta=table(T.dosyaAdi,family,stored_label,group_id,meter_seed,held_out_profile, ...
    'VariableNames',{'file_name','family','stored_label','group_id','meter_seed','held_out_profile'});
grupAdlari=sort(string(keys(preRaw)))'; ng=numel(grupAdlari);
vdelta=zeros(ng,1); idelta=zeros(ng,1); fdelta=zeros(ng,1); nk=zeros(ng,1);
for j=1:ng
    key=char(grupAdlari(j)); vdelta(j)=maxV(key); idelta(j)=maxI(key);
    fdelta(j)=maxF(key); nk(j)=counts(key);
end
assert(ng==86 && all(nk==4),'86 dortlu grup bekleniyor.');
checks=table(grupAdlari,nk,vdelta,idelta,fdelta,'VariableNames', ...
    {'group_id','n_records','max_abs_voltage_difference_V', ...
    'max_abs_current_difference_A','max_abs_feature_difference'});
cikti=tempname(klasor); mkdir(cikti);
writetable([meta array2table(preF,'VariableNames',cellstr(names))], ...
    fullfile(cikti,'features_pre_event_2s_344.csv'));
writetable([meta array2table(eventF,'VariableNames',cellstr(names))], ...
    fullfile(cikti,'features_event_aligned_2s_344.csv'));
writetable(checks,fullfile(cikti,'pre_event_group_checks_86.csv'));
writetable([meta(:,1) array2table(timing,'VariableNames', ...
    {'pre_first_relative_s','pre_last_relative_s','event_first_relative_s','event_last_relative_s'})], ...
    fullfile(cikti,'window_timestamps_344.csv'));
copyfile([mfilename('fullpath') '.m'],fullfile(cikti,[mfilename '.m']));
fprintf('\nTamamlandi: 344 kayit, 86 grup, iki adet 2 s pencere.\n');
fprintf('Olay oncesi ham sinyalleri birebir ayni olan grup: %d / 86\n', ...
    nnz(vdelta==0 & idelta==0));
fprintf('Olay oncesi 84 ozelligi birebir ayni olan grup: %d / 86\n',nnz(fdelta==0));
fprintf('Bu adimda model egitilmedi; bolum plani degistirilmedi.\n');
fprintf('Cikti klasoru: %s\n',cikti); winopen(cikti);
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