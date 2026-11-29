function result=pq_olay_detektoru(t,V,options)
% Offline PQ event detector. No model edits, sim calls or toolbox blocks.
% result=pq_olay_detektoru(t,Vabc,struct)
% tests=pq_olay_detektoru('test')   % deterministic labelled unit cases
% RMS: one nominal cycle, refreshed each half cycle. Fixed nominal base.
% Fixed time grid, NOT zero-crossing synchronised; no IEC Class A claim.
% Transient channel: previous-cycle residual, thresholded waveform-change
% candidates; not a physical root-cause classifier. 25 ms default dead time.
if nargin==1 && (ischar(t)||isstring(t)) && strcmp(t,'test')
    result=selfTest;return
end
if nargin<3,options=struct;end
cfg=struct('NominalLineLine_V',400,'Frequency_Hz',50,'AnalysisStart_s',-inf, ...
    'SagThreshold_pu',.9,'SwellThreshold_pu',1.1,'Hysteresis_pu',.02, ...
    'TransientEnabled',true,'TransientThreshold_peak_pu',.05, ...
    'TransientDeadTime_s',.025);
assert(isstruct(options)&&isscalar(options),'options must be a scalar struct.');
keys=fieldnames(options);
for k=1:numel(keys)
    assert(isfield(cfg,keys{k}),'Unknown option: %s',keys{k});cfg.(keys{k})=options.(keys{k});
end
t=double(t(:));V=double(V);
assert(size(V,1)==numel(t)&&size(V,2)==3&&numel(t)>20&& ...
    all(isfinite(t))&&all(isfinite(V(:)))&&all(diff(t)>0), ...
    'Use finite increasing time and an N-by-3 phase-to-ground voltage matrix.');
assert(cfg.NominalLineLine_V>0&&cfg.Frequency_Hz>0&& ...
    cfg.SagThreshold_pu>0&&cfg.SagThreshold_pu<1&&cfg.SwellThreshold_pu>1&& ...
    cfg.Hysteresis_pu>=0&&cfg.SagThreshold_pu+cfg.Hysteresis_pu<1&& ...
    cfg.SwellThreshold_pu-cfg.Hysteresis_pu>1&&cfg.TransientThreshold_peak_pu>0, ...
    'Invalid nominal base, thresholds or hysteresis.');
T=1/cfg.Frequency_Hz;dt=median(diff(t));
assert(max(abs(diff(t)-dt))<max(1e-9,dt*1e-5),'Uniform sampling required; resample explicitly first.');
assert(T/dt>=20,'Need at least 20 samples per nominal cycle for RMS evaluation.');
assert(cfg.TransientDeadTime_s>=T,'Dead time must cover one cycle to suppress residual echoes.');
base=cfg.NominalLineLine_V/sqrt(3);
rt=(t(1)+T:T/2:t(end)+dt*1e-6)';rt=rt(rt<=t(end)+dt*1e-6);
assert(~isempty(rt),'At least one full cycle of data required.');
rt=min(rt,t(end));q=cumtrapz(t,V.^2,1);
rmsV=sqrt(max(0,(interp1(t,q,rt,'linear')-interp1(t,q,max(t(1),rt-T),'linear'))/T));
pu=rmsV/base;keep=rt>=cfg.AnalysisStart_s;
rt=rt(keep);rmsV=rmsV(keep,:);pu=pu(keep,:);
sag=aggregate(rt,pu,cfg.SagThreshold_pu,cfg.Hysteresis_pu,'sag');
swell=aggregate(rt,pu,cfg.SwellThreshold_pu,cfg.Hysteresis_pu,'swell');
transients=emptyTransient;
if cfg.TransientEnabled
    residual=V-interp1(t,V,t-T,'linear',NaN);
    transients=transientCandidates(t,residual,base*sqrt(2),cfg,sag,swell);
end
cfg.RMSWindow_s=T;cfg.RMSRefresh_s=T/2;
cfg.Reference='IEC 61000-4-30 measurement principle; nominal-time-grid implementation, no full conformity assessment.';
cfg.TransientMethod='Previous-cycle residual. One-cycle echo suppression by fixed dead time; events closer than dead time can be missed.';
result=struct('rmsTime_s',rt,'rmsVoltage_V',rmsV,'voltage_pu',pu, ...
    'sag',sag,'swell',swell,'transientCandidates',transients,'cfg',cfg);
end

function events=aggregate(t,u,threshold,hysteresis,kind)
rows=cell(0,9);active=false;start=0;phases=false(1,3);peak=0;left=false;
for k=1:numel(t)
    if strcmp(kind,'sag')
        crossing=u(k,:)<threshold;recover=all(u(k,:)>=threshold+hysteresis);
        extreme=min(u(k,:));
    else
        crossing=u(k,:)>threshold;recover=all(u(k,:)<=threshold-hysteresis);
        extreme=max(u(k,:));
    end
    if ~active&&any(crossing)
        active=true;start=k;phases=crossing;peak=extreme;left=k==1;
    end
    if active
        phases=phases|crossing;
        if strcmp(kind,'sag'),peak=min(peak,extreme);else,peak=max(peak,extreme);end
        if recover
            rows(end+1,:)={kind,t(start),t(k),t(k)-t(start),phaseText(phases),peak,left,false,threshold}; %#ok<AGROW>
            active=false;
        end
    end
end
if active
    rows(end+1,:)={kind,t(start),t(end),t(end)-t(start),phaseText(phases),peak,left,true,threshold};
end
if isempty(rows)
    events=table(cell(0,1),zeros(0,1),zeros(0,1),zeros(0,1),cell(0,1), ...
        zeros(0,1),false(0,1),false(0,1),zeros(0,1), ...
        'VariableNames',{'Kind','Start_s','End_s','Duration_s','Phases', ...
        'ExtremeRMS_pu','LeftCensored','RightCensored','Threshold_pu'});
else
    events=cell2table(rows,'VariableNames',{'Kind','Start_s','End_s','Duration_s','Phases', ...
        'ExtremeRMS_pu','LeftCensored','RightCensored','Threshold_pu'});
end
end

function s=phaseText(mask)
names={'A','B','C'};s=strjoin(names(mask),',');
end

function e=emptyTransient
e=table(zeros(0,1),zeros(0,1),zeros(0,1),zeros(0,1),cell(0,1),false(0,1),false(0,1), ...
    'VariableNames',{'Start_s','PeakTime_s','PeakResidual_V', ...
    'PeakResidual_peak_pu','PeakPhase','NearRMSEdge','CandidateOnly'});
end

function e=transientCandidates(t,r,peakBase,cfg,sag,swell)
rows=cell(0,7);i=find(t>=max(t(1)+1/cfg.Frequency_Hz,cfg.AnalysisStart_s),1);
edges=[sag.Start_s;sag.End_s;swell.Start_s;swell.End_s];
T=1/cfg.Frequency_Hz;
while ~isempty(i)&&i<=numel(t)
    if any(abs(r(i,:))>cfg.TransientThreshold_peak_pu*peakBase)
        % Peak search is limited to the first cycle; the delayed echo is excluded.
        last=find(t<t(i)+T,1,'last');cut=abs(r(i:last,:));
        [val,linearIndex]=max(cut(:));[row,ph]=ind2sub(size(cut),linearIndex);
        near=any(abs(edges-t(i))<=T+T/2);
        rows(end+1,:)={t(i),t(i+row-1),val,val/peakBase,phaseText((1:3)==ph),near,true}; %#ok<AGROW>
        next=find(t>=t(i)+cfg.TransientDeadTime_s,1);
        if isempty(next),break;end
        i=next;
    else
        i=i+1;
    end
end
if isempty(rows),e=emptyTransient;else
    e=cell2table(rows,'VariableNames',{'Start_s','PeakTime_s','PeakResidual_V', ...
        'PeakResidual_peak_pu','PeakPhase','NearRMSEdge','CandidateOnly'});
end
end

function result=selfTest
% Tests exercise numerical detector behaviour, not field/model validation.
fs=20000;t=(0:1/fs:1.2)';f=50;b=400/sqrt(3);phase=[0 -2*pi/3 2*pi/3];
normal=sqrt(2)*b*sin(2*pi*f*t+phase);
rows=cell(0,13);details=cell(0,1);tol=.03;
% Normal: also tests no spurious residual candidates on a clean 50 Hz signal.
r=pq_olay_detektoru(t,normal);
rows(end+1,:)={'Normal',0,height(r.sag),0,height(r.swell),0,height(r.transientCandidates), ...
    NaN,NaN,NaN,NaN,tol,height(r.sag)==0&&height(r.swell)==0&&height(r.transientCandidates)==0};
details{end+1}=r;
% Staggered phase sag: starts with A and ends with B, one polyphase event.
a=ones(size(normal));a(t>=.30&t<.50,1)=.75;a(t>=.40&t<.60,2)=.80;
a(t>=.85&t<1.05,3)=1.20;
r=pq_olay_detektoru(t,normal.*a,struct('TransientEnabled',false));
[se,ee]=timingErrors(r.sag,.30,.60);[swse,swee]=timingErrors(r.swell,.85,1.05);
pass=height(r.sag)==1&&height(r.swell)==1&& ...
    all(abs([se ee swse swee])<=tol)&&strcmp(r.sag.Phases{1},'A,B');
rows(end+1,:)={'Staggered sag + swell (RMS channel)',1,height(r.sag),1,height(r.swell), ...
    0,height(r.transientCandidates),se,ee,swse,swee,tol,pass};details{end+1}=r;
% 0.91 pu plateau must not terminate an already active 0.9 pu sag with 0.02 hysteresis.
a=ones(size(normal));a(t>=.30&t<.40,1)=.85;a(t>=.40&t<.50,1)=.91;
a(t>=.50&t<.60,1)=.89;a(t>=.60&t<.70,1)=.91;
r=pq_olay_detektoru(t,normal.*a,struct('TransientEnabled',false));
[se,ee]=timingErrors(r.sag,.30,.70);
pass=height(r.sag)==1&&height(r.swell)==0&&all(abs([se ee])<=tol);
rows(end+1,:)={'Hysteresis bridge (RMS channel)',1,height(r.sag),0,height(r.swell), ...
    0,height(r.transientCandidates),se,ee,NaN,NaN,tol,pass};details{end+1}=r;
% Known injected damped oscillations. Parameters are fixed, not selected on test output.
v=normal;onsets=[.40 .80];
for k=1:2
    tau=t-onsets(k);idx=tau>=0&tau<.004;
    v(idx,k)=v(idx,k)+.20*sqrt(2)*b*exp(-tau(idx)/.001).*sin(2*pi*3000*tau(idx));
end
r=pq_olay_detektoru(t,v);
if height(r.transientCandidates)==2
    onsetError=max(abs(r.transientCandidates.Start_s-onsets(:)));
else,onsetError=inf;end
pass=height(r.sag)==0&&height(r.swell)==0&&height(r.transientCandidates)==2&&onsetError<=.001;
rows(end+1,:)={'Two labelled oscillations (transient channel)',0,height(r.sag),0,height(r.swell), ...
    2,height(r.transientCandidates),onsetError,NaN,NaN,NaN,.001,pass};details{end+1}=r;
tests=cell2table(rows,'VariableNames',{'Case','ExpectedSag','DetectedSag','ExpectedSwell','DetectedSwell', ...
    'ExpectedTransient','DetectedTransient','SagOrTransientStartError_s','SagEndError_s', ...
    'SwellStartError_s','SwellEndError_s','TimingTolerance_s','Passed'});
result=struct('tests',tests,'details',{details},'allPassed',all(tests.Passed), ...
    'physicalSwitchingRecordValidated',false,'standardConformityClaim',false, ...
    'scope','Four deterministic labelled unit cases. RMS and transient channels also tested separately. No generalisation/combined-event accuracy claim.');
folder=fileparts(mfilename('fullpath'));dest=fullfile(folder,'teslim_kontrolu');
assert(isfolder(dest),'Put this file in Hocaya_Gonderilecek beside existing teslim_kontrolu.');
stamp=char(datetime('now','Format','yyyyMMdd_HHmmss_SSS'));
base=fullfile(dest,['detektor_etiketli_birim_test_' stamp]);
save([base '.mat'],'result');writetable(tests,[base '.csv']);disp(tests);
fprintf('Sentetik birim testlerin tumu gecti: %d\n',result.allPassed);
fprintf('Fiziksel anahtarlama kaydiyla dogrulama HENUZ YOK; tam IEC uygunluk iddiasi YOK.\n');
fprintf('Sonuc: %s.mat\nModel degismedi; Simulink simulasyonu BASLATILMADI.\n',base);
end

function [se,ee]=timingErrors(events,startTime,endTime)
if height(events)==1,se=events.Start_s-startTime;ee=events.End_s-endTime;
else,se=inf;ee=inf;end
end
