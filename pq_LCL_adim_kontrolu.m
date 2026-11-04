function result=pq_LCL_adim_kontrolu(action)
% Yeni LCL2 filtresinde sabit PWM/kontrol ile tek yari elektrik adimi kosusu.
% 'kontrol': salt okunur on kontrol. 'calistir': tek 2.3 s kosu ve analiz.
% Kayitli SLX/runner degistirilmez. Onceki LCL surumuyle sonuc karistirilmaz.
if nargin<1,action='kontrol';end
action=validatestring(action,{'kontrol','calistir'});
folder=fileparts(mfilename('fullpath'));mdl='grid_pq_master';
modelFile=fullfile(folder,[mdl '.slx']);
sourceFile=fullfile(folder,'sonuclar','isinim_anahtarlamali_20261101_144050_132.mat');
assert(isfile(modelFile)&&isfile(sourceFile),'Kod ana modelin yaninda olmali; son LCL2 kaydi gerekli.');
assert(strcmpi(which('pq_tek_model'),fullfile(folder,'pq_tek_model.m')), ...
 'Runner baska klasorde; MATLAB Current Folder/yol ayarini kontrol edin.');
status=feval('pq_tek_model','kontrol');
assert(strcmpi(status.modelFile,modelFile),'Baska klasordeki ana model acik.');
assert(strcmp(status.mode,'Anahtarlamali'),'Anahtarlamali secenek gerekli.');
assert(strcmp(get_param(mdl,'FastRestart'),'off'),'Fast Restart kapali olmali.');
assert(strcmp(get_param([mdl '/PV_PWM'],'SamplingTechnique'),'Natural')&& ...
 strcmp(get_param([mdl '/powergui'],'SolverType'),'Tustin/Backward Euler (TBE)')&& ...
 strcmp(get_param([mdl '/powergui'],'Interpol'),'off'),'Beklenen PWM/powergui ayarlari farkli.');
ref=load(sourceFile,'in','cfg','inputs');
assert(all(isfield(ref,{'in','cfg','inputs'})),'Beklenen ham sonuc dosyasi degil.');
oldStep=1/2560000;newStep=1/5120000;
assert(isfield(ref.cfg,'filter')&&strcmp(ref.cfg.filter.revision, ...
 'LCL2_REPORT_20261007_APPLIED_20261101')&&isequal(ref.cfg.filter,status.filter), ...
 'Referans kosunun LCL filtresi guncel modelle ayni degil.');
assert(abs(ref.cfg.electricalStep_s-oldStep)<1e-14&& ...
 abs(ref.cfg.PWMstep_s-oldStep)<1e-14&&ref.cfg.stopTime_s==2.3&& ...
 abs(ref.cfg.controlStep_s-1/20000)<1e-14&&ref.cfg.carrierPhase_deg==0&& ...
 ref.cfg.PWMfrequency_Hz==10000,'Referans zamanlama/deney ayarlari farkli.');
assert(abs(status.electricalStep_s-oldStep)<1e-14&& ...
 abs(status.PWMstep_s-oldStep)<1e-14&& ...
 status.controlStep_s==ref.cfg.controlStep_s&&status.windStep_s==ref.cfg.windStep_s&& ...
 status.carrierPhase_deg==0&&status.PWMfrequency_Hz==10000,'Kayitli modelin zamanlamasi farkli.');
assert(strcmp(ref.in.ModelName,mdl),'Referans SimulationInput model adi farkli.');
refinedIn=ref.in;
refinedIn=refinedIn.setModelParameter('StartTime','0','StopTime','2.3', ...
 'LoadInitialState','off','SolverType','Fixed-step','Solver','FixedStepDiscrete', ...
 'FixedStep',num2str(newStep,17));
refinedIn=refinedIn.setBlockParameter([mdl '/powergui'],'SampleTime',num2str(newStep,17));
refinedIn=refinedIn.setBlockParameter([mdl '/PV_PWM'],'Ts',num2str(oldStep,17));
cfg=ref.cfg;cfg.electricalStep_s=newStep;cfg.powerguiStep_s=newStep;
cfg.sourceResult=sourceFile;
cfg.stepNote='LCL2: yalniz elektrik adimi yari; PWM, kontrol/PLL, Type4 ve girdiler sabit.';
result=struct('sourceFile',sourceFile,'cfg',cfg,'simulationPerformed',false);
fprintf('Yeni LCL2: PWM sabit %.9f us; kontrol/PLL sabit 50 us.\n',oldStep*1e6);
fprintf('Yalniz elektrik/powergui: %.9f -> %.9f us.\n',oldStep*1e6,newStep*1e6);
fprintf('Girisler son yeni-filtre kosusunun SimulationInput kaydindan.\n');
if strcmp(action,'kontrol')
 fprintf('On kontrol tamamlandi; simulasyon BASLATILMADI, dosya DEGISMEDI.\n');return
end

originalBytes=fileBytes(modelFile);wasOpen=strcmp(get_param(mdl,'Open'),'on');
dest=fullfile(folder,'teslim_kontrolu');if ~isfolder(dest),mkdir(dest);end
base=fullfile(dest,['LCL2_yari_elektrik_adimi_' ...
 char(datetime('now','Format','yyyyMMdd_HHmmss_SSS'))]);
inputs=ref.inputs;
save([base '_ayarlar.mat'],'refinedIn','cfg','inputs','sourceFile');
restoreGuard=onCleanup(@()restoreModel(mdl,modelFile,wasOpen));
warn=warning;warningGuard=onCleanup(@()warning(warn)); %#ok<NASGU>
warning('on','MATLAB:nearlySingularMatrix');warning('on','MATLAB:singularMatrix');
fprintf('Yeni LCL2 yari-adim deneyi basladi: 2.3 s.\n');
timer=tic;
try
 transcript=evalc('refinedOut=sim(refinedIn);');
catch err
 failureReport=getReport(err,'extended','hyperlinks','off');
 save([base '_HATA.mat'],'cfg','failureReport');
 clear restoreGuard
 rethrow(err)
end
runtime_s=toc(timer);
save([base '.mat'],'refinedOut','refinedIn','cfg','inputs','sourceFile', ...
 'runtime_s','transcript','-v7.3');
fprintf('%s',transcript);
fprintf('Kosu tamamlandi: %.1f saniye.\nHam kayit: %s.mat\n',runtime_s,base);
clear restoreGuard
assert(isequal(originalBytes,fileBytes(modelFile)),'Diskteki model degismis; kontrol edin.');

% Ayni anda iki buyuk ham ciktiyi bellekte tutma.
fprintf('Yari-adim sonucu ozetleniyor; yeni simulasyon YOK.\n');
briefFine=summarize(refinedOut,transcript);
clear refinedOut
fprintf('Onceki yeni-filtre kaydi okunuyor; yeni simulasyon YOK.\n');
old=load(sourceFile,'out','transcript');
briefReference=summarize(old.out,old.transcript);clear old
result.simulationPerformed=true;result.runtime_s=runtime_s;
result.rawFile=[base '.mat'];result.modelFileUnchanged=true;
result.reference=briefReference;result.finer=briefFine;
result.note=['Iki elektrik adiminda duyarlilik karsilastirmasi; genel fiziksel, ' ...
 'tum harmoniklerde yakinsama veya IEEE uygunluk dogrulamasi degildir.'];
conditions={'Once';'Dusuk';'Donus'};
result.pvTable=[table(repmat({'Referans'},3,1),conditions, ...
 'VariableNames',{'Run','Condition'}),array2table(briefReference.pv, ...
 'VariableNames',briefReference.pvColumns); ...
 table(repmat({'Yari elektrik adimi'},3,1),conditions, ...
 'VariableNames',{'Run','Condition'}),array2table(briefFine.pv, ...
 'VariableNames',briefFine.pvColumns)];
disp(result.pvTable);
rows=cell(6,5);n=0;
for j=1:2
 for phase=1:3
  n=n+1;a=briefReference.fundamental(:,phase,j);b=briefFine.fundamental(:,phase,j);
  if j==1,label='PCC gerilimi';unit='V';else,label='Evirici tarafi akimi';unit='A';end
  rows(n,:)={label,char('A'+phase-1),unit,max(abs(abs(b)-abs(a))), ...
   max(abs(b-a))};
 end
end
result.fundamentalTable=cell2table(rows,'VariableNames',{'Signal','Phase','Unit', ...
 'MaxAmplitudeDifference_RMS','MaxPhasorDifference_RMS'});
disp(result.fundamentalTable);
result.dc20msMaxDifference_V=max(abs(briefFine.dc20ms_V-briefReference.dc20ms_V));
result.power20msMaxDifference_kW=max(abs(briefFine.power20ms_kW-briefReference.power20ms_kW));
fprintf('20 ms ortalama Vdc en buyuk farki: %.9f V\n',result.dc20msMaxDifference_V);
fprintf('20 ms ortalama PV gucu en buyuk farki: %.9f kW\n',result.power20msMaxDifference_kW);
fprintf('Matris uyari metni, referans/yari adim: %d / %d\n', ...
 briefReference.matrixWarning,briefFine.matrixWarning);
fprintf('Kayitli SLX birebir ayni: 1\n');
save([base '_ozet.mat'],'result');
writetable(result.pvTable,[base '_PV.csv']);
writetable(result.fundamentalTable,[base '_50Hz.csv']);
fprintf('Kucuk ozet kaydedildi:\n%s_ozet.mat\n',base);
end

function s=summarize(out,transcript)
win=[.9 1.1;1.5 1.7;2.1 2.3];
s=struct;s.pv=zeros(3,9);
s.pvColumns={'MeanVdc_V','RmsVdcError_V','MinVdc_V','MaxVdc_V', ...
 'MeanIpv_A','IpvRMSDeviation_A','MinIpv_A','NegativeIpvSamples','MeanPVpower_kW'};
[tv,v]=record(out.get('pq_Vdc_control'),1);
[ti,i]=record(out.get('pq_dc_Ipv_raw'),1);
assert(tv(1)>=ti(1)&&tv(end)<=ti(end),'PV I/V zaman araliklari farkli.');
p=v.*interp1(ti,i,tv,'linear')/1000;
for k=1:3
 a=tv>=win(k,1)&tv<=win(k,2);b=ti>=win(k,1)&ti<=win(k,2);
 t=tv(a);z=v(a);pt=p(a);d=t(end)-t(1);
 it=ti(b);ix=i(b);id=it(end)-it(1);im=trapz(it,ix)/id;
 s.pv(k,:)=[trapz(t,z)/d,sqrt(trapz(t,(z-870).^2)/d),min(z),max(z), ...
  im,sqrt(trapz(it,(ix-im).^2)/id),min(ix),sum(ix<0),trapz(t,pt)/d];
end
s.time_s=(.91:.001:2.28)';
c=cumtrapz(tv,v);s.dc20ms_V=(interp1(tv,c,s.time_s+.01)-interp1(tv,c,s.time_s-.01))/.02;
c=cumtrapz(tv,p);s.power20ms_kW=(interp1(tv,c,s.time_s+.01)-interp1(tv,c,s.time_s-.01))/.02;
clear tv ti v i p c
s.fundamental=complex(zeros(3,3,2));
names={'V_sag','pq_Iinv'};
for j=1:2
 [t,x]=record(out.get(names{j}),3);
 for k=1:3
  % Exact 0.2 s endpoints, with interpolation only at window edges.
  inside=t>win(k,1)&t<win(k,2);
  tw=[win(k,1);t(inside);win(k,2)];
  xx=[interp1(t,x,win(k,1),'linear');x(inside,:);interp1(t,x,win(k,2),'linear')];
  a=2/.2*trapz(tw,xx.*sin(2*pi*50*tw));
  b=2/.2*trapz(tw,xx.*cos(2*pi*50*tw));
  s.fundamental(k,:,j)=(a+1i*b)/sqrt(2);
 end
end
log=lower(string(transcript));
s.matrixWarning=contains(log,'close to singular')|| ...
 contains(log,'nearly singular')||contains(log,'singular matrix');
s.transcript=transcript;
assert(all(isfinite(s.pv(:)))&&all(isfinite(s.dc20ms_V))&& ...
 all(isfinite(s.power20ms_kW))&&all(isfinite(s.fundamental(:))), ...
 'Ozet hesapta sonlu olmayan sonuc.');
end
function [t,x]=record(raw,n)
if isa(raw,'Simulink.SimulationData.Signal'),raw=raw.Values;end
assert(isa(raw,'timeseries'),'Timeseries kaydi bekleniyor.');
t=double(raw.Time(:));x=squeeze(double(raw.Data));
if n==1,x=x(:);elseif size(x,1)~=numel(t),x=x.';end
assert(size(x,1)==numel(t)&&size(x,2)==n&&all(diff(t)>0)&& ...
 all(isfinite(x(:))),'Olcum boyutu veya zaman bilgisi gecersiz.');
end
function b=fileBytes(path)
f=fopen(path,'rb');assert(f>=0,'Model dosyasi okunamadi.');
g=onCleanup(@()fclose(f)); %#ok<NASGU>
b=fread(f,inf,'*uint8');
end
function restoreModel(mdl,path,wasOpen)
if bdIsLoaded(mdl),close_system(mdl,0);end
load_system(path);if wasOpen,open_system(mdl);end
end
