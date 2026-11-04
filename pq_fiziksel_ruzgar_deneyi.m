function result=pq_fiziksel_ruzgar_deneyi(action)
% IEC 61400-1:2005 EOG equation, declared IIB reference test envelope.
% 'kontrol': input and matched-reference checks only; 'calistir': one 70 s run.
% D=70 m / hub=84 m are WindPACT 1.5 MW BENCHMARK input geometry.
% This is NOT identified geometry/class of the normalized 18.45 kVA turbine.
% No structural certification, stochastic wind field or site assessment.
if nargin<1,action='kontrol';end
action=validatestring(action,{'kontrol','calistir'});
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
% EOG at hub height: IEC 61400-1:2005, equation reproduced in
% Shirzadeh et al. (2020), WES 5, 1755-1770, equations (1)-(5).
% Selected envelope IIB, not a manufacturer classification of this model.
Vhub=11; Vref=42.5; Iref=.14; D=70; zhub=84;
Lambda=.7*min(zhub,60); sigma=Iref*(.75*Vhub+5.6);
Ve1=1.12*Vref; Vgust=min(1.35*(Ve1-Vhub),3.3*sigma/(1+.1*D/Lambda));
T=10.5; t0=40; tau=(0:.001:T)';
v=Vhub-.37*Vgust*sin(3*pi*tau/T).*(1-cos(2*pi*tau/T));
windTime=[0;t0+tau;70]; windSpeed=[Vhub;v;Vhub];
assert(all(diff(windTime)>0)&&all(windSpeed>0)&&abs(v(end)-Vhub)<1e-12, ...
    'EOG zaman/hiz profili gecersiz.');
profile=struct('revision','IEC2005_EOG_IIB_REFERENCE_INPUT_20261101', ...
    'name','IEC2005 EOG, declared IIB benchmark envelope', ...
    'time_s',windTime,'wind_m_s',windSpeed,'start_s',t0,'duration_s',T, ...
    'end_s',t0+T,'baseWind_m_s',Vhub,'referenceWind_m_s',Vref, ...
    'Iref',Iref,'benchmarkRotorDiameter_m',D,'benchmarkHubHeight_m',zhub, ...
    'Lambda1_m',Lambda,'sigma1_m_s',sigma,'Ve1_m_s',Ve1,'Vgust_m_s',Vgust, ...
    'minimumWind_m_s',min(windSpeed),'maximumWind_m_s',max(windSpeed), ...
    'classPolicy','IIB is a SELECTED test envelope, not a certified turbine class.', ...
    'equationSourceURL','https://doi.org/10.5194/wes-5-1755-2020', ...
    'equationSourceSection','Equations (1)-(5), IEC 61400-1:2005 formulation', ...
    'geometrySourceURL','https://doi.org/10.1088/1748-9326/8/2/024009', ...
    'geometrySourceSection','WindPACT 1.5 MW reference turbine, Table 1', ...
    'sampling_s',.001, ...
    'formula','Vhub - 0.37*Vgust*sin(3*pi*tau/T)*(1-cos(2*pi*tau/T)), 0<=tau<=T', ...
    'limits','Uniform hub-height reference excitation applied to a normalized Type4 model. Benchmark D/h are NOT physical geometry of an identified small turbine; no structural, spatial-wind or certification validation.');
estimate=struct('R_phase_ohm',R,'L_phase_H',L,'X_phase_ohm',X, ...
    'V_lineLine_V',VLL, ...
    'formula','DeltaV_pu approx (R_phase*DeltaP_3phase + X_phase*DeltaQ_3phase)/V_LL^2', ...
    'policy','Use actual matched wind electrical P and Q after the run. Do not replace electrical power by instantaneous wind-speed cubed; rotor inertia, pitch and converter dynamics intervene.');
dest=fullfile(folder,'teslim_kontrolu');assert(isfolder(dest),'teslim_kontrolu bulunamadi.');
referenceFile=fullfile(dest,'fiziksel_bulut_sabit_20261101_194910_139.mat');
assert(isfile(referenceFile),'Tamamlanan sabit referans bulunamadi. Yeni kosu baslatilmadi.');
ref=load(referenceFile,'cfg','inputs');
assert(strcmp(ref.cfg.mode,'Ortalama')&&ref.cfg.stopTime_s==70&& ...
    all(ref.inputs.irradiance_W_m2==1000)&&all(ref.inputs.wind_m_s==11)&& ...
    ref.inputs.time_s(1)==0&&ref.inputs.time_s(end)==70, ...
    'Sabit referans girisleri/suresi beklenenden farkli.');
assert(isequaln(ref.cfg.filter,cfg.filter)&& ...
    isequaln(ref.cfg.windInertia,meta.windInertia)&& ...
    strcmp(ref.cfg.timingRevision,cfg.timingRevision)&& ...
    strcmp(ref.cfg.windGenerator,cfg.windGenerator)&& ...
    strcmp(ref.cfg.windMechanical,cfg.windMechanical)&& ...
    abs(ref.cfg.electricalStep_s-1/320000)<1e-14, ...
    'Referans ve mevcut modelin filtre/atalet/zamanlamasi farkli.');
windBlock=[mdl '/Ruzgar_Profil_Girisi'];
assert(strcmp(get_param(windBlock,'VariableName'),'pq_hybrid_wind_profile')&& ...
    strcmp(get_param(windBlock,'Interpolate'),'on'), ...
    'Ruzgar profil girisi/interpolasyonu beklenenden farkli.');
fprintf('\nTamamlanan 70 s sabit referans eslesti; yeniden calistirilmayacak.\n');
fprintf('EOG: 40-50.5 s; IEC2005, SECILMIS IIB test zarfi; T=10.5 s.\n');
fprintf('D=70 m / hub=84 m, buyuk WindPACT REFERANS girisi; kucuk turbin geometrisi degil.\n');
fprintf('Vref=42.5 m/s; Iref=0.14; taban=11 m/s; profil min/max=%.6f / %.6f m/s.\n', ...
    min(windSpeed),max(windSpeed));
fprintf('PV 1000 W/m2 sabit; ayni ortalama model, kontrol ve atalet.\n');
fprintf('Ruzgar hizi keyfi kirpilmaz; guc/gerilim sonucu kosudan sonra belirlenecek.\n');
if strcmp(action,'kontrol')
    result=struct('profile',profile,'estimate',estimate,'referenceFile',referenceFile, ...
        'simulationStarted',false);
    save(fullfile(dest,'fiziksel_ruzgar_giris_plani.mat'),'result');
    fprintf('On kontrol tamamlandi; simulasyon BASLATILMADI, SLX degismedi.\n');return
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
inputs=struct('time_s',[0;70],'irradiance_W_m2',[1000;1000], ...
    'windTime_s',windTime,'wind_m_s',windSpeed);
in=Simulink.SimulationInput(mdl);
in=in.setVariable('pv_irradiance',timeseries([1000;1000],[0;70]),'Workspace',mdl);
in=in.setVariable('pq_hybrid_wind_profile',timeseries(windSpeed,windTime),'Workspace',mdl);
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
cfg.windInertia=meta.windInertia;cfg.scenario='IEC_EOG';cfg.stopTime_s=70;
cfg.loggingSampleTime='inherited';cfg.loggingDecimation=64;
cfg.note='Matched cold-start reference wind input test; benchmark geometry, no small-turbine certification or harmonic compliance claim.';
stamp=char(datetime('now','Format','yyyyMMdd_HHmmss_SSS'));
base=fullfile(dest,['fiziksel_ruzgar_EOG_' stamp]);
oldWarning=warning;restoreWarnings=onCleanup(@()warning(oldWarning)); %#ok<NASGU>
warning('on','MATLAB:nearlySingularMatrix');warning('on','MATLAB:singularMatrix');
fprintf('70 saniyelik EOG kosusu BASLADI. Yeni sabit referans kosusu YOK.\n');timer=tic;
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
result=struct('rawFile',[base '.mat'],'scenario','IEC_EOG','runtime_s',runtime_s, ...
    'sampleTimeWarning',sampleTimeWarning,'matrixWarning',matrixWarning, ...
    'modelFileUnchanged',true,'estimate',estimate,'profile',profile);
result.referenceFile=referenceFile;
save([base '_ozet.mat'],'result');
fprintf('%s',transcript);
fprintf('Kosu tamamlandi: %.1f saniye.\n',runtime_s);
fprintf('Ornekleme uyari metni: %d; matris uyari metni: %d\n',sampleTimeWarning,matrixWarning);
fprintf('Kayitli SLX birebir ayni: 1\nHam sonuc: %s.mat\n',base);
fprintf('Ham kayit tamam. Sabit/EOG karsilastirmasi henuz yapilmadi.\n');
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
