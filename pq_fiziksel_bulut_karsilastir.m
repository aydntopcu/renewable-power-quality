function result=pq_fiziksel_bulut_karsilastir(referenceFile,eventFile)
% Yalniz kayit okur. Model acmaz/degistirmez, sim baslatmaz.
% 20 ms trailing RMS, 10 ms refresh, fixed 400/sqrt(3) V phase base.
% Nominal 50 Hz time grid; full IEC conformity or root-cause classifier claim yok.
folder=fileparts(mfilename('fullpath'));dest=fullfile(folder,'teslim_kontrolu');
if nargin<1||isempty(referenceFile)
    referenceFile=fullfile(dest,'fiziksel_bulut_sabit_20261101_194910_139.mat');
end
if nargin<2||isempty(eventFile)
    eventFile=fullfile(dest,'fiziksel_bulut_bulut_20261101_205229_407.mat');
end
assert(isfile(referenceFile)&&isfile(eventFile),'Beklenen sabit/bulut kayit dosyasi bulunamadi.');
fprintf('1/2: Sabit referans okunuyor; yeni simulasyon YOK.\n');
a=load(referenceFile,'out','cfg','inputs','transcript');
fprintf('2/2: Bulut kaydi okunuyor; yeni simulasyon YOK.\n');
b=load(eventFile,'out','cfg','inputs','profile','estimate','transcript');
assert(strcmp(a.cfg.scenario,'sabit')&&strcmp(b.cfg.scenario,'bulut')&& ...
    strcmp(a.cfg.mode,'Ortalama')&&strcmp(b.cfg.mode,'Ortalama'), ...
    'Dosyalar beklenen sabit/bulut ortalama kosulari degil.');
assert(isequaln(a.cfg.filter,b.cfg.filter)&&isequaln(a.cfg.windInertia,b.cfg.windInertia)&& ...
    strcmp(a.cfg.timingRevision,b.cfg.timingRevision)&& ...
    abs(a.cfg.electricalStep_s-b.cfg.electricalStep_s)<1e-14&& ...
    all(a.inputs.irradiance_W_m2==1000)&&all(a.inputs.wind_m_s==11)&&all(b.inputs.wind_m_s==11), ...
    'Filtre, atalet, zamanlama veya sabit girisler farkli.');
assert(strcmp(b.profile.revision,'CLOUD_JIANG2018_15S_DOWN_15S_UP_20261101')&& ...
    isequal(b.inputs.time_s(:),[0;35;50;65;70])&& ...
    isequal(b.inputs.irradiance_W_m2(:),[1000;1000;500;1000;1000]), ...
    'Bulut kaydi kaynakla eslenen guncel profil degil.');
[ta,va]=record(a.out.get('V_sag'),3);[tb,vb]=record(b.out.get('V_sag'),3);
VLL=400;base=VLL/sqrt(3);T=.02;
rt=(30.02:.01:70)';
assert(ta(1)<=rt(1)-T&&tb(1)<=rt(1)-T&&ta(end)>=70-1e-8&&tb(end)>=70-1e-8, ...
    'PCC kayit araligi analiz icin yetersiz.');
ra=slidingMean(ta,va.^2,rt,T);rb=slidingMean(tb,vb.^2,rt,T);
ra=sqrt(max(ra,0))/base;rb=sqrt(max(rb,0))/base;dv=rb-ra;
assert(all(isfinite(ra(:)))&&all(isfinite(rb(:))),'PCC RMS hesabinda gecersiz deger var.');
event=rt>=35&rt<=65.02;pre=rt>=32&rt<35;post=rt>=68&rt<=70;
pcc=table({'A';'B';'C'},min(rb(event,:),[],1)',max(rb(event,:),[],1)', ...
    (100*min(dv(event,:),[],1))',(100*max(dv(event,:),[],1))', ...
    (100*max(abs(dv(event,:)),[],1))',(100*max(abs(dv(pre,:)),[],1))', ...
    (100*max(abs(dv(post,:)),[],1))', ...
    'VariableNames',{'Phase','CloudMinRMS_pu','CloudMaxRMS_pu','MinDifference_percentNominal', ...
    'MaxDifference_percentNominal','MaxAbsDifference_percentNominal', ...
    'PreEventMaxAbsDifference_percentNominal','PostEventMaxAbsDifference_percentNominal'});
% PV gucu, ayni kola ait Vdc ve ham PV akimi carpimidir; AC PCC gucu degildir.
[tpa,pa,vda]=pvData(a.out);[tpb,pb,vdb]=pvData(b.out);
powerA=slidingMean(tpa,pa,rt,T)/1000;powerB=slidingMean(tpb,pb,rt,T)/1000;
dcA=slidingMean(tpa,vda,rt,T);dcB=slidingMean(tpb,vdb,rt,T);
dPower=powerB-powerA;
maxDrop_kW=-min(dPower(event));
pv=table(mean(powerA(pre)),min(powerB(event)),maxDrop_kW, ...
    min(dcB(event)),max(dcB(event)),max(abs(dPower(post))), ...
    'VariableNames',{'PreEventReferencePV_kW','MinimumCloudPV_kW','MaximumPVDecrease_kW', ...
    'MinDC20msMean_V','MaxDC20msMean_V','PostEventMaxAbsPVDifference_kW'});
estimate=b.estimate;
measuredPowerEstimate_pu=estimate.R_phase_ohm*(1000*dPower)/VLL^2;
comparison=table(100*estimate.deltaV_pu,100*min(measuredPowerEstimate_pu(event)), ...
    min(pcc.MinDifference_percentNominal), ...
    'VariableNames',{'NominalHalfPowerEstimate_percent','PV_DC_ProxyEstimate_percent', ...
    'MostNegativeSimulatedPCCDifference_percentNominal'});
% Sadece bu kayittaki RMS esik gecis sayilari. Sure/IEC uygunluk karari degil.
thresholds=table({'A';'B';'C'},sum(rb(event,:)<.90,1)',sum(rb(event,:)>1.10,1)', ...
    'VariableNames',{'Phase','UpdatesBelow0p90','UpdatesAbove1p10'});
fitDown=rt>=36&rt<=49;fitUp=rt>=51&rt<=64;
c1=polyfit(rt(fitDown)-mean(rt(fitDown)),powerB(fitDown),1);
c2=polyfit(rt(fitUp)-mean(rt(fitUp)),powerB(fitUp),1);
ramps=table(-500/15,500/15,c1(1),c2(1),'VariableNames', ...
    {'IrradianceDown_W_m2_s','IrradianceUp_W_m2_s','PVDown_kW_s','PVUp_kW_s'});
warningCheck=table({'Sabit';'Bulut'}, ...
    [hasMatrixWarning(a.transcript);hasMatrixWarning(b.transcript)], ...
    [contains(lower(a.transcript),'inconsistent sample times');contains(lower(b.transcript),'inconsistent sample times')], ...
    'VariableNames',{'Run','MatrixWarningText','SampleTimeWarningText'});
result=struct('referenceFile',referenceFile,'eventFile',eventFile,'pcc',pcc,'pv',pv, ...
    'estimateComparison',comparison,'ramps',ramps,'thresholds',thresholds, ...
    'warningCheck',warningCheck,'profile',b.profile,'estimate',estimate, ...
    'time_s',rt,'referencePCC_RMS_pu',ra,'cloudPCC_RMS_pu',rb,'PCCDifference_pu',dv, ...
    'referencePV_kW',powerA,'cloudPV_kW',powerB,'referenceDC20ms_V',dcA,'cloudDC20ms_V',dcB, ...
    'PV_DC_ProxyDeltaV_pu',measuredPowerEstimate_pu,'simulationStarted',false, ...
    'scope','Matched average-model cloud scenario. PV DC power is a proxy for AC generation change; DeltaQ=0 approximation omits filter, losses and other branches. No full IEC/IEEE conformity conclusion.');
stamp=char(datetime('now','Format','yyyyMMdd_HHmmss_SSS'));
prefix=fullfile(dest,['fiziksel_bulut_karsilastirma_' stamp]);
result.summaryFile=[prefix '.mat'];save(result.summaryFile,'result');
writetable(pcc,[prefix '_PCC.csv']);writetable(pv,[prefix '_PV.csv']);
fig=figure('Name','Kaynakli bulut: sabit kosuyla karsilastirma','Color','w','Position',[100 80 980 850]);
subplot(4,1,1);plot(b.inputs.time_s,b.inputs.irradiance_W_m2,'LineWidth',1.2);
xlim([30 70]);ylabel('Isinim [W/m^2]');grid on;title('Jiang ve Iqbal (2018) giris senaryosu: zaman kaydirilmis uyarlama');hideToolbar;
subplot(4,1,2);plot(rt,powerA,'--',rt,powerB,'LineWidth',1.1);grid on;xlim([30 70]);
ylabel('PV DC [kW]');legend('Sabit','Bulut','Location','best');hideToolbar;
subplot(4,1,3);plot(rt,rb,'LineWidth',1);grid on;xlim([30 70]);ylabel('PCC RMS [pu]');
legend('A','B','C','Location','best');hideToolbar;
subplot(4,1,4);plot(rt,100*dv,'LineWidth',1);hold on;
plot(rt,100*measuredPowerEstimate_pu,'k--','LineWidth',1);grid on;xlim([30 70]);
ylabel('Fark [% nominal]');xlabel('Zaman [s]');
legend('A','B','C','PV DC gucunden yaklasik tahmin','Location','best');hideToolbar;
exportgraphics(fig,[prefix '.png'],'Resolution',160);
fprintf('\n--- PCC: BULUT / SABIT FARKI ---\n');disp(pcc);
fprintf('\n--- PV DC GUC VE GERILIM ---\n');disp(pv);
fprintf('\n--- TAHMIN / SIMULASYON ---\n');disp(comparison);
fprintf('\n--- RAMPA EGIMLERI ---\n');disp(ramps);
fprintf('\n--- RMS ESIK KONTROLU ---\n');disp(thresholds);disp(warningCheck);
fprintf('Kucuk sonuc dosyasi: %s\nGrafik: %s.png\n',result.summaryFile,prefix);
fprintf('Yeni simulasyon YOK; model acilmadi/degismedi.\n');
end

function [t,y]=record(x,n)
if isa(x,'Simulink.SimulationData.Signal'),x=x.Values;end
assert(isa(x,'timeseries'),'Timeseries kaydi gerekli.');
t=double(x.Time(:));y=squeeze(double(x.Data));
if n==1,y=y(:);elseif size(y,1)~=numel(t),y=y.';end
assert(size(y,1)==numel(t)&&size(y,2)==n&&numel(t)>2&& ...
    all(diff(t)>0)&&all(isfinite(t))&&all(isfinite(y(:))),'Kayit boyutu/zamani/degeri gecersiz.');
end

function y=slidingMean(t,x,rt,T)
assert(t(1)<=rt(1)-T+1e-8&&t(end)>=rt(end)-1e-8,'Kayit analiz pencerelerini kapsamiyor.');
right=min(t(end),rt);left=max(t(1),rt-T);q=cumtrapz(t,x,1);
y=(interp1(t,q,right,'linear')-interp1(t,q,left,'linear'))/T;
end

function [t,p,v]=pvData(out)
[t,v]=record(out.get('pq_Vdc_control'),1);[ti,i]=record(out.get('pq_dc_Ipv_raw'),1);
assert(ti(1)<=t(1)&&ti(end)>=t(end)-1e-8,'PV akim/gerilim zaman araliklari uyusmuyor.');
p=v.*interp1(ti,i,min(t,ti(end)),'linear');
end

function tf=hasMatrixWarning(s)
tf=contains(lower(s),'close to singular')||contains(lower(s),'singular matrix');
end

function hideToolbar
ax=gca;ax.Toolbar.Visible='off';
end
