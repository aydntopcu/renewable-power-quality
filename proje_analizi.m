%% PROJE AYARLARI - YALNIZCA OGRENCININ grid_pq_model MODELI
% MATLAB R2024b. Bu dosyayi Editor'de acip Run'a basin.
% Dosya grid_pq_model.slx ile ayni klasorde olmali.
% Modelde yaptiginiz baglanti degisikliklerini once Ctrl+S ile kaydedin.
% clc / clear / close all kullanilmaz; eski MAT dosyalari yuklenmez.
% Scope baglantilari ve elektrik cozum/PWM adimlari degistirilmez.
% Fiziksel modelin veya Task 1-3'un tamamlandigi iddia edilmez.
% Kaynaklar:
% Wind: MathWorks R2024b Wind Turbine dokumantasyonu (Cp ve pu tabanlari).
% https://www.mathworks.com/help/releases/R2024b/sps/powersys/ref/windturbine.html
% PV: MathWorks R2024b PV Array; Villalva et al., DOI 10.1109/TPEL.2009.2013862.
% PV'nin mevcut modul degerleri Villalva'dan alinmis olarak sunulmaz.
% RMS buyukluk/sure siniflandirmasi: IEEE 1159-2019.
% Harmonik degerlendirme cercevesi: IEEE 519-2022.
% Yarım periyot RMS uygulamasi proje tercihi; tam standart uyumu degildir.

pq_cfg = struct;
pq_cfg.model = 'grid_pq_model';
pq_cfg.stopTime_s = 0.6;
pq_cfg.analysisStart_s = 0.3;
pq_cfg.frequency_Hz = 50;
pq_cfg.nominalLineLine_V = 400;
pq_cfg.wind_m_s = 12;
pq_cfg.irradiance_W_m2 = 1000;
pq_cfg.maxHarmonic = 40;
pq_cfg.scenario = 'sabit_giris_kontrol';
pq_latest = [];  % Yalnizca bu scriptin sonuc degiskeni sifirlanir.
pq_run_status = "running";

%% TASK 1 - GIRISLER, SIMULASYON VE FIZIKSEL OLCUMLER
% 0.6 s kayit ve 0.3 s analiz baslangici ilk kontrol secimleridir.
% 10 periyot (0.2 s) harmonik penceresi icin sure ayrilir.
% Sabit girisler kullanilir; bu kosu gust / bulut deneyi degildir.
% Buyuk anahtarlanan MV yuku bu kosuda kapali tutulur.
pq_latest = run_current_model(pq_cfg, fileparts(mfilename('fullpath')));

%% TASK 2 - HARMONIKLER VE KESIF AMACLI THD
pq_latest.harmonics = analyse_harmonics(pq_latest.t,pq_latest.Vabc,pq_cfg);
h = pq_latest.harmonics;
fprintf('\nTASK 2 - HARMONIK ANALIZI\n');
if h.available
    fprintf('2-%d. harmonikler ile THD [%%], A/B/C: %.4f %.4f %.4f\n', ...
        pq_cfg.maxHarmonic,h.THD_percent);
    fprintf('Pencere: %.6f - %.6f s\n',h.window_s);
    fprintf('Pencerede goreli RMS degisimi [%%]: %.3f %.3f %.3f\n',100*h.relativeRmsVariation);
else
    fprintf('THD hesaplanmadi: %s\n',h.reason);
end
fprintf('IEEE 519 uygunluk karari verilmez. Ornekleme/adim yakin samasi henuz dogrulanmadi.\n');

%% TASK 3 - YARIM PERIYOT KAYAN RMS VE AYRI FAZ OLAYLARI
[pq_latest.rms_V,pq_latest.voltage_pu,pq_latest.events] = ...
    detect_rms_events(pq_latest.t,pq_latest.Vabc,pq_cfg);
fprintf('\nTASK 3 - RMS ESIGI OLAYLARI\n');
fprintf('Sabit nominal faz RMS tabani: %.3f V\n',pq_cfg.nominalLineLine_V/sqrt(3));
disp(pq_latest.events);
if isempty(pq_latest.events)
    fprintf('Analiz araliginda 0.90 pu altinda olay bulunmadi.\n');
end
fprintf('RMS esik olaylari fiziksel kok neden tahmini degildir.\n');
fprintf('Transient dedektoru ve etiketli olaylarla basari degerlendirmesi henuz eklenmedi.\n');

%% SONUCU KAYDET VE GRAFIKLERI AC
pq_latest.physicalModelValidated = false;
pq_latest.IEEE519ComplianceEvaluated = false;
pq_latest.transientDetectorImplemented = false;
pq_dest = fullfile(fileparts(pq_latest.modelFile),'proje_sonuclari');
if ~isfolder(pq_dest), mkdir(pq_dest); end
pq_stamp = char(datetime('now','Format','yyyyMMdd_HHmmss_SSS'));
pq_result_file = fullfile(pq_dest,['kontrol_' pq_stamp '.mat']);
save(pq_result_file,'pq_latest','pq_cfg','-v7');
pq_run_status = "completed";
fprintf('\nYENI SONUC KAYDEDILDI: %s\n',pq_result_file);
plot_results(pq_latest,pq_cfg);

%% YEREL FONKSIYONLAR - AYRI DOSYA GEREKTIRMEZ
function r = run_current_model(c,folder)
mdl = c.model;
f = fullfile(folder,[mdl '.slx']);
assert(isfile(f),'proje_analizi.m dosyasini kendi grid_pq_model.slx dosyanizla ayni klasore koyun.');
if ~bdIsLoaded(mdl), load_system(f); end
assert(strcmp(get_param(mdl,'FileName'),f), ...
    'Acik grid_pq_model baska klasorde. Scripti o modelin klasorune koyun.');
assert(strcmp(get_param(mdl,'Dirty'),'off'), ...
    'Modeldeki baglanti degisikliklerini Ctrl+S ile kaydedip scripti tekrar calistirin.');
assert(getSimulinkBlockHandle([mdl '/Wind Turbine'])~=-1, 'Wind Turbine blogu bulunamadi.');
assert(getSimulinkBlockHandle([mdl '/Fcn'])==-1, ...
    'Eski Fcn blogu hala var. Tork hattinin yeni turbin ve Gain ile kuruldugunu kontrol edin.');
vp = sprintf('%s/Bus\nSelector',mdl);
mp = sprintf('%s/Bus\nSelector1',mdl);
machine = sprintf('%s/Asynchronous Machine\nSI Units',mdl);
assert(strcmp(get_param(vp,'OutputSignals'),'I_PV,V_PV'),'PV Bus Selector cikislari beklenenden farkli.');
ms = strsplit(get_param(mp,'OutputSignals'),',');
assert(strcmp(strtrim(ms{1}),'Mechanical.Rotor speed (wm)'), 'Makine Bus Selector ilk cikisi rotor hizi olmali.');
machineParams = get_param(machine,'NominalParameters');
mechanicalParams = get_param(machine,'Mechanical');
assert(strcmp(get_param(machine,'MechanicalLoad'),'Torque Tm'),'Makine mekanik girisi Torque Tm olmali.');
phv = get_param(vp,'PortHandles'); phm = get_param(mp,'PortHandles');
phmac = get_param(machine,'PortHandles');
wtPorts = get_param([mdl '/Wind Turbine'],'PortHandles');
speedLine = get_param(wtPorts.Inport(1),'Line');
assert(speedLine~=-1,'Turbinin hiz girisi bagli degil.');
speedParent = get_param(get_param(speedLine,'SrcPortHandle'),'Parent');
assert(strcmp(get_param(speedParent,'BlockType'),'Gain'), 'Turbinin hiz girisinde rad/s -> pu Gain bulunmali.');
actualSpeedGain = get_param(speedParent,'Gain');
ln = get_param(phmac.Inport(1),'Line');
assert(ln~=-1,'Makinenin Tm girisi bagli degil.');
torquePort = get_param(ln,'SrcPortHandle');
assert(strcmp(get_param(get_param(torquePort,'Parent'),'BlockType'),'Gain'), ...
    'Tm girisinde turbin pu torkunu N.m birimine ceviren Gain bulunmali.');
ports = [phv.Outport(1),phv.Outport(2),phm.Outport(1),torquePort];
names = {'pq_Ipv','pq_Vpv','pq_wm','pq_Tm'};
old = cell(numel(ports),3);
oldDirty = get_param(mdl,'Dirty');
for k=1:numel(ports)
    old{k,1}=get_param(ports(k),'DataLogging');
    old{k,2}=get_param(ports(k),'DataLoggingNameMode');
    old{k,3}=get_param(ports(k),'DataLoggingName');
end
cleanup = onCleanup(@()restore_logging(mdl,ports,old,oldDirty)); %#ok<NASGU>
for k=1:numel(ports)
    set_param(ports(k),'DataLogging','on','DataLoggingNameMode','Custom','DataLoggingName',names{k});
end
% Kayit isaretleri gecicidir; onCleanup ile geri alinir. Devre degismez.
ti = [0;c.stopTime_s];
G = timeseries(c.irradiance_W_m2*ones(2,1),ti);
w = timeseries(c.wind_m_s*ones(2,1),ti);
in = Simulink.SimulationInput(mdl);
in = in.setVariable('pv_irradiance',G);
in = in.setVariable('wind_speed',w);
in = in.setModelParameter('StopTime',num2str(c.stopTime_s,17), ...
    'ReturnWorkspaceOutputs','on','SignalLogging','on','SignalLoggingName','pq_logs');
in = in.setBlockParameter([mdl '/To Workspace'],'SaveFormat','Timeseries');
in = in.setBlockParameter([mdl '/To Workspace'],'MaxDataPoints','inf');
in = in.setBlockParameter([mdl '/To Workspace'],'SampleTime','-1');
in = in.setBlockParameter([mdl '/Three-Phase Breaker'],'InitialState','open');
in = in.setBlockParameter([mdl '/Three-Phase Breaker'],'SwitchTimes','[2 3]');
fprintf('\nTASK 1 - KENDI MODELINIZ\nModel: %s\nDosya: %s\n',mdl,f);
fprintf('Sabit ruzgar %.1f m/s, isinim %.1f W/m2, sure %.2f s\n', ...
    c.wind_m_s,c.irradiance_W_m2,c.stopTime_s);
fprintf('Buyuk anahtarlanan yuk devre disi; elektrik ve PWM adimlari modeldeki degerlerinde.\n');
out = sim(in); % Gercek derleme/cozum hatasi gorunur; eski sonuc kullanilmaz.
[t,V] = unpack(out.get('V_sag'));
assert(size(V,2)==3 && numel(t)>128,'Uc fazli gerilim kaydi bekleniyor.');
dt = diff(t); Fs = 1/median(dt);
assert(all(dt>0) && max(abs(dt-median(dt)))<1e-9,'Gerilim zaman damgalari duzenli degil.');
logs = out.get('pq_logs');
r = struct('model',mdl,'modelFile',f,'scenario',c.scenario,'created',datetime('now'), ...
    't',t,'Vabc',V,'FsActual_Hz',Fs,'inputs',struct('t',ti,'irradiance',G.Data,'wind',w.Data), ...
    'analysisStart_s',c.analysisStart_s);
for k=1:numel(names)
    s = logs.getElement(names{k}); [tx,x] = unpack(s);
    r.(names{k}) = struct('t',tx,'value',x);
end
r.parameterSnapshot = struct('machineNominal',machineParams,'machineMechanical',mechanicalParams, ...
    'solverStep',get_param(mdl,'FixedStep'),'powerguiStep',get_param([mdl '/powergui'],'SampleTime'), ...
    'effectiveBreakerSwitchTimes','[2 3]','effectiveBreakerInitialState','open', ...
    'windParameters',dialog_values([mdl '/Wind Turbine']), ...
    'speedGain',actualSpeedGain,'torqueGain',get_param(get_param(torquePort,'Parent'),'Gain'));
fprintf('Gercek gerilim kayit hizi: %.1f Hz\n',Fs);
end

function values = dialog_values(block)
fields = fieldnames(get_param(block,'DialogParameters')); values = struct;
for k=1:numel(fields)
    v=get_param(block,fields{k});
    if ischar(v) || isstring(v) || isnumeric(v) || islogical(v), values.(fields{k})=v; end
end
end

function restore_logging(mdl,ports,old,dirty)
for k=1:numel(ports)
    set_param(ports(k),'DataLogging',old{k,1},'DataLoggingNameMode',old{k,2},'DataLoggingName',old{k,3});
end
set_param(mdl,'Dirty',dirty);
end

function [t,x] = unpack(raw)
if isa(raw,'Simulink.SimulationData.Signal'), raw=raw.Values; end
if isa(raw,'timeseries')
    t=double(raw.Time(:)); x=double(squeeze(raw.Data));
elseif isstruct(raw) && isfield(raw,'time') && isfield(raw,'signals')
    t=double(raw.time(:)); x=double(squeeze(raw.signals.values));
else
    error('PQ:TimeMissing','Kayitta gercek zaman damgasi bulunamadi.');
end
if size(x,1)~=numel(t) && size(x,2)==numel(t), x=x.'; end
assert(size(x,1)==numel(t) && isreal(x) && all(isfinite(x(:))),'Gecersiz zaman/veri boyutlari veya sayisal deger.');
end

function [rv,pu,events] = detect_rms_events(t,V,c)
Fs=1/median(diff(t)); n=round(Fs/(2*c.frequency_Hz));
assert(n>=2 && numel(t)>=n,'RMS icin kayit cok kisa.');
rv=NaN(size(V));
for ph=1:size(V,2)
    a=filter(ones(n,1)/n,1,V(:,ph).^2);
    rv(n:end,ph)=sqrt(max(a(n:end),0));
end
pu=rv/(c.nominalLineLine_V/sqrt(3));
phase=[];start=[];finish=[];duration=[];minimum=[];depth=[];kind=strings(0,1);edge=[];
for ph=1:size(V,2)
    valid=isfinite(pu(:,ph)) & t>=c.analysisStart_s;
    below=valid & pu(:,ph)<0.9;
    d=diff([false;below;false]); first=find(d==1); last=find(d==-1)-1;
    for k=1:numel(first)
        dur=(last(k)-first(k)+1)/Fs; lo=min(pu(first(k):last(k),ph));
        censored=first(k)==find(valid,1) || last(k)==numel(t);
        label="short threshold excursion";
        if dur>=0.5/c.frequency_Hz && dur<=60
            if lo>=0.1, label="sag candidate"; else, label="interruption candidate"; end
        elseif dur>60, label="long undervoltage candidate"; end
        if censored, label=label+" (boundary censored)"; end
        phase(end+1,1)=ph; start(end+1,1)=t(first(k)); finish(end+1,1)=t(last(k)); %#ok<AGROW>
        duration(end+1,1)=1000*dur; minimum(end+1,1)=lo; depth(end+1,1)=100*(1-lo); %#ok<AGROW>
        kind(end+1,1)=label; edge(end+1,1)=censored; %#ok<AGROW>
    end
end
events=table(phase,start,finish,duration,minimum,depth,kind,logical(edge), ...
    'VariableNames',{'Phase','Start_s','LastBelow_s','Duration_ms','Minimum_pu','Depth_percent','Classification','BoundaryCensored'});
end

function h = analyse_harmonics(t,V,c)
Fs=1/median(diff(t)); n=round(10*Fs/c.frequency_Hz);
h=struct('available',false,'reason','Analiz baslangicindan sonra 10 tam periyot bulunamadi.');
first=find(t>=c.analysisStart_s,1);
if isempty(first) || first+n-1>numel(t), return; end
if c.maxHarmonic*c.frequency_Hz>=Fs/2
    h.reason='En yuksek harmonik Nyquist sinirini saglamiyor.'; return;
end
if abs(n/Fs-10/c.frequency_Hz)>1e-9
    h.reason='Ornekleme ve 10 periyot penceresi eszamanli degil.'; return;
end
idx=first:first+n-1; x=V(idx,:); Y=fft(x,n)/n;
orders=(1:c.maxHarmonic)'; bins=round(orders*c.frequency_Hz*n/Fs)+1;
amp=sqrt(2)*abs(Y(bins,:)); fundamental=amp(1,:);
if any(fundamental<1e-9), h.reason='Temel bilesen cok kucuk.'; return; end
[r,~,~]=detect_rms_events(t(idx),x,c); r=r(all(isfinite(r),2),:);
h.available=true; h.reason='Kesif amacli olcum; standart uygunluk sonucu degil.';
h.orders=orders; h.harmonicRms_V=amp;
h.THD_percent=100*sqrt(sum(amp(2:end,:).^2,1))./fundamental;
h.window_s=[t(idx(1)),t(idx(end))];
h.relativeRmsVariation=(max(r,[],1)-min(r,[],1))./max(mean(r,1),eps);
h.aliasingExclusionVerified=false;
h.frequencyAssumption_Hz=c.frequency_Hz;
end

function plot_results(r,c)
figure('Name','Task 1 - Girisler ve uc faz gerilim','Color','w');
subplot(3,1,1); plot(r.t,r.Vabc); grid on; ylabel('Faz-toprak V'); legend('A','B','C');
subplot(3,1,2); plot(r.inputs.t,r.inputs.wind); grid on; ylabel('Ruzgar m/s');
subplot(3,1,3); plot(r.inputs.t,r.inputs.irradiance); grid on; ylabel('Isinim W/m2'); xlabel('Zaman s');
figure('Name','Task 1 - Fiziksel olcumler','Color','w');
labels={'PV akimi A','PV gerilimi V','Rotor hizi rad/s','Mekanik tork N.m'};
fields={'pq_Ipv','pq_Vpv','pq_wm','pq_Tm'};
for k=1:4
    subplot(4,1,k); q=r.(fields{k}); plot(q.t,q.value); grid on; ylabel(labels{k});
end
xlabel('Zaman s');
if r.harmonics.available
    figure('Name','Task 2 - Harmonik RMS genlikleri','Color','w');
    bar(r.harmonics.orders,r.harmonics.harmonicRms_V); grid on;
    xlabel('Harmonik mertebesi'); ylabel('RMS V'); legend('A','B','C');
end
figure('Name','Task 3 - Sabit nominal tabanli kayan RMS','Color','w');
plot(r.t,r.voltage_pu); hold on; yline(0.9,'--k','0.90 pu'); grid on;
xline(c.analysisStart_s,':k','Analiz baslangici');
xlabel('Zaman s'); ylabel('Gerilim pu'); legend('A','B','C');
end
