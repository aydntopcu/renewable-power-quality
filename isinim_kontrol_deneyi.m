function results = isinim_kontrol_deneyi
% ISINIM_KONTROL_DENEYI Mevcut kayitli modelde tekrarlanabilir kontrol testi.
% Kullanim: pq_isinim = isinim_kontrol_deneyi;
% SLX ve bu dosya ayni klasorde olmali. Eski Workspace/MAT gerekmez.
% Modelin devresini veya kontrol kodunu degistirmez. Girdiler, StopTime ve
% kesici ayarlari yalnizca SimulationInput ile bu kosuya uygulanir.
% 50 ms rampalar elektriksel kontrol stres testidir; fiziksel bulut modeli
% veya IEC profili degildir. MPPT ve standart uygunlugu iddiasi yoktur.
% MATLAB/Simulink burada mevcut degil: bu duzenlenmis dosya kullanicinin
% basarili komutlarindan turetildi, burada yalnizca statik kontrol edildi.

folder=fileparts(mfilename('fullpath'));
mdl='grid_pq_model'; modelFile=fullfile(folder,[mdl '.slx']);
assert(isfile(modelFile),'Bu dosyayi guncel grid_pq_model.slx yanina koyun.');
if ~bdIsLoaded(mdl), load_system(modelFile); end
assert(strcmpi(get_param(mdl,'FileName'),modelFile), ...
    'Baska klasordeki ayni adli model acik; burada duruldu.');
assert(strcmp(get_param(mdl,'Dirty'),'off'), ...
    'Modelde kaydedilmemis degisiklik var; once kontrol edip kaydedin.');

dc=find(sfroot,'-isa','Stateflow.EMChart', ...
    'Path',[mdl '/DC_Gerilim_Kontrolu/Vdc_PI']);
inner=find(sfroot,'-isa','Stateflow.EMChart', ...
    'Path',[mdl '/Akim_Kontrol_Deneyi/dq_PI']);
assert(numel(dc)==1 && numel(inner)==1,'Beklenen kontrol bloklari bulunamadi.');
dcCode=dc.Script; innerCode=inner.Script;
assert(contains(dcCode,'lastRef-5000*Ts),lastRef+5000*Ts') && ...
    contains(dcCode,'den=1.5*max(vdf,200.0);') && ...
    contains(dcCode,'bounded=min(max(request,0.0),170.0);'), ...
    'Bu test icin beklenen 5000 A/s, 170 A ve Vd filtreli kontrol bulunamadi.');

stopTime=2.3; tInput=(0:1/12800:stopTime)';
G=1000*ones(size(tInput));
down=tInput>=1.20 & tInput<1.25;
G(down)=1000-500*(tInput(down)-1.20)/.05;
G(tInput>=1.25 & tInput<1.80)=500;
up=tInput>=1.80 & tInput<1.85;
G(up)=500+500*(tInput(up)-1.80)/.05;
in=Simulink.SimulationInput(mdl);
in=in.setVariable('pv_irradiance',timeseries(G,tInput));
in=in.setVariable('wind_speed',timeseries([12;12],[0;stopTime]));
in=in.setModelParameter('StopTime',num2str(stopTime,17), ...
    'ReturnWorkspaceOutputs','on');
in=in.setBlockParameter([mdl '/Three-Phase Breaker'],'InitialState','open');
in=in.setBlockParameter([mdl '/Three-Phase Breaker'],'SwitchTimes','[3 4]');
fprintf('Model: %s\n',modelFile);
fprintf('Kontrol testi: 1000 -> 500 -> 1000 W/m2; ruzgar 12 m/s.\n');
fprintf('870 V sabit referans, MPPT yok; iki yonde 5000 A/s, ust sinir 170 A.\n');
out=sim(in); % Hatalar yayilir; onceki sonuc kullanilmaz.

V=out.get('pq_Vdc_control'); I=out.get('pq_dc_Ipv_raw');
D=out.get('pq_dc_diag'); C=out.get('pq_dq_diag');
[tv,v]=record(V); [ti,ipv]=record(I);
[td,d]=record(D); [tc,c]=record(C);
assert(size(v,2)==1 && size(ipv,2)==1 && ...
    size(d,2)==10 && size(c,2)==10,'Olcum boyutlari beklenenden farkli.');
assert(tv(end)>=stopTime-1e-6,'Simulasyon beklenen bitis zamanina ulasmadi.');
assert(tv(1)>=ti(1) && tv(end)<=ti(end),'PV I/V zaman araliklari uyusmuyor.');
ipvAligned=interp1(ti,ipv,tv,'linear'); p=v.*ipvAligned;
assert(all(isfinite(p)),'PV gucu icin zaman hizalama basarisiz.');

windows=[.9 1.1;1.5 1.7;2.1 2.3];
labels={'Once: 1000 W/m2';'Dusuk: 500 W/m2';'Donus: 1000 W/m2'};
meanV=zeros(3,1); minV=meanV; maxV=meanV; rmsError=meanV;
meanI=meanV; meanPower=meanV;
for k=1:3
    sel=tv>=windows(k,1) & tv<=windows(k,2);
    assert(nnz(sel)>10,'Degerlendirme penceresi yetersiz.');
    tw=tv(sel); vw=v(sel); span=tw(end)-tw(1);
    meanV(k)=trapz(tw,vw)/span;
    minV(k)=min(vw);maxV(k)=max(vw);
    rmsError(k)=sqrt(trapz(tw,(vw-870).^2)/span);
    meanI(k)=trapz(tw,ipvAligned(sel))/span;
    meanPower(k)=trapz(tw,p(sel))/span/1000;
end
steady=table(labels,windows(:,1),windows(:,2),meanV,minV,maxV, ...
    rmsError,meanI,meanPower,'VariableNames', ...
    {'Condition','Start_s','End_s','MeanVdc_V','MinVdc_V', ...
    'MaxVdc_V','RmsError_V','MeanIpv_A','MeanPVpower_kW'});
disp(steady);

transWindows=[1.2 1.7;1.8 2.3]; limitWindows=[1.2 1.5;1.8 2.1];
trLabels={'Azalma';'Artma'}; rate=[NaN;diff(d(:,6))./diff(td)];
trMin=zeros(2,1);trMax=trMin;upLimit=trMin;downLimit=trMin;
currentLimit=trMin;modLimit=trMin;
for k=1:2
    sel=tv>=transWindows(k,1) & tv<=transWindows(k,2);
    sd=td>=limitWindows(k,1) & td<=limitWindows(k,2);
    sc=tc>=limitWindows(k,1) & tc<=limitWindows(k,2);
    assert(any(sel) && any(sd) && any(sc),'Gecis kaydi yetersiz.');
    trMin(k)=min(v(sel)); trMax(k)=max(v(sel));
    upLimit(k)=100*mean(rate(sd)>=5000*(1-1e-4));
    downLimit(k)=100*mean(rate(sd)<=-5000*(1-1e-4));
    currentLimit(k)=100*mean(d(sd,6)>=170-1e-6);
    modLimit(k)=100*mean(c(sc,8)>.5);
end
transients=table(trLabels,transWindows(:,1),transWindows(:,2), ...
    trMin,trMax,limitWindows(:,1),limitWindows(:,2),upLimit, ...
    downLimit,currentLimit,modLimit,'VariableNames', ...
    {'Transition','VoltageStart_s','VoltageEnd_s','MinVdc_V','MaxVdc_V', ...
    'LimitStart_s','LimitEnd_s','UpSlew_percent','DownSlew_percent', ...
    'UpperCurrentLimit_percent','ModulationLimit_percent'});
disp(transients);

results=struct('created',datetime('now'),'modelFile',modelFile, ...
    'steady',steady,'transients',transients,'DCvoltage',V,'PVcurrent',I, ...
    'DCdiag',D,'currentDiag',C,'inverterCurrent',out.get('pq_Iinv'), ...
    'PCCvoltage',out.get('V_sag'),'DCcontrollerSource',dcCode, ...
    'currentControllerSource',innerCode,'MPPTimplemented',false, ...
    'physicalCloudProfile',false,'controllerFullyValidated',false);
results.inputs=struct('t',tInput,'irradiance',G,'wind_m_s',12);
pwm=sprintf('%s/PWM Generator\n(2-Level)',mdl);
results.settings=struct('StopTime',stopTime,'Vref',870, ...
    'IdPeakLimit',170,'UpSlew_A_s',5000,'DownSlew_A_s',5000, ...
    'electricalStep',get_param(mdl,'FixedStep'), ...
    'powerguiStep',get_param([mdl '/powergui'],'SampleTime'), ...
    'PWMfrequency',get_param(pwm,'Fc'),'PWMstep',get_param(pwm,'Ts'), ...
    'breakerInitialState','open','breakerSwitchTimes','[3 4]');
dest=fullfile(folder,'isinim_kontrol_sonuclari');
if ~isfolder(dest),mkdir(dest);end
stamp=char(datetime('now','Format','yyyyMMdd_HHmmss_SSS'));
base=fullfile(dest,['isinim_' stamp]);
save([base '.mat'],'results','-v7.3');
writetable(steady,[base '_calisma_noktalari.csv']);
writetable(transients,[base '_gecisler.csv']);
fig=figure('Name','Isinim kontrol deneyi','Color','w');
subplot(3,1,1);plot(tInput,G);grid on;ylabel('Isinim (W/m2)');xlim([.9 stopTime]);
subplot(3,1,2);plot(tv,v);hold on;yline(870,'--r');grid on;
ylabel('Vdc (V)');xlim([.9 stopTime]);
subplot(3,1,3);plot(tv,p/1000);grid on;ylabel('PV gucu (kW)');
xlabel('Zaman (s)');xlim([.9 stopTime]);
savefig(fig,[base '.fig']);exportgraphics(fig,[base '.png'],'Resolution',150);
fprintf('Sonuc, CSV tablolar ve grafik kaydedildi: %s\n',dest);
fprintf('Bu DC kontrol testidir; PCC sag veya IEEE uygunluk sonucu degildir.\n');
end

function [t,x]=record(raw)
if isa(raw,'Simulink.SimulationData.Signal'),raw=raw.Values;end
assert(isa(raw,'timeseries'),'Zaman damgali timeseries gerekli.');
t=double(raw.Time(:));x=double(squeeze(raw.Data));
if isvector(x),x=x(:);end
if size(x,1)~=numel(t) && size(x,2)==numel(t),x=x.';end
assert(numel(t)>1 && size(x,1)==numel(t) && all(diff(t)>0) && ...
    all(isfinite(t)) && all(isfinite(x(:))),'Gecersiz olcum kaydi.');
end
