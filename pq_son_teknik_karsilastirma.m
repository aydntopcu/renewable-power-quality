function result = pq_son_teknik_karsilastirma(averageFile,switchingFile,switchingOut)
% Final-source average/switching fundamental and DC comparison.
% SLX yuklemez/degistirmez, simulasyon baslatmaz.
folder=fileparts(mfilename('fullpath'));
assert(nargin==3 && isa(switchingOut,'Simulink.SimulationOutput'), ...
 'Iki kaynak dosyasi ve bellekteki anahtarlamali out gerekli.');
files={char(averageFile);char(switchingFile)};
assert(all(cellfun(@isfile,files)),'Kaynak dosya bulunamadi.');
labels={'Ortalama','Anahtarlamali'};
signals={'V_sag','pq_Iinv','pq_IPCC'};
q=(.91:.01:2.28)'; T=.02; f=50;
result=struct;result.sourceFiles=files;result.time_s=q;
result.method=['Merkezlenmis 20 ms pencerede zaman integraliyle sabit 50 Hz ' ...
 'sinus/kosinus izdusu; 10 ms guncelleme. Temel bilesen genlik ve faz ' ...
 'karsilastirmasi; toplam RMS, THD veya IEC uygunluk hesabi degildir.'];
result.fundamental_RMS=zeros(numel(q),3,3,2);
result.sinCoefficient=zeros(numel(q),3,3,2);
result.cosCoefficient=zeros(numel(q),3,3,2);
result.dcMean_V=zeros(numel(q),2);result.cfg=cell(2,1);
for k=1:2
 path=files{k};
 assert(isfile(path),'Kayit bulunamadi: %s',path);
 fprintf('Kayit %d/2 okunuyor; simulasyon YOK.\n',k);
 if k==1
  s=load(path,'out','cfg','inputs','steady','transcript');
 else
  s=load(path,'cfg','inputs','steady','transcript');s.out=switchingOut;
 end
 assert(isfield(s.cfg,'filter')&&strcmp(s.cfg.filter.revision, ...
  'LCL2_REPORT_20261007_APPLIED_20261101'), 'Bu kayit yeni LCL filtresine ait degil.');
 assert(strcmp(s.cfg.mode,labels{k}), 'Kayit modu beklenenden farkli.');
 if k==2
  [tc,vc]=record(s.out.get('pq_Vdc_control'),1);
  for w=1:height(s.steady)
   ix=tc>=s.steady.Start_s(w)&tc<=s.steady.End_s(w);tw=tc(ix);
   assert(abs(trapz(tw,vc(ix))/(tw(end)-tw(1))-s.steady.MeanVdc_V(w))<1e-6, ...
    'Bellekteki out kaynak dosyasinin DC sonuclariyla uyusmuyor.');
  end
 end
 result.cfg{k}=s.cfg;result.inputs{k}=s.inputs;result.steady{k}=s.steady;
 result.warningTranscript{k}=s.transcript;
 [t,x]=record(s.out.get('pq_Vdc_control'),1);
 result.dcMean_V(:,k)=windowIntegral(t,x,q,T)/T;
 for j=1:3
  [t,x]=record(s.out.get(signals{j}),3);
  for phase=1:3
   a=2/T*windowIntegral(t,x(:,phase).*sin(2*pi*f*t),q,T);
   b=2/T*windowIntegral(t,x(:,phase).*cos(2*pi*f*t),q,T);
   result.sinCoefficient(:,phase,j,k)=a;
   result.cosCoefficient(:,phase,j,k)=b;
   result.fundamental_RMS(:,phase,j,k)=hypot(a,b)/sqrt(2);
  end
 end
 clear s t x
end
assert(isequal(result.inputs{1},result.inputs{2}), 'Iki kosunun girdileri farkli.');
assert(result.cfg{1}.controlStep_s==result.cfg{2}.controlStep_s&& ...
 result.cfg{1}.windStep_s==result.cfg{2}.windStep_s&& ...
 result.cfg{1}.filter.L1_H==result.cfg{2}.filter.L1_H&& ...
 result.cfg{1}.filter.L2_H==result.cfg{2}.filter.L2_H, ...
 'Iki kaydin kontrol/filtre ayarlari farkli.');

for field={'windGenerator','windMechanical','windTurbineH','timingRevision','controlStep_s','carrierPhase_deg'}
 key=field{1};assert(isequal(result.cfg{1}.(key),result.cfg{2}.(key)), ...
 'Kaynaklarda %s farkli; son-surum karsilastirmasi durduruldu.',key);
end
assert(isequal(result.cfg{1}.filter,result.cfg{2}.filter),'LCL kaynak kayitlari farkli.');
% Fazor vektoru farki, genlik ve faz etkilerini birlikte gosterir.
% Sinus referansli faz = atan2(kosinus katsayisi, sinus katsayisi).
rows=cell(9,8);n=0;
for j=1:3
 for phase=1:3
  n=n+1; a=result.sinCoefficient(:,phase,j,1);b=result.cosCoefficient(:,phase,j,1);
  c=result.sinCoefficient(:,phase,j,2);d=result.cosCoefficient(:,phase,j,2);
  ph=atan2(d,c)-atan2(b,a);ph=atan2(sin(ph),cos(ph))*180/pi;
  amp1=result.fundamental_RMS(:,phase,j,1);
  amp2=result.fundamental_RMS(:,phase,j,2);
  if j==1,signal='PCC gerilimi';unit='V';elseif j==2,signal='Evirici tarafi akimi';unit='A';else,signal='Net PCC akimi';unit='A';end
  rows(n,:)={signal,char('A'+phase-1),unit,min(amp1),max(amp1), ...
   max(abs(amp2-amp1)),max(abs(ph)),max(hypot(c-a,d-b)/sqrt(2))};
 end
end
result.summary=cell2table(rows,'VariableNames',{'Signal','Phase','Unit', ...
 'AverageModeMinFundamentalRMS','AverageModeMaxFundamentalRMS', ...
 'MaxAbsAmplitudeDifference','MaxAbsPhaseDifference_deg', ...
 'MaxFundamentalPhasorDifference_RMS'});
disp(result.summary);

fig=figure('Name','Son surum: DC gecis cevabi');
subplot(2,1,1);
plot(result.inputs{1}.time_s,result.inputs{1}.irradiance_W_m2);
grid on;xlim([.9 2.29]);ylabel('Isinim [W/m^2]');
title('Iki kosuda ayni isinim girdisi');
subplot(2,1,2);
plot(q,result.dcMean_V(:,1),'-',q,result.dcMean_V(:,2),'--');
hold on;yline(870,'k:','870 V','HandleVisibility','off');
grid on;xlim([.9 2.29]);xlabel('Zaman [s]');ylabel('Vdc: 20 ms ortalama [V]');
legend(labels,'Location','best');title('Son surum: DC gerilim gecisi');

figFund=figure('Name','Son surum: 50 Hz temel bilesen karsilastirmasi');
colors=lines(3);phases={'A','B','C'};
for j=1:3
 subplot(3,1,j);hold on;grid on;
 for phase=1:3
  plot(q,result.fundamental_RMS(:,phase,j,1),'-','Color',colors(phase,:), ...
   'DisplayName',[phases{phase} ' Ortalama']);
  plot(q,result.fundamental_RMS(:,phase,j,2),'--','Color',colors(phase,:), ...
   'DisplayName',[phases{phase} ' Anahtarlamali']);
 end
 xlim([.9 2.29]);
 if j==1,ylabel('PCC V1 RMS [V]');elseif j==2,ylabel('Evirici I1 RMS [A]');else,ylabel('Net PCC I1 RMS [A]');end
 title('50 Hz izdusu: 20 ms pencere / 10 ms guncelleme');
 legend('Location','best','NumColumns',2);
end
xlabel('Zaman [s]');

dest=fullfile(folder,'teslim_kontrolu');if ~isfolder(dest),mkdir(dest);end
base=fullfile(dest,['son_surum_teknik_karsilastirma_' ...
 char(datetime('now','Format','yyyyMMdd_HHmmss_SSS'))]);
result.summaryFile=[base '.mat'];
save([base '.mat'],'result');
writetable(result.summary,[base '_temel_ozet.csv']);
axs=findall(fig,'Type','axes');for ai=1:numel(axs),axs(ai).Toolbar.Visible='off';end
axs=findall(figFund,'Type','axes');for ai=1:numel(axs),axs(ai).Toolbar.Visible='off';end
savefig(fig,[base '_DC.fig']);exportgraphics(fig,[base '_DC.png'],'Resolution',200);
savefig(figFund,[base '_50Hz.fig']);exportgraphics(figFund,[base '_50Hz.png'],'Resolution',200);
fprintf('Kaydedildi:\n%s.mat\n%s_DC.png\n%s_50Hz.png\n',base,base,base);
fprintf('Bu 2.3 s test Type4 kararli durum veya tam harmonik dogrulamasi degildir.\n');
end

function y=windowIntegral(t,x,q,T)
assert(q(1)-T/2>=t(1)&&q(end)+T/2<=t(end), 'Pencere kayit disina tasiyor.');
c=cumtrapz(t,x);
y=interp1(t,c,q+T/2,'linear')-interp1(t,c,q-T/2,'linear');
assert(all(isfinite(y(:))), 'Gecersiz pencere hesabi.');
end
function [t,x]=record(raw,n)
if isa(raw,'Simulink.SimulationData.Signal'),raw=raw.Values;end
assert(isa(raw,'timeseries'),'Timeseries kaydi bekleniyor.');
t=double(raw.Time(:));x=squeeze(double(raw.Data));
if n==1,x=x(:);elseif size(x,1)~=numel(t),x=x.';end
assert(size(x,1)==numel(t)&&size(x,2)==n&&numel(t)>10&& ...
 all(diff(t)>0)&&all(isfinite(x(:))),'Kayit boyutu/zaman bilgisi gecersiz.');
ix=t>=.88 & t<=2.3;
t=t(ix);x=x(ix,:);
assert(t(1)<=.9 && t(end)>=2.29,'Kayit karsilastirma araligini kapsamiyor.');
end
