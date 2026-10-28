function analysis = guc_kalitesi_incelemesi(experiment, stepOut)
% GUC_KALITESI_INCELEMESI Kayitli deneyden PCC RMS ve harmonik analizi.
% pq_pq = guc_kalitesi_incelemesi(pq_isinim);
% Adim karsilastirmasi da varsa:
% pq_pq = guc_kalitesi_incelemesi(pq_isinim,pq_step_out);
% MATLAB yeniden acildiginda: guc_kalitesi_incelemesi komutuyla MAT secin.
% Model yuklemez/degistirmez, simulasyon calistirmaz, eski sonuc aramaz.
% Girdideki gerilim faz-toprak, fiziksel volt; akim inverter tarafindadir.
% Yontem: sabit 50 Hz; 20 ms RMS, 10 ms yenileme; 10 periyot FFT,
% 2-40 harmoniklerden THD. Tam IEC olcum gruplamasi/dedektor yoktur.
% IEEE uygunluk karari verilmez; inverter akimi PCC akimi diye sunulmaz.
% Bu dosyanin MATLAB calistirmasi kullanici tarafinda dogrulanmalidir.

folder=fileparts(mfilename('fullpath'));
sourceFile='Workspace: explicit experiment argument';
if nargin<1
    [name,path]=uigetfile('*.mat','Isinim deneyinin sonuc MAT dosyasini sec');
    assert(~isequal(name,0),'Dosya secimi iptal edildi.');
    sourceFile=fullfile(path,name);
    loaded=load(sourceFile,'results');
    assert(isfield(loaded,'results'),'Secilen dosyada results bulunamadi.');
    experiment=loaded.results;
end
assert(isstruct(experiment) && isfield(experiment,'PCCvoltage') && ...
    isfield(experiment,'inverterCurrent'),'Isinim deney sonucu gerekli.');
[t,V,Fs]=read_record(experiment.PCCvoltage,3);
[ti,I,FsI]=read_record(experiment.inverterCurrent,3);

% Nedensel, bir periyotluk RMS; zaman damgasi pencerenin son ornegi.
n=round(Fs/50); hop=round(Fs/100);
assert(abs(n/Fs-.02)<1e-9 && abs(hop/Fs-.01)<1e-9, ...
    'Ornekleme 20 ms pencere ve 10 ms yenilemeye uygun degil.');
ends=(n:hop:numel(t))'; tr=t(ends); rmsV=zeros(numel(ends),3);
for phase=1:3
    energy=[0;cumsum(V(:,phase).^2)];
    rmsV(:,phase)=sqrt(max(0,(energy(ends+1)-energy(ends-n+1))/n));
end
pu=rmsV/(400/sqrt(3));
before=tr>=.9 & tr<=1.1;
assert(any(before),'Olay oncesi RMS penceresi bulunamadi.');
base=mean(pu(before,:),1);
transitionWindows=[1.2 1.7;1.8 2.3];
phaseNames={'A';'B';'C'};
trNames={'Azalma';'Artma'};
rows=6; Transition=cell(rows,1); Phase=cell(rows,1);
Min_pu=zeros(rows,1); Max_pu=Min_pu; Before_pu=Min_pu;
Below09_samples=Min_pu;
for k=1:2
    sel=tr>=transitionWindows(k,1) & tr<=transitionWindows(k,2);
    assert(any(sel),'PCC gecis penceresi bulunamadi.');
    for phase=1:3
        j=(k-1)*3+phase;
        Transition{j}=trNames{k};Phase{j}=phaseNames{phase};
        Min_pu(j)=min(pu(sel,phase));Max_pu(j)=max(pu(sel,phase));
        Before_pu(j)=base(phase);
        Below09_samples(j)=nnz(pu(sel,phase)<.9);
    end
end
pccTable=table(Transition,Phase,Before_pu,Min_pu,Max_pu,Below09_samples);
fprintf('\n--- PCC RMS: 20 ms PENCERE / 10 ms YENILEME ---\n');
disp(pccTable);
fprintf('Esik alti ornek sayisi olay sayisi veya sag siniflandirmasi degildir.\n');

starts=[.9 1.5 2.1];
conditions={'Once 1000 W/m2';'Dusuk 500 W/m2';'Donus 1000 W/m2'};
voltage=harmonics(t,V,Fs,starts);
current=harmonics(ti,I,FsI,starts);
vTable=harm_table(voltage,conditions,phaseNames);
iTable=harm_table(current,conditions,phaseNames);
fprintf('\n--- PCC GERILIM HARMONIKLERI (RMS BIRIMI V) ---\n');disp(vTable);
fprintf('\n--- INVERTER TARAFI AKIM HARMONIKLERI (RMS BIRIMI A) ---\n');disp(iTable);

analysis=struct('created',datetime('now'),'sourceFile',sourceFile, ...
    'modelFile',experiment.modelFile,'pccTable',pccTable, ...
    'voltageTable',vTable,'inverterCurrentTable',iTable, ...
    'voltageHarmonics',voltage,'inverterCurrentHarmonics',current, ...
    'RMS',struct('t',tr,'rms_V',rmsV,'pu',pu,'beforeMean_pu',base), ...
    'IEEEComplianceEvaluated',false,'fullEventDetectorImplemented',false);
analysis.method=struct('f0_Hz',50,'harmonicOrders',[2 40], ...
    'FFTcycles',10,'rmsWindow_s',.02,'rmsRefresh_s',.01, ...
    'nominalLineLine_V',400,'inverterCurrentIsPCCcurrent',false);
if isfield(experiment,'settings'),analysis.experimentSettings=experiment.settings;end
if isfield(experiment,'inputs'),analysis.experimentInputs=experiment.inputs;end

% Istege bagli: kullanicinin acikca verdigi kucuk adim kosusunu karsilastir.
% Kayit hizi cozum adimi yerine kullanilmaz; bu inceleme PWM yakin samasi degildir.
if nargin>=2
    [ts,vs,fsv]=read_record(stepOut.get('V_sag'),3);
    [tis,is,fsi]=read_record(stepOut.get('pq_Iinv'),3);
    sv=harmonics(ts,vs,fsv,.9);si=harmonics(tis,is,fsi,.9);
    Signal=[repmat({'PCC gerilimi'},3,1);repmat({'Inverter akimi'},3,1)];
    Phase=[phaseNames;phaseNames];
    OldTHD_percent=[voltage.THD_percent(1,:)';current.THD_percent(1,:)'];
    NewTHD_percent=[sv.THD_percent(1,:)';si.THD_percent(1,:)'];
    Difference_percentagePoints=NewTHD_percent-OldTHD_percent;
    comparison=table(Signal,Phase,OldTHD_percent,NewTHD_percent, ...
        Difference_percentagePoints);
    analysis.stepComparison=struct('table',comparison, ...
        'voltage',sv,'inverterCurrent',si);
    fprintf('\n--- ELEKTRIK ADIMI KARSILASTIRMASI: 0.9-1.1 s ---\n');
    disp(comparison);
end

dest=fullfile(folder,'guc_kalitesi_sonuclari');
if ~isfolder(dest),mkdir(dest);end
stem=fullfile(dest,['PQ_' char(datetime('now','Format','yyyyMMdd_HHmmss_SSS'))]);
save([stem '.mat'],'analysis','-v7');
writetable(pccTable,[stem '_PCC_RMS.csv']);
writetable(vTable,[stem '_gerilim_harmonik.csv']);
writetable(iTable,[stem '_inverter_akim_harmonik.csv']);
if isfield(analysis,'stepComparison')
    writetable(analysis.stepComparison.table,[stem '_adim_karsilastirma.csv']);
end
fig=figure('Name','PCC gerilimi: isinim deneyi','Color','w');
subplot(2,1,1);plot(tr,pu);grid on;xlim([.9 2.3]);
ylabel('PCC RMS (pu)');legend('A','B','C');
subplot(2,1,2);plot(tr,100*(pu-base));grid on;xlim([.9 2.3]);
ylabel('Degisim (nominalin %)');xlabel('Zaman (s)');
savefig(fig,[stem '_PCC.fig']);
exportgraphics(fig,[stem '_PCC.png'],'Resolution',150);
fprintf('Analiz, tablolar ve PCC grafigi kaydedildi: %s\n',dest);
fprintf('2-40 harmonik incelemesidir; 10 kHz anahtarlama bandini kapsamaz.\n');
end

function h=harmonics(t,x,Fs,starts)
N=round(.2*Fs);
assert(abs(N/Fs-.2)<1e-9 && Fs/2>2000, ...
    'Harmonik analizi icin ornekleme/pencere uygun degil.');
count=numel(starts);fund=zeros(count,3);THD=fund;total=fund;harm=fund;
H=zeros(40,3,count);windows=zeros(count,2);
for k=1:count
    [distance,first]=min(abs(t-starts(k)));
    assert(distance<=1/Fs && first+N-1<=numel(t), ...
        'On periyotluk analiz penceresi kayitta bulunamadi.');
    ids=first+(0:N-1);segment=x(ids,:);Y=fft(segment)/N;
    bins=round((1:40)*50*N/Fs)+1;
    amplitudes=sqrt(2)*abs(Y(bins,:));
    assert(all(amplitudes(1,:)>1e-6),'Temel bilesen yetersiz.');
    fund(k,:)=amplitudes(1,:);harm(k,:)=sqrt(sum(amplitudes(2:40,:).^2,1));
    THD(k,:)=100*harm(k,:)./fund(k,:);
    total(k,:)=sqrt(mean(segment.^2,1));H(:,:,k)=amplitudes;
    windows(k,:)=[t(ids(1)),t(ids(end))];
end
h=struct('Fs_Hz',Fs,'windows_s',windows,'fundamentalRMS',fund, ...
    'harmonic2to40_RMS',harm,'THD_percent',THD, ...
    'totalRMS',total,'harmonicRMS',H);
end

function tab=harm_table(h,labels,phases)
Condition=cell(9,1);Phase=Condition;Fundamental_RMS=zeros(9,1);
Harmonic2to40_RMS=Fundamental_RMS;THD_percent=Fundamental_RMS;
Total_RMS=Fundamental_RMS;
for k=1:3
    for p=1:3
        j=(k-1)*3+p;Condition{j}=labels{k};Phase{j}=phases{p};
        Fundamental_RMS(j)=h.fundamentalRMS(k,p);
        Harmonic2to40_RMS(j)=h.harmonic2to40_RMS(k,p);
        THD_percent(j)=h.THD_percent(k,p);Total_RMS(j)=h.totalRMS(k,p);
    end
end
tab=table(Condition,Phase,Fundamental_RMS,Harmonic2to40_RMS,THD_percent,Total_RMS);
end

function [t,x,Fs]=read_record(raw,columns)
if isa(raw,'Simulink.SimulationData.Signal'),raw=raw.Values;end
assert(isa(raw,'timeseries'),'Zaman damgali timeseries gerekli.');
t=double(raw.Time(:));x=double(squeeze(raw.Data));
if isvector(x),x=x(:);end
if size(x,1)~=numel(t) && size(x,2)==numel(t),x=x.';end
assert(numel(t)>1 && size(x,1)==numel(t) && size(x,2)==columns && ...
    all(isfinite(x(:))) && all(isfinite(t)) && all(diff(t)>0), ...
    'Kayit boyutlari, zamanlari veya degerleri gecersiz.');
dt=median(diff(t));Fs=1/dt;
assert(max(abs(diff(t)-dt))<1e-9,'Duzenli ornekleme gerekli.');
end
