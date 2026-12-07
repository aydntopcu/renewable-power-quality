function bitirme_264_detektor_analizi
% Applies the existing detector unchanged to all canonical 264 recordings.
% Scenario metadata != detected electrical disturbance. No model training.
[ad,yol]=uigetfile('*.csv','kayit_envanteri_264.csv dosyasini secin');
if isequal(ad,0),return;end
envanterYolu=fullfile(yol,ad);
T=readtable(envanterYolu,'Delimiter',',','TextType','string', ...
    'VariableNamingRule','preserve');
assert(all(ismember({'dosyaAdi','tamYol','kaynakKlasor'},T.Properties.VariableNames)), ...
    'Yanlis envanter.');
N=height(T);
assert(N==264 && numel(unique(T.dosyaAdi))==N && numel(unique(T.tamYol))==N, ...
    '264 benzersiz kayit bekleniyor.');
assert(all(isfile(T.tamYol)),'Kayit dosyalarindan biri eksik.');
[ad,yol]=uigetfile('*.m','Mevcut pq_olay_detektoru.m dosyasini secin');
if isequal(ad,0),return;end
detektorKaynak=fullfile(yol,ad);
icerik=fileread(detektorKaynak);
assert(contains(icerik,'function result=pq_olay_detektoru(t,V,options)'), ...
    'Beklenen dedektor fonksiyonu secilmedi.');
cikti=tempname(fileparts(envanterYolu));mkdir(cikti);
detektorKopya=fullfile(cikti,'pq_olay_detektoru.m');
copyfile(detektorKaynak,detektorKopya);
% Self-test writes into this named folder beside the detector. Use a NEW copy.
mkdir(fullfile(cikti,'teslim_kontrolu'));
eskiPath=path;temizle=onCleanup(@() path(eskiPath)); %#ok<NASGU>
clear pq_olay_detektoru
addpath(cikti,'-begin');
% The current directory has precedence over path; run from the new output directory.
eskiKlasor=pwd;geriDon=onCleanup(@() cd(eskiKlasor)); %#ok<NASGU>
cd(cikti);
assert(strcmpi(which('pq_olay_detektoru'),detektorKopya),'Baska dedektor secili.');
assert(strcmp(fileread(detektorKopya),icerik),'Dedektor kopyasi farkli.');
birim=pq_olay_detektoru('test');
assert(birim.allPassed,'Dedektorun mevcut sentetik testleri gecmedi.');
fprintf('\nMevcut 4 sentetik test gecti. 264 kayit analizi basliyor.\n');
options=struct('NominalLineLine_V',400,'Frequency_Hz',50, ...
    'AnalysisStart_s',-inf,'SagThreshold_pu',0.90,'SwellThreshold_pu',1.10, ...
    'Hysteresis_pu',0.02,'TransientEnabled',true, ...
    'TransientThreshold_peak_pu',0.05,'TransientDeadTime_s',0.025);
family=strings(N,1);stored_label=strings(N,1);group_id=strings(N,1);
sag_count=zeros(N,1);swell_count=zeros(N,1);candidate_count=zeros(N,1);
candidate_near_rms_edge_count=zeros(N,1);candidate_away_from_rms_edge_count=zeros(N,1);
rms_updates=zeros(N,1);updates_any_phase_below_090=zeros(N,1);
updates_any_phase_above_110=zeros(N,1);
minimum=zeros(N,3);maximum=zeros(N,3);
warning_count=nan(N,1);
for k=1:N
    try
        fields=whos('-file',char(T.tamYol(k)));available={fields.name};
        requested={'sonuc','olay','ayar','kosul'};
        requested=requested(ismember(requested,available));
        S=load(char(T.tamYol(k)),requested{:});
        assert(isfield(S,'sonuc') && isfield(S,'olay') && isfield(S,'ayar'),'Kayit ustverisi eksik.');
        v=double(S.sonuc.kayit.V_sag.x);
        t=double(S.sonuc.kayit.V_sag.t(:));
        assert(isequal(size(v),[128000 3]) && numel(t)==128000 && ...
            isreal(v) && all(isfinite(v(:))) && all(isfinite(t)) && ...
            all(diff(t)>0) && max(abs(diff(t)-1/12800))<1e-8, ...
            'Beklenen 10 s /12.8 kHz gerilim kaydi farkli.');
        r=pq_olay_detektoru(t,v,options);
        [~,aile]=fileparts(char(T.kaynakKlasor(k)));family(k)=string(aile);
        if isfield(S,'kosul'),stored_label(k)=string(S.kosul);
        else,stored_label(k)=string(S.olay.ad);end
        group_id(k)="meter_seed_"+string(S.ayar.olcerSecim.tohum);
        sag_count(k)=height(r.sag);swell_count(k)=height(r.swell);
        candidate_count(k)=height(r.transientCandidates);
        candidate_near_rms_edge_count(k)=nnz(r.transientCandidates.NearRMSEdge);
        candidate_away_from_rms_edge_count(k)=nnz(~r.transientCandidates.NearRMSEdge);
        rms_updates(k)=numel(r.rmsTime_s);
        updates_any_phase_below_090(k)=nnz(any(r.voltage_pu<0.90,2));
        updates_any_phase_above_110(k)=nnz(any(r.voltage_pu>1.10,2));
        minimum(k,:)=min(r.voltage_pu,[],1);maximum(k,:)=max(r.voltage_pu,[],1);
        if isfield(S.sonuc,'uyari') && isnumeric(S.sonuc.uyari) && ...
                isscalar(S.sonuc.uyari) && isfinite(S.sonuc.uyari)
            warning_count(k)=double(S.sonuc.uyari);
        end
        if k==1
            allEvents=r.sag([],:);allCandidates=r.transientCandidates([],:);
            allEvents=addvars(allEvents,strings(0,1),strings(0,1),strings(0,1),strings(0,1), ...
                'Before',1,'NewVariableNames',{'file_name','family','stored_label','group_id'});
            allCandidates=addvars(allCandidates,strings(0,1),strings(0,1),strings(0,1),strings(0,1), ...
                'Before',1,'NewVariableNames',{'file_name','family','stored_label','group_id'});
            cfg=r.cfg;
        end
        ev=[r.sag;r.swell];nc=height(ev);
        ev=addvars(ev,repmat(T.dosyaAdi(k),nc,1),repmat(family(k),nc,1), ...
            repmat(stored_label(k),nc,1),repmat(group_id(k),nc,1), ...
            'Before',1,'NewVariableNames',{'file_name','family','stored_label','group_id'});
        allEvents=[allEvents;ev]; %#ok<AGROW>
        tr=r.transientCandidates;nc=height(tr);
        tr=addvars(tr,repmat(T.dosyaAdi(k),nc,1),repmat(family(k),nc,1), ...
            repmat(stored_label(k),nc,1),repmat(group_id(k),nc,1), ...
            'Before',1,'NewVariableNames',{'file_name','family','stored_label','group_id'});
        allCandidates=[allCandidates;tr]; %#ok<AGROW>
    catch hata
        error('Dedektor analizi durdu | %d/%d | %s\n%s', ...
            k,N,char(T.dosyaAdi(k)),hata.message);
    end
    if mod(k,25)==0 || k==N
        fprintf('Dedektor: %d / %d\n',k,N);drawnow;
    end
end
summary=table(T.dosyaAdi,family,stored_label,group_id, ...
    sag_count,swell_count,candidate_count,candidate_near_rms_edge_count, ...
    candidate_away_from_rms_edge_count,rms_updates,updates_any_phase_below_090, ...
    updates_any_phase_above_110,warning_count, ...
    'VariableNames',{'file_name','family','stored_label','group_id', ...
    'sag_count','swell_count','candidate_count','candidate_near_rms_edge_count', ...
    'candidate_away_from_rms_edge_count','rms_updates','updates_any_phase_below_090', ...
    'updates_any_phase_above_110','warning_count'});
summary=[summary array2table(minimum,'VariableNames',{'v_a_min_pu','v_b_min_pu','v_c_min_pu'}) ...
    array2table(maximum,'VariableNames',{'v_a_max_pu','v_b_max_pu','v_c_max_pu'})];
writetable(summary,fullfile(cikti,'detector_record_summary_264.csv'));
writetable(allEvents,fullfile(cikti,'detector_rms_events.csv'));
writetable(allCandidates,fullfile(cikti,'detector_transient_candidates.csv'));
writetable(birim.tests,fullfile(cikti,'detector_self_tests.csv'));
save(fullfile(cikti,'detector_configuration.mat'),'cfg','options','detektorKaynak','envanterYolu');
copyfile([mfilename('fullpath') '.m'],fullfile(cikti,[mfilename '.m']));
fid=fopen(fullfile(cikti,'OKU.txt'),'w');assert(fid>=0,'Aciklama dosyasi yazilamadi.');
fprintf(fid,['Existing detector copied and applied without algorithm changes.\n' ...
    '264 retained 10-second voltage records; no new simulations or ML training.\n' ...
    'One nominal cycle integration RMS /half-cycle refresh; fixed nominal time grid.\n' ...
    'No IEC Class A or full standards conformity claim.\n' ...
    'Scenario stored_label is original metadata, NOT a detected disturbance label.\n' ...
    'Transient outputs are waveform-change candidates only; RMS edges can trigger them.\n' ...
    'NearRMSEdge=false does not establish a physical transient.\n' ...
    'Sag/swell start and end are detector RMS timestamps; durations are not exact imposed durations.\n' ...
    'Censoring flags must be retained. No classification accuracy inferred from scenario names.\n' ...
    'Below/above counts count RMS updates where ANY phase crosses a threshold, not samples or duration.\n']);
fclose(fid);
fprintf('\nTamamlandi: 264 kayit.\n');
fprintf('En az bir sag saptanan kayit: %d\n',nnz(sag_count>0));
fprintf('En az bir swell saptanan kayit: %d\n',nnz(swell_count>0));
fprintf('En az bir dalga bicimi degisim adayi olan kayit: %d\n',nnz(candidate_count>0));
fprintf('Toplam sag: %d | swell: %d | degisim adayi: %d\n', ...
    sum(sag_count),sum(swell_count),sum(candidate_count));
fprintf('Sonuclar: %s\n',cikti);
% Include only the newly generated outputs, never the source recordings.
liste=dir(cikti);liste=liste(~ismember({liste.name},{'.','..'}));
arsiv=[cikti '_detektor.zip'];zip(arsiv,{liste.name},cikti);
fprintf('Gonderilecek ZIP: %s\n',arsiv);
winopen(fileparts(arsiv));
end
