function bitirme_degisim_ozellikleri
% Development-only feature extraction: 128 train + 24 validation records.
% No test, mild held-out, or previous comparison records are read.
% Known imposed simulation onset; not automatic event detection.
% Per channel: early and late RMS changes relative to pre-event RMS (%).
[ad,yol]=uigetfile('*.csv','partition_plan_727.csv dosyasini secin');
if isequal(ad,0),return;end
planYolu=fullfile(yol,ad);
P=readtable(planYolu,'Delimiter',',','TextType','string', ...
    'VariableNamingRule','preserve');
assert(all(ismember({'file_name','partition','group_id','target_4class'}, ...
    P.Properties.VariableNames)),'Bolum plani sutunlari eksik.');
P=P(ismember(P.partition,["train","validation"]),:);
assert(height(P)==152 && nnz(P.partition=="train")==128 && ...
    nnz(P.partition=="validation")==24,'128 egitim +24 dogrulama bekleniyor.');
assert(numel(unique(P.file_name))==152 && numel(unique(P.group_id))==38, ...
    '152 benzersiz kayit ve 38 grup bekleniyor.');
assert(all(P.family=="uzun_uretim_264"),'Beklenmeyen deney ailesi.');
assert(all(ismember(P.target_4class,["referans","sebeke","yuk","sebeke_yuk"])), ...
    'Beklenmeyen sinif.');
assert(all(ismember(P.source_drop_pu,[0.151 0.19])),'Beklenmeyen kaynak seviyesi.');
[ad,yol]=uigetfile('*.csv','kayit_envanteri_727.csv dosyasini secin');
if isequal(ad,0),return;end
envanterYolu=fullfile(yol,ad);
T=readtable(envanterYolu,'Delimiter',',','TextType','string', ...
    'VariableNamingRule','preserve');
assert(all(ismember({'dosyaAdi','tamYol'},T.Properties.VariableNames)), ...
    'Yanlis envanter dosyasi.');
assert(numel(unique(T.dosyaAdi))==height(T),'Envanterde tekrar var.');
[bulundu,sira]=ismember(P.file_name,T.dosyaAdi);
assert(all(bulundu),'Plan kayitlari envanterde bulunamadi.');
T=T(sira,:);
assert(all(isfile(T.tamYol)),'Kayit dosyalarindan biri bulunamadi.');
Fs=12800; N=height(P);
kanallar=["v_a","v_b","v_c","i_a","i_b","i_c"];
adlar=strings(1,12); x=zeros(N,12); diyag=zeros(N,18); zaman=zeros(N,6);
for c=1:6
    adlar(2*c-1)=kanallar(c)+"_early_delta_pct";
    adlar(2*c)=kanallar(c)+"_late_delta_pct";
end
for k=1:N
    try
        S=load(char(T.tamYol(k)),'sonuc','deney','kosul','ayar','kimlik');
        assert(string(S.kimlik)+".mat"==P.file_name(k) && ...
            string(S.kosul)==P.target_4class(k),'Dosya/etiket uyusmazligi.');
        assert("meter_seed_"+string(S.ayar.olcerSecim.tohum)==P.group_id(k), ...
            'Grup kimligi uyusmazligi.');
        t0=S.deney.olayBaslangici_s;
        t=double(S.sonuc.kayit.V_sag.t(:));
        v=double(S.sonuc.kayit.V_sag.x);
        i=double(S.sonuc.kayit.pq_IPCC.x);
        assert(isequal(size(v),[128000 3]) && isequal(size(i),[128000 3]), ...
            'Kanal boyutlari farkli.');
        assert(numel(t)==128000 && isequal(t,double(S.sonuc.kayit.pq_IPCC.t(:))) && ...
            all(isfinite(t)) && max(abs(diff(t)-1/Fs))<1e-8,'Zaman ekseni farkli.');
        assert(isreal(v) && isreal(i) && all(isfinite(v(:))) && ...
            all(isfinite(i(:))),'Gecersiz dalga bicimi.');
        % Fixed physical windows; no record-dependent selection or threshold tuning.
        ip=round((t0-1.2)*Fs)+1+(0:Fs-1);
        ie=round((t0+0.04)*Fs)+1+(0:round(0.1*Fs)-1);
        il=round((t0+0.4)*Fs)+1+(0:Fs-1);
        assert(ip(1)>=1 && il(end)<=numel(t),'Pencere kayit disinda.');
        y=[v i];
        rpre=sqrt(mean(y(ip,:).^2,1));
        rearly=sqrt(mean(y(ie,:).^2,1));
        rlate=sqrt(mean(y(il,:).^2,1));
        % Numerical denominator guard; fail instead of silently clipping.
        assert(all(rpre>1e-6),'Olay oncesi RMS sifira fazla yakin.');
        early=100*(rearly-rpre)./rpre;
        late=100*(rlate-rpre)./rpre;
        for c=1:6
            x(k,2*c-1)=early(c);x(k,2*c)=late(c);
        end
        diyag(k,:)=[rpre rearly rlate];
        zaman(k,:)=[t(ip(1))-t0,t(ip(end))-t0, ...
            t(ie(1))-t0,t(ie(end))-t0,t(il(1))-t0,t(il(end))-t0];
        assert(all(isfinite(x(k,:))),'Sonlu olmayan degisim ozelligi.');
    catch hata
        error('Kayit %d/%d | %s\n%s',k,N,char(P.file_name(k)),hata.message);
    end
    if mod(k,25)==0 || k==N
        fprintf('Degisim ozellikleri: %d / %d\n',k,N);drawnow;
    end
end
cikti=tempname(fileparts(planYolu));mkdir(cikti);
writetable([P array2table(x,'VariableNames',cellstr(adlar))], ...
    fullfile(cikti,'delta_rms_train_validation_152.csv'));
diyagAdlari=[kanallar+"_pre_rms",kanallar+"_early_rms",kanallar+"_late_rms"];
writetable([P(:,{'file_name','partition','group_id'}) ...
    array2table(diyag,'VariableNames',cellstr(diyagAdlari)) ...
    array2table(zaman,'VariableNames',{'pre_first_s','pre_last_s', ...
    'early_first_s','early_last_s','late_first_s','late_last_s'})], ...
    fullfile(cikti,'delta_rms_diagnostics_152.csv'));
copyfile([mfilename('fullpath') '.m'],fullfile(cikti,[mfilename '.m']));
fprintf('\nTamamlandi: 152 kayit, 12 yeni degisim ozelligi.\n');
fprintf('Test ve hafif olay kayitlari okunmadi. Model egitilmedi.\n');
fprintf('Cikti klasoru: %s\n',cikti);winopen(cikti);
end
