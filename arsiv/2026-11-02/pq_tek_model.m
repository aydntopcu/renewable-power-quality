function result=pq_tek_model(action,mode)
% PQ_TEK_MODEL Tek grid_pq_master.slx icin secim ve kontrol kosusu.
% pq_tek_model('kontrol')                 % Kosu baslatmaz
% pq_tek_model('mod','anahtarlamali')      % Yalnizca secim, kaydet
% pq_tek_model('mod','ortalama')           % Yalnizca secim, kaydet
% pq_tek_model('kisa','ortalama')          % 0.1 s baslangic deneyi
% pq_tek_model('kisa','anahtarlamali')     % 0.1 s baslangic deneyi
% pq_tek_model('isinim','ortalama')       % 2.3 s kontrol stres testi
% pq_tek_model('isinim','anahtarlamali')   % Ayni giris, PWM evirici
% Girdiler model workspace hedefli SimulationInput ile verilir.
% MPPT, fiziksel bulut, sahada dogrulama veya IEEE uygunluk iddiasi yoktur.
% Tum kosular sifirdan baslar. Warm-start kullanilmaz.
% MATLAB runtime olmadan statik incelendi; sonuc dogrulamasi gereklidir.
if nargin<1 || isempty(action),action='kontrol';end
if nargin<2,mode='';end
action=validatestring(action,{'kontrol','mod','kisa','isinim'});
folder=fileparts(mfilename('fullpath'));
mdl='grid_pq_master'; modelFile=fullfile(folder,[mdl '.slx']);
if ~isfile(modelFile)
    modelFile=fullfile(folder,'tek_ana_model',[mdl '.slx']);
end
assert(isfile(modelFile),'Once pq_tek_model_kur ile ana model adayini hazirlayin.');
folder=fileparts(modelFile);
if bdIsLoaded(mdl)
    assert(strcmpi(get_param(mdl,'FileName'),modelFile), ...
        'Ayni adli model baska klasorden acik.');
else
    load_system(modelFile);
end
assert(strcmp(get_param(mdl,'SimulationStatus'),'stopped'),'Model calisiyor.');
assert(strcmp(get_param(mdl,'Dirty'),'off'), ...
    'Aday modelde kaydedilmemis degisiklik var; once inceleyip kaydedin.');
choice=[mdl '/Model_Secimi'];
data=get_param(choice,'UserData');
assert(isstruct(data) && isfield(data,'pq_master'), ...
    'Beklenen tek-model kurulum kaydi bulunamadi.');
meta=data.pq_master;
assert(isfield(meta,'filter') && strcmp(meta.filter.revision,'LCL2_REPORT_20261007_APPLIED_20261101'), ...
    'Runner ve SLX LCL revizyonu uyusmuyor.');
assert(abs(numericStep(get_param([mdl '/' meta.filter.L1Block],'Inductance'))-meta.filter.L1_H)<1e-12 && ...
    abs(numericStep(get_param([mdl '/' meta.filter.L2Block],'Inductance'))-meta.filter.L2_H)<1e-12 && ...
    abs(numericStep(get_param([mdl '/' meta.filter.RCBlock],'ActivePower'))-meta.filter.RCActivePower_W)<1e-6 && ...
    abs(numericStep(get_param([mdl '/' meta.filter.RCBlock],'CapacitivePower'))-meta.filter.RCCapacitivePower_var)<1e-6, ...
    'Filtre bloklari kayitli LCL revizyonundan farkli.');
assert(isfield(meta,'timing') && strcmp(meta.timing.revision,'TIMING_20KHZ_PC0_20261101'), ...
    'Guncel runner ile acik SLX zamanlama surumu uyusmuyor.');
assert(abs(numericStep(get_param([mdl '/Kontrol_PLL'],'Ts'))-meta.timing.controlStep_s)<1e-14, ...
    'PLL ve metadata kontrol periyodu uyusmuyor.');
if ~strcmp(action,'kontrol')
    if isempty(mode),mode='ortalama';end
    mode=validatestring(mode,{'ortalama','anahtarlamali'});
    if strcmp(mode,'ortalama'),label='Ortalama';else,label='Anahtarlamali';end
    set_param(choice,'EviriciTipi',label);
    pq_mdl=mdl; %#ok<NASGU>
    eval(meta.configureCode);
    save_system(mdl);
end

% Secim, komut kaynagi ve ortak zaman adimlarini denetle.
label=get_param(choice,'EviriciTipi');
converter=[mdl '/PV_Evirici']; pwm=[mdl '/PV_PWM'];
if strcmp(label,'Ortalama')
    expectedType='Average model (Uref-controlled)';
    expectedSource=[mdl '/Akim_Kontrol_Deneyi'];
else
    expectedType='Switching devices';expectedSource=pwm;
end
assert(strcmp(get_param(converter,'ModelType'),expectedType), ...
    'Secim ve evirici ModelType ayari uyusmuyor.');
ph=get_param(converter,'PortHandles');
line=get_param(ph.Inport(1),'Line');
assert(line~=-1,'Evirici komutu baglantisiz.');
assert(strcmp(getfullname(get_param(line,'SrcBlockHandle')),expectedSource), ...
    'Evirici komutunun kaynagi secimle uyusmuyor.');
dt=numericStep(get_param(mdl,'FixedStep'));
dpg=numericStep(get_param([mdl '/powergui'],'SampleTime'));
dwt=numericStep(get_param([mdl '/Type4_Ruzgar'],'Ts'));
assert(abs(dt-dpg)<1e-14,'Elektrik ve powergui adimlari farkli.');
assert(dwt>=dt && abs(dwt/dt-round(dwt/dt))<1e-8, ...
    'Type4 adimi elektrik adiminin tam kati degil.');
for k=1:2
    chart=find(sfroot,'-isa','Stateflow.EMChart', ...
        'Path',[mdl '/' meta.controllerPaths{k}]);
    assert(numel(chart)==1 && strcmp(chart.Script,meta.controllerSource{k}) && strcmp(chart.ChartUpdate,'DISCRETE') && abs(numericStep(chart.SampleTime)-meta.timing.controlStep_s)<1e-14, ...
        'Kaynak modelin kontrol kodu degismis.');
end
cfg=struct('modelFile',modelFile,'mode',label, ...
    'electricalStep_s',dt,'powerguiStep_s',dpg,'windStep_s',dwt, ...
    'converterType',get_param(converter,'ModelType'), ...
    'PWMfrequency_Hz',str2double(get_param(pwm,'Fc')), ...
    'matlabRelease',version('-release'), ...
    'windGenerator',get_param([mdl '/Type4_Ruzgar'],'nom'), ...
    'windMechanical',get_param([mdl '/Type4_Ruzgar'],'mec'), ...
    'windTurbineH',get_param([mdl '/Type4_Ruzgar'],'H_WT'), ...
    'validationStatus',meta.validationStatus, ...
    'controlStep_s',meta.timing.controlStep_s, ...
    'PWMstep_s',numericStep(get_param(pwm,'Ts')), ...
    'carrierPhase_deg',str2double(get_param(pwm,'Pc')), ...
    'timingRevision',meta.timing.revision, ...
    'filter',meta.filter, ...
    'note',['PV ortalama/PWM secimi. Type4 iki secenekte de ortalama. ' ...
    'Kurulum update kontrolu dinamik veya fiziksel dogrulama degildir.']);
fprintf('\nTek ana model: %s\n',modelFile);
fprintf('PV evirici: %s\n',label);
fprintf('Elektrik / powergui adimi: %.10g / %.10g s\n',dt,dpg);
fprintf('Type4 adimi: %.10g s\n',dwt);
if any(strcmp(action,{'kontrol','mod'}))
    result=cfg;
    fprintf('Kontrol tamamlandi. Simulasyon BASLATILMADI.\n');
    return
end

if strcmp(action,'kisa'),stopTime=.1;else,stopTime=2.3;end
t=(0:1/20000:stopTime)';G=1000*ones(size(t));
if strcmp(action,'isinim')
    ix=t>=1.2 & t<1.25;G(ix)=1000-500*(t(ix)-1.2)/.05;
    G(t>=1.25 & t<1.8)=500;
    ix=t>=1.8 & t<1.85;G(ix)=500+500*(t(ix)-1.8)/.05;
end
in=Simulink.SimulationInput(mdl);
in=in.setVariable('pv_irradiance',timeseries(G,t),'Workspace',mdl);
in=in.setVariable('pq_hybrid_wind_profile', ...
    timeseries([11;11],[0;stopTime]),'Workspace',mdl);
in=in.setModelParameter('StartTime','0','StopTime',num2str(stopTime,17), ...
    'LoadInitialState','off','ReturnWorkspaceOutputs','on', ...
    'SaveTime','off','SaveOutput','off','SignalLogging','off', ...
    'SaveFinalState','off','SaveOperatingPoint','off');
in=in.setBlockParameter([mdl '/Three-Phase Breaker'],'InitialState','open');
in=in.setBlockParameter([mdl '/Three-Phase Breaker'],'SwitchA','off');
in=in.setBlockParameter([mdl '/Three-Phase Breaker'],'SwitchB','off');
in=in.setBlockParameter([mdl '/Three-Phase Breaker'],'SwitchC','off');
cfg.stopTime_s=stopTime;
cfg.scenario=action; cfg.wind_m_s=11;
cfg.profileNote='50 ms isinim rampasi kontrol stres testidir; fiziksel bulut veya IEC profili degildir.';
inputs=struct('time_s',t,'irradiance_W_m2',G,'wind_m_s',11);
dest=fullfile(folder,'sonuclar');if ~isfolder(dest),mkdir(dest);end
base=fullfile(dest,[action '_' lower(label) '_' ...
    char(datetime('now','Format','yyyyMMdd_HHmmss_SSS'))]);
save([base '_ayarlar.mat'],'cfg','inputs','in');
previousWarnings=warning;
cleanupWarnings=onCleanup(@()warning(previousWarnings)); %#ok<NASGU>
warning('on','MATLAB:nearlySingularMatrix');
warning('on','MATLAB:singularMatrix');
fprintf('Deney basladi: %s / %s, %.1f s.\n',action,label,stopTime);
timer=tic;
try
    transcript=evalc('out=sim(in);');
catch err
    failureReport=getReport(err,'extended','hyperlinks','off');
    save([base '_HATA.mat'],'cfg','inputs','failureReport');
    rethrow(err);
end
runtime_s=toc(timer);
save([base '.mat'],'out','in','cfg','inputs', ...
    'runtime_s','transcript','-v7.3');
fprintf('%s',transcript);
fprintf('Deney tamamlandi: %.1f saniye.\nHam kayit: %s.mat\n',runtime_s,base);
result=struct('rawFile',[base '.mat'],'cfg',cfg,'runtime_s',runtime_s);
names=who(out);
assert(all(ismember({'pq_Vdc_control','pq_dc_Ipv_raw','V_sag', ...
    'pq_Iinv','pq_hybrid_wind'},names)),'Beklenen olcumler eksik.');
if strcmp(action,'kisa')
    fprintf('Kisa baslangic kosusu tamamlandi; kararli durum dogrulamasi DEGILDIR.\n');
    return
end

% Eski kontrol deneyindeki uc pencere; ham veriye dokunulmaz.
[tv,v]=record(out.get('pq_Vdc_control'),1);
[ti,i]=record(out.get('pq_dc_Ipv_raw'),1);
assert(tv(1)>=ti(1) && tv(end)<=ti(end),'PV I/V kayit araliklari farkli.');
p=v.*interp1(ti,i,tv,'linear')/1000;
win=[.9 1.1;1.5 1.7;2.1 2.3];metric=zeros(3,6);
for k=1:3
    ix=tv>=win(k,1) & tv<=win(k,2);
    tw=tv(ix);vw=v(ix);pw=p(ix);span=tw(end)-tw(1);
    assert(numel(tw)>10 && span>0,'Pencere kaydi yetersiz.');
    ii=ti>=win(k,1) & ti<=win(k,2);
    metric(k,:)=[trapz(tw,vw)/span,min(vw),max(vw), ...
        sqrt(trapz(tw,(vw-870).^2)/span),trapz(tw,pw)/span,sum(i(ii)<0)];
end
steady=table({'Once';'Dusuk';'Donus'},win(:,1),win(:,2), ...
    metric(:,1),metric(:,2),metric(:,3),metric(:,4),metric(:,5),metric(:,6), ...
    'VariableNames',{'Condition','Start_s','End_s','MeanVdc_V', ...
    'MinVdc_V','MaxVdc_V','RmsError_V','MeanPVpower_kW','NegativeIpvSamples'});
disp(steady);result.steady=steady;
writetable(steady,[base '_calisma.csv']);
save([base '.mat'],'steady','-append');
fprintf('Yeni tek-model sonucu, eski SCIG sonucuyla ayni sayilmaz.\n');
fprintf('Type4 ilk 2.3 s boyunca oturma gecisinde olabilir; bu kontrol stres testidir.\n');
end

function x=numericStep(s)
assert(~isempty(regexp(s,'^[0-9.eE+*/() -]+$','once')), ...
    'Adim sayisal ifade olmali.');
x=str2num(s); %#ok<ST2NM>
assert(isscalar(x) && isfinite(x) && x>0,'Gecersiz adim.');
end

function [t,x]=record(raw,n)
if isa(raw,'Simulink.SimulationData.Signal'),raw=raw.Values;end
assert(isa(raw,'timeseries'),'Timeseries kaydi gerekli.');
t=double(raw.Time(:));x=squeeze(double(raw.Data));
if n==1,x=x(:);elseif size(x,1)~=numel(t),x=x.';end
assert(size(x,1)==numel(t) && size(x,2)==n && numel(t)>1 && ...
    all(diff(t)>0) && all(isfinite(x(:))),'Olcum kaydi gecersiz.');
end
