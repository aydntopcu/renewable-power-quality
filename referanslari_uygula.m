function pq_ref = referanslari_uygula
% SADECE kendi grid_pq_model.slx dosyaniz icin parametre revizyonu.
% Once modeli Ctrl+S ile kaydedin. Bu dosya modelle ayni klasorde olmali.
% Baglanti/Scope degistirmez. Otomatik yedek alir. Simulasyon yapmaz.
% Kaynaklar ve TASARIM VARSAYIMLARI: kaynak_parametre_eslestirmesi.md.
% MATLAB'de derleme/sayisal fiziksel dogrulama ayrica gereklidir.
folder = fileparts(mfilename('fullpath')); mdl = 'grid_pq_model';
f = fullfile(folder,[mdl '.slx']); assert(isfile(f),'grid_pq_model.slx bu dosyayla ayni klasorde olmali.');
if ~bdIsLoaded(mdl), load_system(f); end
assert(strcmp(get_param(mdl,'FileName'),f),'Acik model farkli klasorde; bu dosyayi kendi modelinizin klasorune koyun.');
assert(strcmp(get_param(mdl,'Dirty'),'off'),'Once modeli Ctrl+S ile kaydedin.');
assert(getSimulinkBlockHandle([mdl '/Wind Turbine'])~=-1,'Wind Turbine baglantisi bulunamadi.');
assert(getSimulinkBlockHandle([mdl '/Fcn'])==-1,'Eski Fcn hala var; bu dosya yeni Wind Turbine baglantisini varsayar.');

%% 1 - PV: belgelenmis hazir modul + acik dizi tasarimi
% Modul degerleri MathWorks PV Array User-defined varsayilanlaridir.
% Villalva makalesinden alinmis modul/datasheet iddiasi yoktur.
VLL=400; fgrid=50; omega=2*pi*fgrid; Ns=30; Np=13;
Vm=29; Im=7.35; Voc=36.3;
pv=[mdl '/PV Array'];
assert(abs(str2double(get_param(pv,'Vm'))-Vm)<1e-9 && ...
    abs(str2double(get_param(pv,'Im'))-Im)<1e-9 && ...
    abs(str2double(get_param(pv,'Voc'))-Voc)<1e-9, ...
    'PV modul degerleri degismis; varsayilan modul icin hazirlanan tasarimi uygulamayin.');
Pnom=Ns*Np*Vm*Im; VdcTarget=Ns*Vm; VdcDesignMax=Ns*Voc;
Zbase=VLL^2/Pnom; Lbase=Zbase/omega;
Ipeak=sqrt(2)*Pnom/(sqrt(3)*VLL);
m=sqrt(2)*2*VLL/(sqrt(3)*VdcTarget);

%% 2 - Benchmark turevi trafo / hat; CIGRE birebir kopyasi degildir
% pandapower v3.2.1 cigre_networks.py, create_cigre_network_lv:
% R0-R1 trafo Sn=.5 MVA, 20/.4 kV, vkr=1%, vk=4.123106%.
% Mevcut 25 kV tarafina pu korunarak uyarlanir; Yg/Yg korunur.
Sn=500e3; Vhv=25e3; Rpu=0.01;
Xpu=sqrt((4.123106/100)^2-Rpu^2);
Zlv=VLL^2/Sn; Zhv=Vhv^2/Sn;
R1=Rpu*Zlv/2; Lt1=Xpu*Zlv/(2*omega);
R2=Rpu*Zhv/2; Lt2=Xpu*Zhv/(2*omega);
% MathWorks trafo varsayilani 500 pu, SI'ya Winding1 tabaninda donusum.
Rm=500*Zlv; Lm=500*Zlv/omega;
% create_cigre_network_mv: Line12-13, OHL, 4.89 km,
% r=.510 ohm/km, x=.366 ohm/km (20 kV). Yalnizca seri RL.
scale=(Vhv/20e3)^2;
Rline=.510*4.89*scale; Lline=.366*4.89*scale/omega;
Lgrid=Lt1+Lt2*(VLL/Vhv)^2+Lline*(VLL/Vhv)^2;

%% 3 - LCL: acik tasarim kriterleri, trafo/hat dahil
% Literatur: Liserre 2005; Ben Said-Romdhane 2017; Energies 2019 12,2637.
% Kriterler bizim secimimizdir: fsw=10 kHz, Qc/Pnom=.05,
% tepe-tepe akim dalgalanmasi=.20*Ipeak, toplam L=.098 pu.
fsw=10000; Cf=.05*Pnom/(omega*VLL^2);
L1=VdcDesignMax/(6*.20*Ipeak*fsw);
L2=.098*Lbase-Lgrid-L1;
assert(L2>0,'LCL kriterleri uyumsuz: L2 pozitif degil.');
frIdeal=sqrt((L1+L2)/(L1*L2*Cf))/(2*pi);
frGrid=sqrt((L1+L2+Lgrid)/(L1*(L2+Lgrid)*Cf))/(2*pi);
assert(all([frIdeal frGrid]>10*fgrid) && all([frIdeal frGrid]<fsw/2), ...
    'Rezonans tasarim araligi saglanmadi.');
Rd=1/(3*2*pi*frGrid*Cf);
Xc=1/(omega*Cf);
% Series RLC Load'in P/Q maskesinden tam seri R-C esdegeri.
Pfilter=VLL^2*Rd/(Rd^2+Xc^2); Qfilter=VLL^2*Xc/(Rd^2+Xc^2);

%% 4 - DC kapasitor: enerji bilançosundan tasarim varsayimi
% C >= 2*DeltaP*DeltaT/(V0^2-Vmin^2).
% DeltaP=.1*Pnom, DeltaT=2 ms, izin verilen dusus=%2: secilen kriterler.
% 2 ms gercek olculmus kontrol tepki suresi degildir; kontrol dogrulanmadi.
dP=.1*Pnom; dT=.002; Vmin=.98*VdcTarget;
Cmin=2*dP*dT/(VdcTarget^2-Vmin^2); Cdc=ceil(Cmin/100e-6)*100e-6;

%% 5 - Makine, turbin ve birim donusumleri
machine=sprintf('%s/Asynchronous Machine\nSI Units',mdl);
assert(strcmp(get_param(machine,'MechanicalLoad'),'Torque Tm'),'Makine Torque Tm girisini kullanmali.');
assert(strcmp(get_param(machine,'NominalParameters'),'[1.845e4 400 50]') || ...
    isequal(str2num(get_param(machine,'NominalParameters')),[18450 400 50]), ...
    'Makine nominal degerleri degismis; tabanlari tekrar hesaplamak gerekir.'); %#ok<ST2NM>
wt=[mdl '/Wind Turbine']; wp=get_param(wt,'PortHandles');
speedBlock=input_source(wp.Inport(1));
mp=get_param(machine,'PortHandles'); torqueBlock=input_source(mp.Inport(1));
assert(strcmp(get_param(speedBlock,'BlockType'),'Gain') && strcmp(get_param(torqueBlock,'BlockType'),'Gain'), ...
    'Hiz ve tork donusum Gain bloklari bekleniyor.');
mech=str2num(get_param(machine,'Mechanical')); %#ok<ST2NM>
assert(numel(mech)==3 && mech(3)==2,'Makinenin kutup cifti sayisi 2 olmali.');
wSync=omega/2; % Makinenin 2 kutup cifti; 50 Hz senkron mekanik hiz.

%% 6 - Uygulama listesi; tum parametreler ONCE okunur
s={};
s=add(s,[mdl '/PV Array'],'Nser',Ns,'PV-dizi-tasarimi');
s=add(s,[mdl '/PV Array'],'Npar',Np,'PV-dizi-tasarimi');
pwm=sprintf('%s/PWM Generator\n(2-Level)',mdl);
s=add(s,pwm,'Fc',fsw,'LCL-tasarim-secimi');
s=add(s,pwm,'m',m,'SPWM-temel-bilesen-denklemi');
s=add(s,pwm,'Freq',fgrid,'senaryo-50Hz');
s=add(s,pwm,'Ts','1/256000','sayisal-cozum-secimi');
s=add(s,[mdl '/powergui'],'SampleTime','1/256000','sayisal-cozum-secimi');
s=add(s,[mdl '/powergui'],'frequency',fgrid,'senaryo-50Hz');
s=add(s,[mdl '/powergui'],'fundamental',fgrid,'senaryo-50Hz');
s=add(s,mdl,'FixedStep','1/256000','sayisal-cozum-secimi');
s=add(s,mdl,'EnableMultiTasking','off','tek-gorevli-simulasyon');
s=add(s,mdl,'StopTime','0.6','kontrol-deneyi-secimi');
s=add(s,sprintf('%s/Three-Phase\nSeries RLC Branch1',mdl),'Inductance',L1,'LCL-tasarimi');
s=add(s,sprintf('%s/Three-Phase\nSeries RLC Branch2',mdl),'Inductance',L2,'LCL-tasarimi');
cfb=sprintf('%s/Three-Phase\nSeries RLC Load',mdl);
s=load_settings(s,cfb,VLL,Pfilter,0,Qfilter,'seri-RC-denklemi');
s=add(s,[mdl '/Series RLC Branch 3'],'Capacitance',Cdc,'DC-enerji-kriteri');
tr=sprintf('%s/Three-Phase\nTransformer\n(Two Windings)',mdl);
assert(strcmp(get_param(tr,'UNITS'),'SI'),'Trafo SI biriminde olmali.');
s=add(s,tr,'NominalPower',[Sn fgrid],'CIGRE-LV-R0R1-uyarlama');
s=add(s,tr,'Winding1',[VLL R1 Lt1],'CIGRE-LV-R0R1-uyarlama');
s=add(s,tr,'Winding2',[Vhv R2 Lt2],'CIGRE-LV-R0R1-uyarlama');
s=add(s,tr,'Rm',Rm,'MathWorks-500pu-varsayilan');
s=add(s,tr,'Lm',Lm,'MathWorks-500pu-varsayilan');
line=sprintf('%s/Three-Phase\nSeries RLC Branch',mdl);
s=add(s,line,'Resistance',Rline,'CIGRE-MV-Line12-13-uyarlama');
s=add(s,line,'Inductance',Lline,'CIGRE-MV-Line12-13-uyarlama');
% Gercek benchmark P/Q noktalarinin mevcut constant-Z bloklara uyarlanmasi.
% Sabit MV: residential R3 .285 MVA, pf=.97.
s=load_settings(s,sprintf('%s/Three-Phase\nParallel RLC Load',mdl), ...
    Vhv,285e3*.97,285e3*sqrt(1-.97^2),0,'CIGRE-MV-R3-PQ-uyarlama');
% Anahtarlanan MV: commercial/industrial CI7 .09 MVA, pf=.85.
s=load_settings(s,sprintf('%s/Three-Phase\nParallel RLC Load1',mdl), ...
    Vhv,90e3*.85,90e3*sqrt(1-.85^2),0,'CIGRE-MV-CI7-PQ-uyarlama');
% LV: commercial C20; uygulamadaki P/Q degerleri.
s=load_settings(s,sprintf('%s/Three-Phase\nSeries RLC Load1',mdl), ...
    VLL,7200,3487.119,0,'CIGRE-LV-C20-PQ-uyarlama');
s=add(s,[mdl '/Three-Phase Breaker'],'InitialState','open','kontrol-yuku-devre-disi');
s=add(s,[mdl '/Three-Phase Breaker'],'SwitchTimes','[2 3]','kontrol-yuku-devre-disi');
s=add(s,speedBlock,'Gain',1/wSync,'rad-s-pu-donusumu');
s=add(s,torqueBlock,'Gain',18450/wSync,'pu-Nm-donusumu');
s=add(s,wt,'Pnom',.9*18450,'turbin-makine-boyutlandirma-secimi');
s=add(s,wt,'Pelec_base',18450,'makine-taban-gucu');
s=add(s,wt,'wind_base',12,'MathWorks-turbin-varsayilani');
s=add(s,wt,'P_wind_base',.73,'MathWorks-turbin-varsayilani');
s=add(s,wt,'speed_nom',1.2,'MathWorks-turbin-varsayilani');
old=cell(size(s,1),1);
for k=1:size(s,1), old{k}=get_param(s{k,1},s{k,2}); end
stamp=char(datetime('now','Format','yyyyMMdd_HHmmss_SSS'));
yedek=fullfile(folder,'model_yedekleri'); if ~isfolder(yedek), mkdir(yedek); end
backup=fullfile(yedek,[mdl '_' stamp '.slx']); copyfile(f,backup);
try
    for k=1:size(s,1), set_param(s{k,1},s{k,2},s{k,3}); end
    save_system(mdl);
catch err
    for k=size(s,1):-1:1
        try, set_param(s{k,1},s{k,2},old{k}); catch, end
    end
    warning('PQ:ApplyFailed','Uygulama tamamlanmadi; yedek: %s. Modeli kaydetmeden once kontrol edin.',backup);
    rethrow(err);
end
pq_ref=struct('created',datetime('now'),'modelFile',f,'backupFile',backup, ...
    'settings',{s},'oldValues',{old},'physicalModelValidated',false, ...
    'referenceDocument','kaynak_parametre_eslestirmesi.md');
pq_ref.design=struct('Pnom_W',Pnom,'VdcTarget_V',VdcTarget,'VdcDesignMax_V',VdcDesignMax, ...
    'Cf_F',Cf,'L1_H',L1,'L2_H',L2,'Lgrid_H',Lgrid,'Rd_ohm',Rd, ...
    'frIdeal_Hz',frIdeal,'frGrid_Hz',frGrid,'totalInductance_pu',(L1+L2+Lgrid)/Lbase, ...
    'Cmin_F',Cmin,'Cdc_F',Cdc,'DeltaP_W',dP,'DeltaT_s',dT,'Vmin_V',Vmin);
save(fullfile(folder,'kaynak_parametreleri.mat'),'pq_ref','-v7');
% GUI'den Run icin de ayni sabit kontrol girdileri; hicbir eski sonuc yuklenmez.
t=[0;.6]; assignin('base','pv_irradiance',timeseries(1000*ones(2,1),t));
assignin('base','wind_speed',timeseries(12*ones(2,1),t));
fprintf('\nKendi modelinizde parametre revizyonu kaydedildi. Yedek: %s\n',backup);
fprintf('PV: %.2f kW, hedef DC %.1f V; Voc tasarim noktasi %.1f V\n',Pnom/1000,VdcTarget,VdcDesignMax);
fprintf('L1 %.4f mH; L2 %.4f mH; Cf %.2f uF; Rd %.4f ohm\n',1e3*L1,1e3*L2,1e6*Cf,Rd);
fprintf('Rezonans ideal / trafo-hat dahil: %.1f / %.1f Hz; toplam L %.4f pu\n',frIdeal,frGrid,(L1+L2+Lgrid)/Lbase);
fprintf('DC kapasitor %.1f uF. Bu bir parametre tasarimidir; fiziksel dogrulama sonucu degildir.\n',Cdc*1e6);
fprintf('Siradaki komut: proje_analizi\n');
end

function b=input_source(port)
ln=get_param(port,'Line'); assert(ln~=-1,'Beklenen giris baglantisi yok.');
b=get_param(get_param(ln,'SrcPortHandle'),'Parent');
end
function s=add(s,b,p,v,ref)
if isnumeric(v), v=mat2str(v,17); end
s(end+1,:)={b,p,v,ref};
end
function s=load_settings(s,b,V,P,QL,QC,ref)
s=add(s,b,'NominalVoltage',V,ref); s=add(s,b,'NominalFrequency',50,ref);
s=add(s,b,'ActivePower',P,ref); s=add(s,b,'InductivePower',QL,ref);
s=add(s,b,'CapacitivePower',QC,ref);
end
