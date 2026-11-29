function bitirme_ek_test_96_ozellik
% Feature extraction only. No prediction, fitting or selection.
root='C:\Users\ayzet\Desktop\Bitirme_Veri_Yedek\ek_test_32saat_20261128';
base='C:\Users\ayzet\Desktop\Bitirme_XGBoost';
[ad,yol]=uigetfile('*.csv','Eski features_full_10s_727.csv dosyasini secin');
if isequal(ad,0),return;end
old=readtable(fullfile(yol,ad),'Delimiter',',','TextType','string','VariableNamingRule','preserve');
assert(height(old)==727 && ismember('meter_seed',old.Properties.VariableNames));
assert(all(isfinite(old.meter_seed)) && isempty(intersect(old.meter_seed,9350001:9350037)),'Eski olcer tohumu cakismasi.');
[ad,yol]=uigetfile('*.json','frozen_selected_model.json dosyasini secin');
if isequal(ad,0),return;end
mp=fullfile(yol,ad);
assert(strcmp(dosyaHash(mp),'acbce4588f1c5eb02bfb047b37b25791ff16f706c7d7076456b4c79c2ebc5a41'),'Model hash farkli.');
m=jsondecode(fileread(mp));
modelNames=string(m.learner.feature_names(:))';
d=dir(fullfile(root,'ek32_*.mat')); N=numel(d); Fs=12800;
assert(N==148);
F=zeros(N,96); file_name=strings(N,1); group_id=file_name; target_4class=file_name;
meter_seed=zeros(N,1); parameter_seed=meter_seed; source_drop_pu=meter_seed; duration_s=meter_seed;
preRaw=cell(37,1); counts=zeros(37,1); seen=false(37,4);
classes=["referans","sebeke","yuk","sebeke_yuk"];
channels=["v_a","v_b","v_c","i_a","i_b","i_c"];
deltaNames=reshape([channels+"_early_delta_pct";channels+"_late_delta_pct"],1,[]);
for k=1:N
 S=load(fullfile(d(k).folder,d(k).name)); E=S.deney; g=E.grup;
 c=find(classes==string(S.kosul));
 assert(isscalar(c) && g>=1 && g<=37 && g==fix(g));
 assert(~seen(g,c) && strcmp(d(k).name,sprintf('ek32_%03d_%s.mat',g,classes(c))));
 seen(g,c)=true;
 assert(strcmp(E.kullanim,'supplementary_frozen_model_evaluation_only') && E.parametreTohumu==9340000+g && E.olcerTohumu==9350000+g);
 assert(strcmp(S.uretimSurumu,'supplementary_grid_load_test_v1_20261128') && S.sonuc.uyari==0);
 assert(strcmp(S.modelSHA256,'d1943df7c46d39e73a88bf9fd92f25848b93890a5254e51695cd12e2e49bb3cb'));
 assert(strcmp(S.olcerSHA256,'026f6f500f35457e39bd49cb586b394cd17820a81c34d0b1036c49036bcd111f'));
 assert(strcmp(S.runnerSHA256,'2f5a75d0318cad571d6a949b301f50b5eef1f10eb87a731336e87ee410a7783a'));
 v=double(S.sonuc.kayit.V_sag.x); i=double(S.sonuc.kayit.pq_IPCC.x); t=double(S.sonuc.kayit.V_sag.t(:));
 assert(isequal(size(v),[128000 3]) && isequal(size(i),[128000 3]) && numel(t)==128000);
 assert(isequal(t,double(S.sonuc.kayit.pq_IPCC.t(:))) && all(isfinite(t)) && max(abs(diff(t)-1/Fs))<1e-8);
 assert(isreal(v) && isreal(i) && all(isfinite(v(:))) && all(isfinite(i(:))));
 y=[v i]; t0=E.olayBaslangici_s;
 ip0=round((t0-2.2)*Fs)+1+(0:2*Fs-1);
 ie0=round((t0-0.2)*Fs)+1+(0:2*Fs-1);
 assert(ip0(1)>=1 && ie0(end)<=numel(t));
 xp=y(ip0,:);
 if counts(g)==0,preRaw{g}=xp;else,assert(isequal(xp,preRaw{g}),'Olay oncesi grup sinyali farkli: %d',g);end
 counts(g)=counts(g)+1;
 [f,names]=kosuOzellikleri(y(ie0,:),Fs);
 ip=round((t0-1.2)*Fs)+1+(0:Fs-1);
 ie=round((t0+0.04)*Fs)+1+(0:round(0.1*Fs)-1);
 il=round((t0+0.4)*Fs)+1+(0:Fs-1);
 assert(ip(1)>=1 && il(end)<=numel(t));
 rpre=sqrt(mean(y(ip,:).^2,1)); rearly=sqrt(mean(y(ie,:).^2,1)); rlate=sqrt(mean(y(il,:).^2,1));
 assert(all(rpre>1e-6));
 early=100*(rearly-rpre)./rpre; late=100*(rlate-rpre)./rpre;
 F(k,:)=[f reshape([early;late],1,[])];
 assert(all(isfinite(F(k,:))) && isequal([names deltaNames],modelNames));
 file_name(k)=string(d(k).name); group_id(k)=string(E.grupKimligi); target_4class(k)=string(S.kosul);
 meter_seed(k)=E.olcerTohumu; parameter_seed(k)=E.parametreTohumu; source_drop_pu(k)=E.kaynakDusus_pu; duration_s(k)=E.cukurSuresi_s;
 if mod(k,20)==0 || k==N,fprintf('Ozellik: %d / %d\n',k,N);end
end
assert(all(counts==4) && all(seen(:)), '37 tam dortlu grup bekleniyor.');
out=tempname(base);mkdir(out);
T=[table(file_name,group_id,target_4class,meter_seed,parameter_seed,source_drop_pu,duration_s) array2table(F,'VariableNames',cellstr(modelNames))];
writetable(T,fullfile(out,sprintf('supplementary_features_96_%d.csv',N)));
writetable(table(modelNames','VariableNames',{'feature'}),fullfile(out,'feature_names.csv'));
copyfile([mfilename('fullpath') '.m'],fullfile(out,[mfilename '.m']));
fprintf('Kayit: %d | Ozellik: 96 | Tam grup: %d\n',N,nnz(counts==4));
fprintf('Eski olcer tohumu cakismasi: 0 | Model hash ve ozellik sirasi: OK\n');
fprintf('Tahmin ve egitim yapilmadi. Cikti: %s\n',out);
end

function h=dosyaHash(p)
fid=fopen(p,'rb');assert(fid>=0);cl=onCleanup(@()fclose(fid));
b=fread(fid,Inf,'*uint8');md=java.security.MessageDigest.getInstance('SHA-256');md.update(typecast(b,'int8'));
h=lower(reshape(dec2hex(typecast(md.digest(),'uint8'),2).',1,[]));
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