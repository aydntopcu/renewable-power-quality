function result=pq_PCC_harmonik_analizi(out,rawFile,IL_A)
% Offline analysis of the ALREADY LOADED output. No sim or model operations.
% Usage: pq_PCC_harmonik_analizi(pq_kurtarma.out,pq_son_dosya)
% Optional IL_A: independently justified PCC maximum-demand fundamental RMS
% current, scalar or [A B C]. Default NaN: no invented IEEE 519 TDD base.
% Exact nominal harmonic bins, NOT IEC harmonic subgroups/interharmonics.
% Revision 2: estimate dt from the full time span, not rounded differences.
if nargin<3,IL_A=NaN;end
assert(isa(out,'Simulink.SimulationOutput'),'Bellekteki SimulationOutput gerekli.');
assert(isfile(rawFile),'Kaynak sonuc dosyasi bulunamadi.');
if isscalar(IL_A),IL_A=repmat(IL_A,1,3);else,IL_A=IL_A(:).';end
assert(numel(IL_A)==3&&(all(isnan(IL_A))||all(isfinite(IL_A)&IL_A>0)), ...
    'IL_A bos birakilmali veya gerekceli pozitif skaler/uc faz RMS tabani olmali.');
folder=fileparts(mfilename('fullpath'));dest=fullfile(folder,'teslim_kontrolu');
assert(isfolder(dest),'Kodu Hocaya_Gonderilecek klasorune koyun.');
info=load(rawFile,'cfg','transcript','steady');
assert(strcmp(info.cfg.mode,'Anahtarlamali')&&info.cfg.stopTime_s>=2.3, ...
    'Kaynak ayarlari beklenen anahtarlamali 2.3 s kosusu degil.');
names={'V_sag','pq_Iinv','pq_IPCC'};
assert(all(ismember(names,who(out))),'PCC gerilim/evirici/PCC akim kayitlari eksik.');
labels={'PCC voltage','Inverter-side current','Net PCC current'};
units={'V','A','A'};phases={'A','B','C'};
conditions={'Once','Dusuk','Donus'};starts=[.9 1.5 2.1];duration=.2;
selfCheck=calculatorCheck;
rows=cell(0,17);samplingRows=cell(0,7);spectra=cell(3,3);cycles=cell(3,3);waves=cell(3,3);
for s=1:3
    fprintf('%d/3: %s; bellekteki kayit, yeni simulasyon YOK.\n',s,labels{s});
    raw=out.get(names{s});
    if isa(raw,'Simulink.SimulationData.Signal'),raw=raw.Values;end
    assert(isa(raw,'timeseries'),'Beklenen timeseries bulunamadi: %s',names{s});
    t=double(raw.Time(:));
    assert(numel(t)>1000&&all(isfinite(t)),'Gecersiz zaman kaydi.');
    % Differencing adjacent double timestamps magnifies cancellation errors.
    % The full-span estimate averages that error over millions of samples.
    d=diff(t);dt=(t(end)-t(1))/(numel(t)-1);jitter=max(abs(d-dt));
    assert(dt>0&&all(d>0)&&jitter<max(1e-10,dt*1e-5),'Uniform kayit gerekli.');
    clear d
    assert(size(raw.Data,1)==numel(t)&&size(raw.Data,2)==3&&ndims(raw.Data)==2, ...
        'N-by-3 kayit gerekli; otomatik boyut tahmini yapilmadi.');
    Fs=1/dt;assert(Fs/2>25000,'5-25 kHz incelemesi icin ornekleme yetersiz.');
    fprintf('  Ortalama zaman adimindan Fs=%.12g Hz; cevrim basina %.12g ornek.\n',Fs,Fs/50);
    samplingRows(end+1,:)={labels{s},numel(t),t(1),t(end),dt*1e6,jitter,Fs}; %#ok<AGROW>
    for w=1:3
        N=round(duration/dt);first=round((starts(w)-t(1))/dt)+1;
        idx=first+(0:N-1);
        assert(first>=1&&idx(end)<=numel(t)&& ...
            abs(t(first)-starts(w))<max(1e-9,dt*1e-5), 'Analiz penceresi kayitla eslesmiyor.');
        y=double(raw.Data(idx,:));
        assert(all(isfinite(y(:))),'Analiz penceresinde gecersiz deger var.');
        r=calculate(y,Fs);
        spectra{s,w}=r.harmonicRMS;
        cycles{s,w}=r.cycleFundamentalRMS;
        % Plot preview only: roughly one cycle, at most 2000 samples.
        % No decimation/filtering is used in the FFT calculations.
        nc=round(Fs/50);viewIdx=(1:ceil(nc/2000):nc)'+floor(N/2);
        waves{s,w}=struct('time_s',t(first)+(viewIdx-1)*dt,'values',y(viewIdx,:));
        for ph=1:3
            IL=NaN;if s==3,IL=IL_A(ph);end
            TDD=NaN;if isfinite(IL),TDD=100*r.harmonic2to50_RMS(ph)/IL;end
            cf=r.cycleFundamentalRMS(:,ph);mu=mean(cf);
            rangePct=100*(max(cf)-min(cf))/max(mu,eps);
            changePct=100*(cf(end)-cf(1))/max(mu,eps);
            rows(end+1,:)={conditions{w},labels{s},phases{ph},units{s}, ...
                starts(w),starts(w)+duration,r.harmonicRMS(1,ph), ...
                r.harmonic2to40_RMS(ph),r.harmonic2to50_RMS(ph), ...
                r.THD2to40_percent(ph),r.THD2to50_percent(ph), ...
                r.band5to25kHz_RMS(ph),rangePct,changePct, ...
                IL,TDD,r.DC(ph)}; %#ok<AGROW>
        end
        clear y r
    end
end
summary=cell2table(rows,'VariableNames',{'Condition','Signal','Phase','Unit', ...
    'Start_s','End_s','Fundamental50HzRMS','Harmonic2to40_RMS','Harmonic2to50_RMS', ...
    'THD2to40_percent','THD2to50_percent','Band5to25kHz_RMS', ...
    'CycleFundamentalRange_percent','CycleFirstLastChange_percent', ...
    'PCC_MaxDemandBase_A','PCC_TDD2to50_percent','DCcomponent'});
sampling=cell2table(samplingRows,'VariableNames',{'Signal','Samples','Start_s','End_s', ...
    'SampleInterval_us','MaxTimingJitter_s','SamplingFrequency_Hz'});
scope=['Two irradiance power levels, three 200 ms windows during a 2.3 s cold start. ' ...
    'Type4 may still be settling. Harmonics are exact 50 Hz integer bins to order 50; ' ...
    'no harmonic subgroup, frequency tracking, interharmonic or full IEEE/IEC compliance claim. ' ...
    'Net PCC current includes PV, wind and local load. Inverter-side current is before the LCL; ' ...
    'it is not PV grid-side current at an IEEE 1547 reference point. ' ...
    'Cycle fundamental ranges screen variation; no automatic stationarity acceptance. ' ...
    'TDD is NaN without independently justified maximum-demand current. ' ...
    '5-25 kHz band is separate from THD2to50. No damping stability conclusion from THD alone.'];
result=struct('revision','SPAN_TIMING_FIX_2','sourceFile',rawFile,'sourceCfg',info.cfg,'summary',summary, ...
    'sampling',sampling,'harmonicOrders',(1:50)', ...
    'harmonicRMS',{spectra},'cycleFundamentalRMS',{cycles}, ...
    'signalLabels',{labels},'conditions',{conditions},'wavePreviews',{waves}, ...
    'PCC_MaxDemandBase_A',IL_A,'calculatorSelfCheck',selfCheck, ...
    'matrixWarningText',contains(lower(info.transcript),'close to singular')|| ...
    contains(lower(info.transcript),'singular matrix'), ...
    'sampleTimeWarningText',contains(lower(info.transcript),'inconsistent sample times'), ...
    'simulationStarted',false,'scope',scope);
stamp=char(datetime('now','Format','yyyyMMdd_HHmmss_SSS'));
prefix=fullfile(dest,['PCC_evirici_harmonik_' stamp]);
result.summaryFile=[prefix '.mat'];save(result.summaryFile,'result');
writetable(summary,[prefix '_fazlar.csv']);writetable(sampling,[prefix '_ornekleme.csv']);
for w=1:3
    % Figures are exported and closed; the large output is never duplicated/saved.
    fig=figure('Visible','off','Color','w','Position',[80 80 1200 850]);
    figCleanup=onCleanup(@()close(fig));
    for s=1:3
        subplot(3,2,2*s-1);v=waves{s,w};
        plot(1000*(v.time_s-v.time_s(1)),v.values,'LineWidth',.7);grid on;
        xlabel('Bir cevrim icinde zaman [ms]');ylabel(units{s});
        title([labels{s} ' / ' conditions{w}]);legend(phases,'Location','best');hideToolbar;
        subplot(3,2,2*s);H=spectra{s,w};
        bar(2:50,100*H(2:50,:)./max(H(1,:),eps),'grouped');grid on;
        xlabel('Harmonik sirasi');ylabel('Faz temel bilesenine oran [%]');
        title(sprintf('%.1f-%.1f s / nominal 50 Hz binleri',starts(w),starts(w)+duration));
        hideToolbar;
    end
    exportgraphics(fig,[prefix '_' conditions{w} '.png'],'Resolution',140);
    clear figCleanup
end
fprintf('\n--- ORNEKLEME ---\n');disp(sampling);
fprintf('\n--- PCC VE EVIRICI HARMONIKLERI ---\n');
disp(summary(:,{'Condition','Signal','Phase','Fundamental50HzRMS', ...
    'THD2to40_percent','THD2to50_percent','Band5to25kHz_RMS', ...
    'CycleFundamentalRange_percent','PCC_TDD2to50_percent'}));
fprintf('Hesap kontrolu: THD %.8f %% (beklenen %.8f %%).\n', ...
    selfCheck.measuredTHD_percent,selfCheck.expectedTHD_percent);
if all(isnan(IL_A))
    fprintf('TDD hesaplanmadi: PCC maksimum talep akimi tabani henuz tanimli degil.\n');
end
fprintf('Matris uyari metni: %d; ornekleme uyari metni: %d\n', ...
    result.matrixWarningText,result.sampleTimeWarningText);
fprintf('Kucuk sonuc dosyasi: %s\nGrafikler: %s_Once/Dusuk/Donus.png\n',result.summaryFile,prefix);
fprintf('Model acilmadi/degismedi; yeni simulasyon YOK.\n');
fprintf('Bu kisa kosu Type4 kararli durum veya tam IEEE uygunluk dogrulamasi degildir.\n');
end

function r=calculate(y,Fs)
N=size(y,1);df=Fs/N;cycles=N/Fs*50;nc=round(Fs/50);
% This tolerance only covers floating-point timing estimates. It does not
% accept a genuinely fractional sample-per-cycle acquisition or truncate data.
cycleSampleTolerance=max(1e-6,1e-8*nc);
assert(mod(N,2)==0&&N==10*nc&&abs(cycles-10)<1e-6&& ...
    abs(nc-Fs/50)<=cycleSampleTolerance, ...
    ['FFT cevrim uyumsuzlugu: Fs=%.15g Hz, N=%d, cevrim=%.15g, ' ...
    'cevrim basina ornek=%.15g. Yeni simulasyon baslatmayin.'],Fs,N,cycles,Fs/50);
F=fft(y,[],1);spec=abs(F(1:N/2+1,:))/N;
spec(2:end-1,:)=sqrt(2)*spec(2:end-1,:);
hi=1+round((1:50)*50/df);H=spec(hi,:);
freq=(0:N/2)'*df;band=freq>=5000-1e-5&freq<=25000+1e-5;
H40=sqrt(sum(H(2:40,:).^2,1));H50=sqrt(sum(H(2:50,:).^2,1));
yc=reshape(y,nc,10,size(y,2));fc=fft(yc,[],1);
cf=reshape(sqrt(2)*abs(fc(2,:,:))/nc,10,size(y,2));
r=struct('harmonicRMS',H,'harmonic2to40_RMS',H40,'harmonic2to50_RMS',H50, ...
    'THD2to40_percent',100*H40./max(H(1,:),eps), ...
    'THD2to50_percent',100*H50./max(H(1,:),eps), ...
    'band5to25kHz_RMS',sqrt(sum(spec(band,:).^2,1)), ...
    'cycleFundamentalRMS',cf,'DC',mean(y,1));
end

function check=calculatorCheck
Fs=100000;t=(0:19999)'/Fs;
y=1.2+sqrt(2)*(100*sin(2*pi*50*t)+5*sin(2*pi*150*t)+ ...
    2*sin(2*pi*250*t)+3*sin(2*pi*10000*t));
r=calculate(y,Fs);expected=sqrt(5^2+2^2);
rTiming=calculate(y,Fs*(1+1e-9));
assert(abs(r.harmonicRMS(1)-100)<1e-8&&abs(r.harmonicRMS(3)-5)<1e-8&& ...
    abs(r.harmonicRMS(5)-2)<1e-8&&abs(r.THD2to50_percent-expected)<1e-8&& ...
    abs(r.band5to25kHz_RMS-3)<1e-8&&abs(r.DC-1.2)<1e-8&& ...
    abs(rTiming.THD2to50_percent-expected)<1e-8, ...
    'Harmonik hesaplama birim kontrolu gecmedi.');
check=struct('expectedTHD_percent',expected,'measuredTHD_percent',r.THD2to50_percent, ...
    'expectedSwitchingBandRMS',3,'measuredSwitchingBandRMS',r.band5to25kHz_RMS,'passed',true);
end

function hideToolbar
ax=gca;ax.Toolbar.Visible='off';
end
