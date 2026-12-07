function ornek=pq_ornek_kos_accel(olay,secim)
% PQ_ORNEK_KOS Veri seti icin tek ornek: soguk baslangic + oturma + olay penceresi.
%   ornek=pq_ornek_kos(olay)
%   ornek=pq_ornek_kos(olay,struct('oturma_s',5,'olcer',true))
% olay: alanlari olay penceresi zamaniyla (0 = pencere baslangici) verilir:
%   .sure_s        pencere uzunlugu
%   .isinim        [t W/m2] Nx2 (yoksa 1000 sabit)
%   .ruzgar        [t m/s]  Nx2 (yoksa 11 sabit)
%   .yuk           [t P Q]  Nx3 (yoksa model varsayilani)
%   .sebeke        [t pu]   Nx2 25 kV kaynak genligi (yoksa 1)
% Neden kaydedilmis calisma noktasi (SaveOperatingPoint) kullanilmiyor:
% R2025b PV Array blogunun Simscape ic durumlari calisma noktasina girmiyor;
% yeniden baslatmada PV akimi %5 dusuk kaliyor ve isinim girisine tepki
% vermiyor (03.11.2026 testi). Bu yuzden her ornek t=0'dan baslar; PV/DC 1 s,
% Type4 ruzgar ~5 s'de olay sinyaline gore ihmal edilebilir duzeye oturur.
if nargin<2,secim=struct;end
cfg=struct('oturma_s',5,'olcer',true,'olcerSecim',struct,'kayitlar', ...
    {{'V_sag','pq_IPCC','pq_Iinv','pq_Vdc_control','pq_dc_Ipv_raw'}});
for k=fieldnames(secim)'
    assert(isfield(cfg,k{1}),'Bilinmeyen secenek: %s',k{1});cfg.(k{1})=secim.(k{1});
end
mdl='grid_pq_master';if ~bdIsLoaded(mdl),load_system(mdl);end
Ts=cfg.oturma_s;T=Ts+olay.sure_s;
ts=@(m,v0) zamanSerisi(olay,m,v0,Ts,T);
in=Simulink.SimulationInput(mdl);
in=in.setVariable('pv_irradiance',ts('isinim',1000),'Workspace',mdl);
in=in.setVariable('pq_hybrid_wind_profile',ts('ruzgar',11),'Workspace',mdl);
if isfield(olay,'yuk')
    in=in.setVariable('pq_yuk_profili',ts('yuk',[]),'Workspace',mdl);
end
if isfield(olay,'sebeke')
    s=olay.sebeke;src=[mdl '/Three-Phase' newline 'Programmable' newline 'Voltage Source'];
    tt=[0;Ts+s(:,1)];aa=[1;s(:,2)];
    in=in.setBlockParameter(src,'VariationEntity','Amplitude');
    in=in.setBlockParameter(src,'VariationType','Table of time-amplitude pairs');
    in=in.setBlockParameter(src,'TimeValues',mat2str(tt'));
    in=in.setBlockParameter(src,'Amplitudes',mat2str(aa'));
    in=in.setBlockParameter(src,'Timing',mat2str([0 T+1]));
end
in=in.setModelParameter('StartTime','0','StopTime',num2str(T,17),'ReturnWorkspaceOutputs','on');
in=in.setModelParameter('SimulationMode','accelerator');
% BITIRME_DMR_TEMIZLIK
Simulink.sdi.clear;
sure=tic;tr=evalc('out=sim(in);');
ornek=struct('olay',olay,'cfg',cfg,'sure_duvar_s',toc(sure), ...
    'uyari',numel(regexpi(tr,'warning')),'kayit',struct);
for k=1:numel(cfg.kayitlar)
    r=out.get(cfg.kayitlar{k});if isa(r,'Simulink.SimulationData.Signal'),r=r.Values;end
    t=double(r.Time(:));x=squeeze(double(r.Data));if size(x,1)~=numel(t),x=x.';end
    ix=t>=Ts;t=t(ix)-Ts;x=x(ix,:);
    if cfg.olcer && size(x,2)==3 && numel(t)>100
        olcerAyar = cfg.olcerSecim;

switch cfg.kayitlar{k}
    case 'pq_IPCC'
        olcerAyar.nominalTepe = 237.70;  % A tepe, gecici pilot olcegi
    case 'pq_Iinv'
        olcerAyar.nominalTepe = 200.00;  % A tepe
end

[t,x,olcerBilgi] = pq_olcum_modeli(t,x,olcerAyar);
ornek.olcerAyar.(cfg.kayitlar{k}) = olcerBilgi;
    end
    ornek.kayit.(cfg.kayitlar{k})=struct('t',t,'x',x);
end
end

function s=zamanSerisi(olay,alan,v0,Ts,T)
if isfield(olay,alan)
    d=olay.(alan);t=[0;Ts+d(:,1)];v=[d(1,2:end);d(:,2:end)];
else
    t=[0;T+1];v=[v0;v0];
end
if t(end)<T+1,t(end+1)=T+1;v(end+1,:)=v(end,:);end
s=timeseries(v,t);
end
