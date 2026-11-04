function result=pq_fiziksel_bulut_deneyi(action)
% 'kontrol': mevcut sebeke esdegeri + tahmini DeltaV + giris profili, sim YOK.
% 'sabit': 70 s eslenmis referans; 'bulut': 35-50 s dusus, 50-65 s donus.
% Her kosu sifirdan ve ortalama secenekte. Kayitli SLX degistirilmez.
% Jiang & Iqbal (2018), section 4.1: 1000->500->1000 W/m2, 15+15 s.
% Kaynaktaki simulasyon senaryosu zaman ekseninde +25 s kaydirilir.
% Dogrusal kenarlar idealizasyon; olculmus meteoroloji kaydi DEGILDIR.
if nargin<1,action='kontrol';end
action=validatestring(action,{'kontrol','sabit','bulut'});
folder=fileparts(mfilename('fullpath'));mdl='grid_pq_master';
file=fullfile(folder,[mdl '.slx']);runner=fullfile(folder,'pq_tek_model.m');
assert(isfile(file)&&strcmpi(which('pq_tek_model'),runner), ...
    'Kodu Hocaya_Gonderilecek klasorune koyup orada calistirin.');
cfg=feval('pq_tek_model','kontrol');
assert(strcmp(get_param(mdl,'FastRestart'),'off'),'Fast Restart kapali olmali.');
choice=[mdl '/Model_Secimi'];data=get_param(choice,'UserData');meta=data.pq_master;
assert(isfield(meta,'windInertia')&&strcmp(meta.windInertia.revision, ...
    'WIND_NORMALIZED_REFERENCE_20261101'),'Kaynakli atalet guncellemesi gerekli.');
actualMec=number(get_param([mdl '/Type4_Ruzgar'],'mec'));
assert(abs(actualMec(1)-meta.windInertia.generatorH_electricalBase_s)<1e-10&& ...
    abs(number(get_param([mdl '/Type4_Ruzgar'],'H_WT'))-meta.windInertia.turbineH_mechanicalBase_s)<1e-10, ...
    'Atalet degerleri kaynak kaydiyla uyusmuyor.');
trafo=[mdl '/' sprintf('Three-Phase\nTransformer\n(Two Windings)')];
line=[mdl '/' sprintf('Three-Phase\nSeries RLC Branch')];
assert(strcmp(get_param(trafo,'UNITS'),'SI')&&strcmp(get_param(line,'BranchType'),'RL'), ...
    'Sebeke birimleri veya seri kol tipi farkli.');
w1=number(get_param(trafo,'Winding1'));w2=number(get_param(trafo,'Winding2'));
assert(numel(w1)==3&&numel(w2)==3&&w1(1)==400&&w2(1)==25000, ...
    'Beklenen 400 V / 25 kV trafo verileri farkli.');
n=w1(1)/w2(1);freq=50;VLL=w1(1);
R=w1(2)+n^2*(w2(2)+number(get_param(line,'Resistance')));
L=w1(3)+n^2*(w2(3)+number(get_param(line,'Inductance')));X=2*pi*freq*L;
assert(abs(R-.00419756)<1e-10&&abs(L-.0430224371051103e-3)<1e-12, ...
    'Sebeke onceki dogrulanan seri esdegerden farkli.');
pv=[mdl '/PV Array'];
Pn=number(get_param(pv,'Nser'))*number(get_param(pv,'Npar'))* ...
    number(get_param(pv,'Vm'))*number(get_param(pv,'Im'));
profile=struct('name','JIANG_IQBAL_2018_CLOUD_INPUT_SHIFTED_25S', ...
    'revision','CLOUD_JIANG2018_15S_DOWN_15S_UP_20261101', ...
    'time_s',[0;35;50;65;70],'irradiance_W_m2',[1000;1000;500;1000;1000], ...
    'rampStart_s',35,'rampEnd_s',50,'rampDuration_s',15, ...
    'returnStart_s',50,'returnEnd_s',65,'returnDuration_s',15, ...
    'depth_percentInitial',50,'slope_W_m2_per_s',-500/15, ...
    'returnSlope_W_m2_per_s',500/15, ...
    'wind_m_s',11,'temperaturePolicy','Saved PV temperature input is preserved', ...
    'sourceURL','https://doi.org/10.1155/2018/5409069', ...
    'sourceTitle','B. Jiang and M. T. Iqbal, Dynamic Modeling and Simulation of an Isolated Hybrid Power System in a Rural Area of China, Journal of Solar Energy, 2018, article 5409069', ...
    'sourceSection','4.1, Figure 17', ...
    'sourceObservation','Published simulation input: irradiance 1000 to 500 W/m2 over 10-25 s and return over 25-40 s.', ...
    'adaptation','Endpoints and transition durations from source; time shift +25 s; linear edges idealized; only irradiance input reused, not the isolated-grid topology or its outputs.', ...
    'limits','Uniform irradiance simulation scenario; no measured meteorological trace, module-level moving shadow or partial shading validation.');
dP=-.5*Pn;dQ=0;dv=(R*dP+X*dQ)/VLL^2;
estimate=struct('R_phase_ohm',R,'L_phase_H',L,'X_phase_ohm',X, ...
    'V_lineLine_V',VLL,'PV_STC_W',Pn,'deltaP_generation_W',dP,'assumedDeltaQ_var',dQ, ...
    'deltaV_pu',dv,'deltaV_percentNominal',100*dv, ...
    'formula','DeltaV_pu approx (R_phase*DeltaP_3phase + X_phase*DeltaQ_3phase)/V_LL^2', ...
    'assumptions','Balanced quasi-static small deviation, approximate proportional PV power/irradiance, DeltaQ=0; series transformer/line only. Filter, magnetizing branch, losses and voltage-dependent loads omitted.');
dest=fullfile(folder,'teslim_kontrolu');assert(isfolder(dest),'teslim_kontrolu bulunamadi.');
fprintf('\nFiziksel olabilirlik: eslenmis sabit / bulut deneyleri.\n');
fprintf('R=%.9f ohm; X=%.9f ohm; Ssc~%.6f MVA; X/R=%.6f\n', ...
    R,X,VLL^2/hypot(R,X)/1e6,X/R);
fprintf('Bulut: 35-50 s, 1000 -> 500 W/m2; 50-65 s, 500 -> 1000 W/m2.\n');
fprintf('Rampa egimi: +/-33.333333 W/m2/s; 65-70 s olay sonrasi gozlem.\n');
fprintf('Tahmin: DeltaP=%.6f kW; DeltaQ=0; DeltaV=%.9f pu (%.6f %% nominal).\n',dP/1000,dv,100*dv);
fprintf('Kaynak: Jiang ve Iqbal (2018), bolum 4.1, DOI 10.1155/2018/5409069.\n');
fprintf('%%50 derinlik ve 15+15 s gecisler kaynaktaki SIMULASYON girisinden; yalniz +25 s zaman kaydirma.\n');
fprintf('Bu olculmus isinim kaydi veya gerilim cukuru sonucu DEGILDIR.\n');
if strcmp(action,'kontrol')
    result=struct('estimate',estimate,'profile',profile,'simulationStarted',false);
    save(fullfile(dest,'fiziksel_bulut_giris_plani.mat'),'result');
    fprintf('Giris plani kaydedildi. Model DEGISMEDI; simulasyon BASLATILMADI.\n');return
end
referenceFile=fullfile(dest,'fiziksel_bulut_sabit_20261101_194910_139.mat');
if strcmp(action,'bulut')
    assert(isfile(referenceFile),'Tamamlanan sabit referans kaydi bulunamadi. Yeniden kosu BASLATILMADI.');
    ref=load(referenceFile,'cfg','inputs');
    assert(strcmp(ref.cfg.mode,'Ortalama')&&ref.cfg.stopTime_s==70&& ...
        all(ref.inputs.irradiance_W_m2==1000)&&all(ref.inputs.wind_m_s==11)&& ...
        ref.inputs.time_s(1)==0&&ref.inputs.time_s(end)==70, ...
        'Sabit referansin girisleri veya suresi beklenenden farkli.');
    assert(isequaln(ref.cfg.filter,cfg.filter)&& ...
        isequaln(ref.cfg.windInertia,meta.windInertia)&& ...
        strcmp(ref.cfg.timingRevision,cfg.timingRevision)&& ...
        abs(ref.cfg.electricalStep_s-1/320000)<1e-14, ...
        'Sabit ve bulut kosularinin filtre/atalet/zamanlamasi farkli.');
    fprintf('Tamamlanan sabit referans eslesti; yeniden calistirilmayacak.\n');
end
% Mode secimi RAM'de; onCleanup sonunda diskteki orijinal model yuklenir.
original=readbytes(file);wasOpen=strcmp(get_param(mdl,'Open'),'on');
restore=onCleanup(@()reloadOriginal(mdl,file,wasOpen));
pq_mdl=mdl; %#ok<NASGU>
set_param(choice,'EviriciTipi','Ortalama');eval(meta.configureCode);
dt=number(get_param(mdl,'FixedStep'));
assert(abs(dt-1/320000)<1e-14,'Ortalama elektrik adimi farkli.');
pvInput=[mdl '/' sprintf('From\nWorkspace')];
assert(strcmp(get_param(pvInput,'VariableName'),'pv_irradiance')&& ...
    strcmp(get_param(pvInput,'Interpolate'),'on'), ...
    'PV girisi veya dogrusal interpolasyon ayari farkli.');
G=profile.irradiance_W_m2;
if strcmp(action,'sabit'),G(:)=1000;end
inputs=struct('time_s',profile.time_s,'irradiance_W_m2',G,'wind_m_s',[11;11], ...
    'windTime_s',[0;70]);
in=Simulink.SimulationInput(mdl);
in=in.setVariable('pv_irradiance',timeseries(G,profile.time_s),'Workspace',mdl);
in=in.setVariable('pq_hybrid_wind_profile',timeseries([11;11],[0;70]),'Workspace',mdl);
in=in.setModelParameter('StartTime','0','StopTime','70','LoadInitialState','off', ...
    'ReturnWorkspaceOutputs','on','SaveTime','off','SaveOutput','off', ...
    'SignalLogging','off','SaveFinalState','off','SaveOperatingPoint','off');
params={'InitialState','open';'External','off';'SwitchA','off';'SwitchB','off';'SwitchC','off'};
for k=1:size(params,1)
    in=in.setBlockParameter([mdl '/Three-Phase Breaker'],params{k,1},params{k,2});
end
logs=find_system(mdl,'LookUnderMasks','all','FollowLinks','off','BlockType','ToWorkspace');
for k=1:numel(logs)
    in=in.setBlockParameter(logs{k},'SampleTime','-1');
    in=in.setBlockParameter(logs{k},'Decimation','64');
end
cfg.mode='Ortalama';cfg.electricalStep_s=dt;cfg.powerguiStep_s=dt;
cfg.converterType=get_param([mdl '/PV_Evirici'],'ModelType');
cfg.PWMstep_s=number(get_param([mdl '/PV_PWM'],'Ts'));
assert(strcmp(cfg.converterType,'Average model (Uref-controlled)'), ...
    'Ortalama evirici secimi uygulanmadi; uzun kosu baslatilmadi.');
cfg.windInertia=meta.windInertia;cfg.scenario=action;cfg.stopTime_s=70;
cfg.loggingSampleTime='inherited';cfg.loggingDecimation=64;
cfg.note='Matched cold starts; voltage response/physical plausibility only, not harmonic compliance.';
stamp=char(datetime('now','Format','yyyyMMdd_HHmmss_SSS'));
base=fullfile(dest,['fiziksel_bulut_' action '_' stamp]);
oldWarning=warning;restoreWarnings=onCleanup(@()warning(oldWarning)); %#ok<NASGU>
warning('on','MATLAB:nearlySingularMatrix');warning('on','MATLAB:singularMatrix');
fprintf('70 saniyelik %s kosusu BASLADI.\n',action);timer=tic;
try
    transcript=evalc('out=sim(in);');
catch err
    failureReport=getReport(err,'extended','hyperlinks','off');
    save([base '_HATA.mat'],'cfg','inputs','failureReport');rethrow(err)
end
runtime_s=toc(timer);
save([base '.mat'],'out','in','cfg','inputs','estimate','profile','transcript','runtime_s','-v7.3');
clear restore
assert(isequal(original,readbytes(file)),'Kayitli ana model diskte degisti.');
sampleTimeWarning=contains(lower(transcript),'inconsistent sample times');
matrixWarning=contains(lower(transcript),'close to singular')||contains(lower(transcript),'singular matrix');
result=struct('rawFile',[base '.mat'],'scenario',action,'runtime_s',runtime_s, ...
    'sampleTimeWarning',sampleTimeWarning,'matrixWarning',matrixWarning, ...
    'modelFileUnchanged',true,'estimate',estimate,'profile',profile);
if strcmp(action,'bulut'),result.referenceFile=referenceFile;end
save([base '_ozet.mat'],'result');
fprintf('%s',transcript);
fprintf('Kosu tamamlandi: %.1f saniye.\n',runtime_s);
fprintf('Ornekleme uyari metni: %d; matris uyari metni: %d\n',sampleTimeWarning,matrixWarning);
fprintf('Kayitli SLX birebir ayni: 1\nHam sonuc: %s.mat\n',base);
fprintf('Sabit ve bulut kayitlari birlikte analiz edilmeden olay etkisi raporlanmayacak.\n');
end

function x=number(s)
assert(~isempty(regexp(s,'^[\s\[\]0-9eE+.,;*/()\-]+$','once')),'Sayisal sabit bekleniyor.');
x=str2num(s); %#ok<ST2NM>
assert(isnumeric(x)&&~isempty(x)&&all(isfinite(x(:))),'Gecersiz sayisal parametre.');
end

function x=readbytes(file)
f=fopen(file,'rb');assert(f~=-1,'Dosya okunamadi.');c=onCleanup(@()fclose(f)); %#ok<NASGU>
x=fread(f,inf,'*uint8');
end

function reloadOriginal(mdl,file,wasOpen)
if bdIsLoaded(mdl),close_system(mdl,0);end
load_system(file);if wasOpen,open_system(mdl);end
end
