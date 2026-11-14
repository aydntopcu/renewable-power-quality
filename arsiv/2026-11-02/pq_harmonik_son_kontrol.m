function result=pq_harmonik_son_kontrol(harmonicResult,out)
% Reduced passive per-phase LCL check; no model edits or simulation.
% Input: pq_harmonik_sonuc (saved/current analysis result struct).
% Optional second input: pq_kurtarma.out for subgroup/nonfundamental screening.
% No Control System Toolbox required. This is NOT a sampled closed-loop test.
assert(isstruct(harmonicResult)&&isfield(harmonicResult,'sourceCfg'), ...
    'Girdi pq_harmonik_sonuc yapisi olmali.');
cfg=harmonicResult.sourceCfg;f=cfg.filter;
assert(strcmp(f.revision,'LCL2_REPORT_20261007_APPLIED_20261101'), ...
    'Beklenen filtre revizyonu degil.');
L1=f.L1_H;L2=f.L2_H;Lg=f.gridL_H;C=f.Cf_F;Rd=f.Rd_ohm;
% Previously checked transformer+MV-line series equivalent referred to LV.
% The archived L1 and L2 blocks are L-only; their inactive R mask values
% are NOT inserted into the reduced circuit.
Rg=.00419756;Le=L2+Lg;
assert(all([L1 Le C Rd Rg]>0),'Pasif elemanlar pozitif olmali.');
% x=[inverter-side current; internal capacitor voltage; grid-side current].
% Junction voltage v_f = v_C + Rd*(i1-i2).
A=[-Rd/L1 -1/L1 Rd/L1;1/C 0 -1/C;Rd/Le 1/Le -(Rd+Rg)/Le];
A0=[0 -1/L1 0;1/C 0 -1/C;0 1/Le -Rg/Le];
p=eig(A);p0=eig(A0);zeta=-real(p)./abs(p);
natural=abs(p)/(2*pi);damped=abs(imag(p))/(2*pi);
modes=table(real(p),imag(p),natural,damped,zeta, ...
    'VariableNames',{'PoleReal_per_s','PoleImag_rad_s','NaturalFrequency_Hz', ...
    'DampedFrequency_Hz','DampingRatio'});
pair=imag(p)>1;assert(sum(pair)==1,'Tek rezonans cifti bekleniyor.');
resonance=table(sqrt((L1+Le)/(L1*Le*C))/(2*pi),damped(pair),zeta(pair), ...
    -log(.02)/(-real(p(pair)))*1000,f.RCActivePower_W, ...
    100*f.RCActivePower_W/f.PV_STC_W, ...
    'VariableNames',{'UndampedResonance_Hz','DampedPoleFrequency_Hz', ...
    'ResonantModeDampingRatio','ResonantModeEnvelope2percent_ms', ...
    'Nominal50HzRC_Loss_W','NominalLoss_percentPV_STC'});
% Actual measured harmonic peaks, not inferred from poles.
rows=cell(0,6);labels=harmonicResult.signalLabels;conditions=harmonicResult.conditions;
for s=1:3
    for w=1:3
        H=harmonicResult.harmonicRMS{s,w};ratio=100*H./H(1,:);
        target=ratio(2:50,:);[peak,ind]=max(target(:));
        [ord,ph]=ind2sub([49 3],ind);names={'A','B','C'};
        near=max(ratio(40:50,:),[],'all');
        rows(end+1,:)={labels{s},conditions{w},ord+1,names{ph},peak,near}; %#ok<AGROW>
    end
end
peaks=cell2table(rows,'VariableNames',{'Signal','Condition','LargestHarmonicOrder', ...
    'PeakPhase','LargestHarmonic_percentFundamental','MaxH40to50_percentFundamental'});
freq=logspace(1,4.7,2400)';gain=zeros(numel(freq),2);B=[1/L1;0;0];Co=[0 0 1];
for k=1:numel(freq)
    Z=1i*2*pi*freq(k)*eye(3);
    gain(k,1)=abs(Co*((Z-A0)\B));gain(k,2)=abs(Co*((Z-A)\B));
end
result=struct('sourceFile',harmonicResult.sourceFile,'sourceCfg',cfg, ...
    'states',{{'i1_A','vC_V','i2_A'}},'A',A,'gridR_LV_ohm',Rg, ...
    'gridRSource','Previously verified transformer + MV line series equivalent, referred to 400 V; excludes magnetizing and shunt load branches.', ...
    'poles',p,'polesWithoutRd',p0,'modes',modes,'resonance',resonance,'harmonicPeaks',peaks, ...
    'frequency_Hz',freq,'transferMagnitude_A_per_V',gain,'passivePolesStable',all(real(p)<0), ...
    'simulationStarted',false, ...
    'scope',['Reduced continuous passive circuit with stiff upstream voltage source. ' ...
    'Omits local load/wind impedances, controller feedback/feedforward, PLL and digital delays. ' ...
    'No closed-loop stability certification. Resonant envelope time is NOT whole-system settling time. ' ...
    'RC nominal 50 Hz loss is a design parameter, NOT total measured PWM loss.']);
if nargin>=2
    [result.currentScreening,result.currentSubgroups,result.modelCurrentReference]=currentScreen(out,cfg);
end
folder=fileparts(mfilename('fullpath'));dest=fullfile(folder,'teslim_kontrolu');
assert(isfolder(dest),'Kodu Hocaya_Gonderilecek klasorune koyun.');
stamp=char(datetime('now','Format','yyyyMMdd_HHmmss_SSS'));
prefix=fullfile(dest,['LCL_pasif_denetim_' stamp]);
result.summaryFile=[prefix '.mat'];save(result.summaryFile,'result');
writetable(modes,[prefix '_kutuplar.csv']);writetable(peaks,[prefix '_harmonik_tepeler.csv']);
if isfield(result,'currentScreening')
    writetable(result.currentScreening,[prefix '_akim_on_karsilastirma.csv']);
end
fig=figure('Visible','off','Color','w');c=onCleanup(@()close(fig)); %#ok<NASGU>
semilogx(freq,20*log10(gain),'LineWidth',1.1);grid on;
xlabel('Frekans [Hz]');ylabel('|I2 / Uinv| [dB(A/V)]');
legend('Rd=0 karsilastirmasi','Mevcut Rd','Location','best');
title('Pasif LCL esdegeri; kontrolor ve sayisal gecikmeler dahil degil');
ax=gca;ax.Toolbar.Visible='off';exportgraphics(fig,[prefix '.png'],'Resolution',150);
fprintf('\n--- PASIF LCL KUTUPLARI ---\n');disp(modes);
fprintf('\n--- REZONANS VE NOMINAL KAYIP ---\n');disp(resonance);
fprintf('\n--- KAYITTAKI HARMONIK TEPELER ---\n');disp(peaks);
if isfield(result,'currentScreening')
    fprintf('\n--- AKIM ALT GRUPLARI / MODEL TABANLI ON KARSILASTIRMA ---\n');disp(result.currentScreening);
    fprintf('Model referansi: %.9f A. PV STC + ruzgar VA tabani; dogrulanmis AC plaka akimi DEGILDIR.\n', ...
        result.modelCurrentReference.current_A);
    fprintf('Evirici tarafi icin ayri PV model referansi: %.9f A.\n',result.modelCurrentReference.PV_current_A);
    fprintf('IEEE1547 oranlari yalniz bu model tabaninda on karsilastirmadir; RPA/sertifikasyon sonucu DEGILDIR.\n');
    fprintf('IEEE519 TDD paydasi tanimli degil; TDD henuz hesaplanmadi.\n');
end
fprintf('Pasif indirgenmis devrenin kutuplari sol yari duzlemde: %d\n',result.passivePolesStable);
fprintf('Bu, sayisal kontrolor dahil kapali cevrim kararlilik sonucu DEGILDIR.\n');
fprintf('Kayit: %s\nGrafik: %s.png\n',result.summaryFile,prefix);
fprintf('Model acilmadi/degismedi; yeni simulasyon YOK.\n');
end

function [summary,subgroups,reference]=currentScreen(out,cfg)
assert(isa(out,'Simulink.SimulationOutput'),'Ikinci girdi bellekteki out olmali.');
assert(~isempty(regexp(cfg.windGenerator,'^[\s\[\]0-9eE+.,;*/()\-]+$','once')), ...
    'Ruzgar guc tabani sayisal sabit olmali.');
nom=str2num(cfg.windGenerator); %#ok<ST2NM>
assert(numel(nom)==3&&nom(1)>0,'Gecersiz ruzgar guc tabani.');
Sref=cfg.filter.PV_STC_W+nom(1);Iref=Sref/(sqrt(3)*400);
reference=struct('apparentPower_VA',Sref,'current_A',Iref, ...
    'PV_current_A',cfg.filter.PV_STC_W/(sqrt(3)*400), ...
    'bySignal_A',[cfg.filter.PV_STC_W/(sqrt(3)*400),Iref], ...
    'basis','PV STC power assumed unity-PF apparent reference + wind generator VA, at 400 V.', ...
    'verifiedACNameplate',false,'IEEE519_MaxDemandCurrent',false, ...
    'source','IEEE Std 1547-2018 section 7.3 Tables 26/27; screening only.', ...
    'sourceURL','https://standards.ieee.org/ieee/1547/5915/', ...
    'limits','Inverter current is before LCL; net PCC current includes local load. Neither alone establishes DER-only current at a verified RPA. Fixed nominal frequency, no background subtraction or standard statistical test. Nonfundamental RMS includes DC and window variation as well as harmonics/interharmonics and high-frequency content; not a stationary DER TRD compliance result.');
names={'pq_Iinv','pq_IPCC'};labels={'Inverter-side current','Net PCC current'};
starts=[.9 1.5 2.1];conditions={'Once','Dusuk','Donus'};
phase={'A','B','C'};rows=cell(0,12);subgroups=cell(2,3);
orders=(2:49)';limit=zeros(size(orders));
limit(orders<11)=4;limit(orders>=11&orders<17)=2;
limit(orders>=17&orders<23)=1.5;limit(orders>=23&orders<35)=.6;
limit(orders>=35)=.3;limit(orders==2)=1;limit(orders==4)=2;limit(orders==6)=3;
for s=1:2
    Iref=reference.bySignal_A(s);
    raw=out.get(names{s});
    if isa(raw,'Simulink.SimulationData.Signal'),raw=raw.Values;end
    assert(isa(raw,'timeseries'),'Akim timeseries kaydi gerekli.');
    t=double(raw.Time(:));dt=(t(end)-t(1))/(numel(t)-1);Fs=1/dt;
    assert(size(raw.Data,1)==numel(t)&&size(raw.Data,2)==3,'N-by-3 akim kaydi gerekli.');
    N=round(.2/dt);df=Fs/N;assert(abs(df-5)<1e-6,'200 ms/5 Hz FFT gerekli.');
    for w=1:3
        first=round((starts(w)-t(1))/dt)+1;idx=first+(0:N-1);
        assert(first>=1&&idx(end)<=numel(t),'Akim penceresi eksik.');
        y=double(raw.Data(idx,:));assert(all(isfinite(y(:))),'Akim verisi gecersiz.');
        F=fft(y,[],1);sp=abs(F(1:floor(N/2)+1,:))/N;
        sp(2:end-1,:)=sqrt(2)*sp(2:end-1,:);
        h=1+round((1:50)*50/df);
        H=sqrt(sp(h-1,:).^2+sp(h,:).^2+sp(h+1,:).^2);
        subgroups{s,w}=H;
        rmsAll=sqrt(mean(y.^2,1));I1=sp(h(1),:);
        nonfund=sqrt(max(0,rmsAll.^2-I1.^2));
        harmonic=sqrt(sum(H(2:50,:).^2,1));
        ratios=(100*H(2:49,:)/Iref)./limit;
        for ph=1:3
            [worst,ord]=max(ratios(:,ph));
            rows(end+1,:)={labels{s},conditions{w},phase{ph},I1(ph),harmonic(ph), ...
                nonfund(ph),100*nonfund(ph)/Iref,worst,orders(ord),NaN,mean(y(:,ph)),Iref}; %#ok<AGROW>
        end
    end
end
summary=cell2table(rows,'VariableNames',{'Signal','Condition','Phase','FundamentalRMS_A', ...
    'HarmonicSubgroup2to50_RMS_A','AllNonfundamentalRMS_A', ...
    'Nonfundamental_percentModelReference','Max1547IndividualLimitRatio_modelReference', ...
    'Worst1547HarmonicOrder_modelReference','IEEE519_TDD_percent','MeanCurrent_A','ModelReferenceCurrent_A'});
end
