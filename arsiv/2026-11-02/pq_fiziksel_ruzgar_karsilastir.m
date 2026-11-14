function result=pq_fiziksel_ruzgar_karsilastir(referenceFile,eventFile)
% Read saved data only: no model operations or simulation.
% PCC: trailing 20 ms RMS, refreshed every 10 ms, fixed 50 Hz time grid.
% Wind P/Q: converter measurement bus on generator VA base, not net PCC power.
folder=fileparts(mfilename('fullpath'));dest=fullfile(folder,'teslim_kontrolu');
if nargin<1||isempty(referenceFile)
    referenceFile=fullfile(dest,'fiziksel_bulut_sabit_20261101_194910_139.mat');
end
if nargin<2||isempty(eventFile)
    eventFile=fullfile(dest,'fiziksel_ruzgar_EOG_20261101_215330_318.mat');
end
assert(isfolder(dest)&&isfile(referenceFile)&&isfile(eventFile), ...
    'Sabit/EOG kaydi bulunamadi; dosya yollarini kontrol edin.');
fprintf('1/2: Sabit referans okunuyor; yeni simulasyon YOK.\n');
a=load(referenceFile,'out','cfg','inputs','transcript');
fprintf('2/2: EOG kaydi okunuyor; yeni simulasyon YOK.\n');
b=load(eventFile,'out','cfg','inputs','profile','estimate','transcript');
assert(strcmp(a.cfg.scenario,'sabit')&&strcmp(b.cfg.scenario,'IEC_EOG')&& ...
    strcmp(a.cfg.mode,'Ortalama')&&strcmp(b.cfg.mode,'Ortalama'), ...
    'Dosyalar beklenen sabit/EOG ortalama kosulari degil.');
assert(isequaln(a.cfg.filter,b.cfg.filter)&&isequaln(a.cfg.windInertia,b.cfg.windInertia)&& ...
    strcmp(a.cfg.timingRevision,b.cfg.timingRevision)&& ...
    strcmp(a.cfg.windGenerator,b.cfg.windGenerator)&& ...
    strcmp(a.cfg.windMechanical,b.cfg.windMechanical)&& ...
    abs(a.cfg.electricalStep_s-b.cfg.electricalStep_s)<1e-14&& ...
    a.cfg.stopTime_s==70&&b.cfg.stopTime_s==70&& ...
    all(a.inputs.irradiance_W_m2==1000)&&all(b.inputs.irradiance_W_m2==1000)&& ...
    all(a.inputs.wind_m_s==11), ...
    'Filtre/atalet/zamanlama veya eslenmis girisler farkli.');
assert(strcmp(b.profile.revision,'IEC2005_EOG_IIB_REFERENCE_INPUT_20261101')&& ...
    isequal(b.inputs.windTime_s(:),b.profile.time_s(:))&& ...
    isequal(b.inputs.wind_m_s(:),b.profile.wind_m_s(:))&& ...
    b.profile.start_s==40&&b.profile.duration_s==10.5, ...
    'EOG girisi beklenen kaynakli referans planiyla eslesmiyor.');
assert(~isempty(regexp(b.cfg.windGenerator,'^[\s\[\]0-9eE+.,;*/()\-]+$','once')), ...
    'Jenerator guc tabani sayisal sabit degil.');
nom=str2num(b.cfg.windGenerator); %#ok<ST2NM>
assert(numel(nom)==3&&abs(nom(1)-18450)<1e-8,'Jenerator tabani beklenenden farkli.');
Sbase=nom(1);
rt=(30.02:.01:70)';T=.02;VLL=400;phaseBase=VLL/sqrt(3);
pre=rt>=38&rt<40;event=rt>=40;post=rt>=68;
[ta,va]=record(a.out.get('V_sag'),3);[tb,vb]=record(b.out.get('V_sag'),3);
ra=sqrt(max(slidingMean(ta,va.^2,rt,T),0))/phaseBase;
rb=sqrt(max(slidingMean(tb,vb.^2,rt,T),0))/phaseBase;dv=rb-ra;
pcc=table({'A';'B';'C'},min(rb(event,:),[],1)',max(rb(event,:),[],1)', ...
    (100*min(dv(event,:),[],1))',(100*max(dv(event,:),[],1))', ...
    (100*max(abs(dv(pre,:)),[],1))',(100*max(abs(dv(post,:)),[],1))', ...
    'VariableNames',{'Phase','GustMinRMS_pu','GustMaxRMS_pu', ...
    'MinDifference_percentNominal','MaxDifference_percentNominal', ...
    'PreEventMaxAbsDifference_percentNominal','PostEventMaxAbsDifference_percentNominal'});
wa=a.out.get('pq_hybrid_wind');wb=b.out.get('pq_hybrid_wind');
assert(isstruct(wa)&&isstruct(wb)&&all(isfield(wa,{'Vdc_V','wr_pu','PQ_pu'}))&& ...
    all(isfield(wb,{'Vdc_V','wr_pu','PQ_pu'})), 'Ruzgar bus alanlari beklenenden farkli.');
recA={wa.PQ_pu.P_pu,wa.PQ_pu.Q_pu,wa.wr_pu,wa.Vdc_V};
recB={wb.PQ_pu.P_pu,wb.PQ_pu.Q_pu,wb.wr_pu,wb.Vdc_V};
labels={'Wind_converter_P';'Wind_converter_Q';'Rotor_speed';'Wind_DC_voltage'};
units={'kW';'kvar';'pu';'V'};scales=[Sbase/1000 Sbase/1000 1 1];
ysA=zeros(numel(rt),4);ysB=ysA;rows=cell(4,9);
for k=1:4
    [t,x]=record(recA{k},1);ysA(:,k)=scales(k)*slidingMean(t,x,rt,T);
    [t,x]=record(recB{k},1);ysB(:,k)=scales(k)*slidingMean(t,x,rt,T);
    d=ysB(:,k)-ysA(:,k);
    rows(k,:)={labels{k},units{k},mean(ysA(pre,k)),min(ysB(event,k)), ...
        max(ysB(event,k)),min(d(event)),max(d(event)),max(abs(d(pre))),max(abs(d(post)))};
end
wind=cell2table(rows,'VariableNames',{'Signal','Unit','PreEventReferenceMean', ...
    'GustMinimum_20msMean','GustMaximum_20msMean','MinimumMatchedDifference', ...
    'MaximumMatchedDifference','PreEventMaxAbsDifference','PostEventMaxAbsDifference'});
[tpa,pa,vda]=pvData(a.out);[tpb,pb,vdb]=pvData(b.out);
pvA=slidingMean(tpa,pa,rt,T)/1000;pvB=slidingMean(tpb,pb,rt,T)/1000;
dcA=slidingMean(tpa,vda,rt,T);dcB=slidingMean(tpb,vdb,rt,T);
pv=table(min(dcB(event)),max(dcB(event)),max(abs(dcB(event)-dcA(event))), ...
    max(abs(pvB(event)-pvA(event))), ...
    'VariableNames',{'MinPV_DC20msMean_V','MaxPV_DC20msMean_V', ...
    'MaxAbsPV_DC20msDifference_V','MaxAbsPV_DCpowerDifference_kW'});
% Quasi-static proxy: wind converter P/Q plus PV DC power difference.
% Generation-positive convention from wind bus. PCC net AC P/Q is NOT logged.
% Filter loss/reactive changes and voltage-dependent loads are omitted.
dP=1000*(ysB(:,1)-ysA(:,1)+pvB-pvA);
dQ=1000*(ysB(:,2)-ysA(:,2));
estimate=b.estimate;
proxy=(estimate.R_phase_ohm*dP+estimate.X_phase_ohm*dQ)/VLL^2;
comparison=table(100*min(proxy(event)),100*max(proxy(event)), ...
    min(pcc.MinDifference_percentNominal),max(pcc.MaxDifference_percentNominal), ...
    'VariableNames',{'MinPowerProxyEstimate_percentNominal', ...
    'MaxPowerProxyEstimate_percentNominal','MinSimulatedPCCDifference_percentNominal', ...
    'MaxSimulatedPCCDifference_percentNominal'});
thresholds=table({'A';'B';'C'},sum(rb(event,:)<.90,1)',sum(rb(event,:)>1.10,1)', ...
    'VariableNames',{'Phase','UpdatesBelow0p90','UpdatesAbove1p10'});
warningCheck=table({'Sabit';'EOG'}, ...
    [hasMatrixWarning(a.transcript);hasMatrixWarning(b.transcript)], ...
    [contains(lower(a.transcript),'inconsistent sample times'); ...
    contains(lower(b.transcript),'inconsistent sample times')], ...
    'VariableNames',{'Run','MatrixWarningText','SampleTimeWarningText'});
result=struct('referenceFile',referenceFile,'eventFile',eventFile,'pcc',pcc, ...
    'wind',wind,'pv',pv,'estimateComparison',comparison,'thresholds',thresholds, ...
    'warningCheck',warningCheck,'time_s',rt,'referencePCC_RMS_pu',ra, ...
    'gustPCC_RMS_pu',rb,'PCCDifference_pu',dv,'referenceWind',ysA,'gustWind',ysB, ...
    'windColumns',{{'P_kW','Q_kvar','rotorSpeed_pu','DCvoltage_V'}}, ...
    'generatorBase_VA',Sbase,'referencePV_kW',pvA,'gustPV_kW',pvB, ...
    'referencePV_DC20ms_V',dcA,'gustPV_DC20ms_V',dcB,'powerProxyDeltaV_pu',proxy, ...
    'profile',b.profile,'estimate',estimate,'simulationStarted',false, ...
    'scope','Average-model matched reference EOG excitation. Geometry/class are a declared benchmark envelope, not identified small-turbine hardware. Power proxy uses converter P/Q and PV DC power, not net PCC AC power. RMS thresholds are not full event-detector or IEC/IEEE conformity validation.');
stamp=char(datetime('now','Format','yyyyMMdd_HHmmss_SSS'));
prefix=fullfile(dest,['fiziksel_ruzgar_karsilastirma_' stamp]);
result.summaryFile=[prefix '.mat'];save(result.summaryFile,'result');
writetable(pcc,[prefix '_PCC.csv']);writetable(wind,[prefix '_ruzgar.csv']);
writetable(pv,[prefix '_PV.csv']);
fig=figure('Name','EOG: sabit referansla karsilastirma','Color','w','Position',[80 40 1100 950]);
subplot(6,1,1);plot(b.inputs.windTime_s,b.inputs.wind_m_s,'LineWidth',1.1);
ylabel('Ruzgar [m/s]');title('IEC2005 EOG: secilmis IIB referans girisi; normalize Type4');finishAxes;
subplot(6,1,2);plot(rt,ysA(:,1),'--',rt,ysB(:,1),'LineWidth',1);
ylabel('Ruzgar P [kW]');legend('Sabit','EOG','Location','best');finishAxes;
subplot(6,1,3);plot(rt,ysA(:,3),'--',rt,ysB(:,3),'LineWidth',1);
ylabel('Rotor [pu]');finishAxes;
subplot(6,1,4);plot(rt,ysA(:,4),'--',rt,ysB(:,4),'LineWidth',1);
ylabel('Ruzgar DC [V]');finishAxes;
subplot(6,1,5);plot(rt,rb,'LineWidth',1);ylabel('PCC RMS [pu]');
legend('A','B','C','Location','best');finishAxes;
subplot(6,1,6);plot(rt,100*dv,'LineWidth',1);hold on;plot(rt,100*proxy,'k--','LineWidth',1);
ylabel('Fark [% nominal]');xlabel('Zaman [s]');
legend('A','B','C','P/Q ve PV DC gucu yaklasimi','Location','best');finishAxes;
exportgraphics(fig,[prefix '.png'],'Resolution',160);
fprintf('\n--- PCC: EOG / SABIT FARKI (40-70 s) ---\n');disp(pcc);
fprintf('\n--- RUZGAR: 20 ms ORTALAMALAR ---\n');disp(wind);
fprintf('\n--- PV KONTROLU ---\n');disp(pv);
fprintf('\n--- YAKLASIK GUC TAHMINI / SIMULASYON ---\n');disp(comparison);
fprintf('Tahmin: ruzgar konvertoru P/Q ve PV DC gucu; net PCC AC gucu degildir.\n');
fprintf('\n--- RMS ESIK VE UYARI KONTROLU ---\n');disp(thresholds);disp(warningCheck);
fprintf('Kucuk sonuc: %s\nGrafik: %s.png\n',result.summaryFile,prefix);
fprintf('Yeni simulasyon YOK; model acilmadi/degismedi.\n');
end

function [t,y]=record(x,n)
if isa(x,'Simulink.SimulationData.Signal'),x=x.Values;end
assert(isa(x,'timeseries'),'Timeseries kaydi gerekli.');
t=double(x.Time(:));y=squeeze(double(x.Data));
if n==1,y=y(:);elseif size(y,1)~=numel(t),y=y.';end
assert(size(y,1)==numel(t)&&size(y,2)==n&&numel(t)>2&& ...
    all(diff(t)>0)&&all(isfinite(t))&&all(isfinite(y(:))), ...
    'Kayit boyutu/zamani/degeri gecersiz.');
end

function y=slidingMean(t,x,rt,T)
assert(t(1)<=rt(1)-T+1e-8&&t(end)>=rt(end)-1e-8,'Kayit 30-70 s analizini kapsamiyor.');
right=min(t(end),rt);left=max(t(1),rt-T);q=cumtrapz(t,x,1);
y=(interp1(t,q,right,'linear')-interp1(t,q,left,'linear'))/T;
assert(all(isfinite(y(:))),'Analiz sonucunda gecersiz sayi var.');
end

function [t,p,v]=pvData(out)
[t,v]=record(out.get('pq_Vdc_control'),1);[ti,i]=record(out.get('pq_dc_Ipv_raw'),1);
assert(ti(1)<=t(1)&&ti(end)>=t(end)-1e-8,'PV akim/gerilim zamanlari uyusmuyor.');
p=v.*interp1(ti,i,min(t,ti(end)),'linear');
end

function tf=hasMatrixWarning(s)
tf=contains(lower(s),'close to singular')||contains(lower(s),'singular matrix');
end

function finishAxes
grid on;xlim([30 70]);ax=gca;ax.Toolbar.Visible='off';
end
