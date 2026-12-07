function bitirme_kisa_zaman_adimi_kontrol
% Two SHORT simulations of a NEW COPY; no dataset generation or model training.
% Refines the SPS electrical/network step while holding PWM/controller sampling fixed.
% The original on-disk grid_pq_master.slx is not modified.
homeDir=fullfile(getenv('USERPROFILE'),'Desktop');
source=fullfile(homeDir,'Bitirme_XGBoost', ...
 'Prospective_Test_264_FINAL_20261129_104608','01_Production_Protocol','grid_pq_master.slx');
if ~isfile(source)
 [f,p]=uigetfile('grid_pq_master.slx','Dondurulmus anahtarlamali grid_pq_master.slx dosyasini secin');
 assert(~isequal(f,0),'Model secilmedi; simulasyon baslatilmadi.');source=fullfile(p,f);
end
expected='d1943df7c46d39e73a88bf9fd92f25848b93890a5254e51695cd12e2e49bb3cb';
sourceHash=fileHash(source);
assert(strcmp(sourceHash,expected),'Secilen SLX dogrulanmis snapshot ile eslesmiyor. Kaynak modeli degistirmeyin.');
outDir=tempname(homeDir);mkdir(outDir);
[~,suffix]=fileparts(outDir);mdl=['pq_dt_' regexprep(suffix,'[^a-zA-Z0-9_]','_')];
mdl=mdl(1:min(numel(mdl),namelengthmax));
copyPath=fullfile(outDir,[mdl '.slx']);copyfile(source,copyPath);
addpath(fileparts(source));load_system(copyPath);
cleanup=onCleanup(@() closeCopy(mdl));
assert(strcmp(get_param([mdl '/PV_Evirici'],'ModelType'),'Switching devices'),'PV modeli anahtarlamali degil.');
baseStep=1/2560000;steps=[baseStep baseStep/2];
stopTime=1.4;
rows=cell(4,14);row=0;
for run=1:2
 fprintf('\nKisa sayisal kontrol %d/2 | elektrik adimi %.9g s | simulasyon %.1f s\n',run,steps(run),stopTime);
 in=Simulink.SimulationInput(mdl);
 in=in.setVariable('pv_irradiance',timeseries([1000;1000;500;500],[0;1;1.02;stopTime]),'Workspace',mdl);
 in=in.setVariable('pq_hybrid_wind_profile',timeseries([11;11],[0;stopTime]),'Workspace',mdl);
 in=in.setBlockParameter([mdl '/powergui'],'SampleTime',num2str(steps(run),17));
 % PWM gates remain sampled at the original step in both runs.
 in=in.setBlockParameter([mdl '/PV_PWM'],'Ts',num2str(baseStep,17));
 in=in.setModelParameter('SimulationMode','accelerator','StartTime','0', ...
   'StopTime',num2str(stopTime),'FixedStep',num2str(steps(run),17), ...
   'ReturnWorkspaceOutputs','on');
 ticRun=tic;transcript=evalc('simout=sim(in);');wall=toc(ticRun);
 logFile=fopen(fullfile(outDir,sprintf('run_%d_transcript.txt',run)),'wt');
 fprintf(logFile,'%s',transcript);fclose(logFile);
 nWarnings=numel(regexpi(transcript,'warning'));
 [tv,V]=series(simout.get('V_sag'));[ti,I]=series(simout.get('pq_IPCC'));
 [td,diag]=series(simout.get('pq_dc_diag'));
 assert(size(V,2)==3&&size(I,2)==3&&size(diag,2)==10,'Kayit kanallari beklenen boyutta degil.');
 assert(all(isfinite(V(:)))&&all(isfinite(I(:)))&&all(isfinite(diag(:))),'Sayisal kayitta gecersiz deger var.');
 for win=1:2
  if win==1,label='before_irradiance_change';t0=.8;else,label='after_irradiance_change';t0=1.2;end
  n=round(.2/steps(run));j=find(tv>=t0-steps(run)*.1,1);jj=find(ti>=t0-steps(run)*.1,1);
  assert(j+n-1<=size(V,1)&&jj+n-1<=size(I,1),'FFT penceresi kayitta eksik.');
  vv=V(j:j+n-1,:);ii=I(jj:jj+n-1,:);
  vrms=sqrt(mean(vv.^2,1));irms=sqrt(mean(ii.^2,1));
  spec=abs(fft(vv,[],1));bins=1+(1:50)*10;harm=spec(bins,:);
  thd=100*sqrt(sum(harm(2:50,:).^2,1))./harm(1,:);
  sel=td>=t0&td<t0+.2;vdc=mean(diag(sel,1));
  row=row+1;rows(row,:)={run,label,steps(run),baseStep,vdc, ...
    vrms(1),vrms(2),vrms(3),irms(1),irms(2),irms(3),max(thd),nWarnings,wall};
 end
 clear simout V I diag
end
R=cell2table(rows,'VariableNames',{'run','window','electrical_step_s','PWM_step_s', ...
 'mean_Vdc_V','VA_RMS_V','VB_RMS_V','VC_RMS_V','IA_RMS_A','IB_RMS_A','IC_RMS_A', ...
 'max_phase_voltage_THD_pct','warning_count','wall_time_s'});
writetable(R,fullfile(outDir,'short_time_step_results.csv'));
cmp=cell(2,7);
for win=1:2
 a=R(win,:);b=R(win+2,:);
 vr=100*max(abs(b{1,6:8}-a{1,6:8})./max(abs(b{1,6:8}),eps));
 ir=100*max(abs(b{1,9:11}-a{1,9:11})./max(abs(b{1,9:11}),eps));
 dc=100*abs(b.mean_Vdc_V-a.mean_Vdc_V)/max(abs(b.mean_Vdc_V),eps);
 dh=abs(b.max_phase_voltage_THD_pct-a.max_phase_voltage_THD_pct);
 % Engineering screening criteria, declared here; not IEEE/IEC limits.
 screened=vr<=.5&&ir<=1&&dc<=.5&&max(R.warning_count)==0;
 cmp(win,:)={char(a.window),vr,ir,dc,dh,screened, ...
   'V RMS <=0.5%, I RMS <=1%, mean Vdc <=0.5%, zero logged warnings; engineering screen only'};
end
C=cell2table(cmp,'VariableNames',{'window','max_voltage_RMS_difference_pct', ...
 'max_current_RMS_difference_pct','mean_Vdc_difference_pct','voltage_THD_difference_pp', ...
 'engineering_screen_passed','criterion'});
writetable(C,fullfile(outDir,'short_time_step_comparison.csv'));
assert(strcmp(fileHash(source),sourceHash),'Kaynak dosya hash degisti; baska bir islem dosyayi degistirmis olabilir.');
settings=struct('source_model',source,'source_model_sha256',sourceHash, ...
 'simulation_copy',copyPath,'electrical_steps_s',steps,'PWM_step_s',baseStep, ...
 'controller_step_s',1/20000,'stop_time_s',stopTime, ...
 'scope','One 1.4 s irradiance transition; electrical-step refinement, PWM/controller clocks held fixed. Not all-scenario stability/convergence proof.');
fid=fopen(fullfile(outDir,'settings.json'),'wt');fprintf(fid,'%s',jsonencode(settings));fclose(fid);
save(fullfile(outDir,'short_time_step_summary.mat'),'R','C','settings');
copyfile([mfilename('fullpath') '.m'],fullfile(outDir,'executed_time_step_check.m'));
clear cleanup
zipPath=[outDir '_Zaman_Adimi.zip'];zip(zipPath,{'*'},outDir);
disp(C);fprintf('\nGONDERILECEK ZIP: %s\n',zipPath);
end
function [t,x]=series(r)
if isa(r,'Simulink.SimulationData.Signal'),r=r.Values;end
assert(isa(r,'timeseries'),'Beklenen timeseries cikisi bulunamadi.');
t=double(r.Time(:));x=squeeze(double(r.Data));if size(x,1)~=numel(t),x=x.';end
end
function h=fileHash(p)
fid=fopen(p,'rb');assert(fid~=-1,'Dosya acilamadi.');c=onCleanup(@() fclose(fid));
md=java.security.MessageDigest.getInstance('SHA-256');
while ~feof(fid),buf=fread(fid,1024*1024,'*uint8');if ~isempty(buf),md.update(buf);end,end
h=lower(reshape(dec2hex(typecast(md.digest(),'uint8'),2).',1,[]));
end
function closeCopy(mdl)
if bdIsLoaded(mdl),close_system(mdl,0);end
end
