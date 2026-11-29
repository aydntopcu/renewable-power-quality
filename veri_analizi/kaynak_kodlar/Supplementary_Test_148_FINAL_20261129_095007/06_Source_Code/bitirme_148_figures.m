function bitirme_148_figures
% Read-only visualization of completed supplementary evaluation (R2024b).
base='C:\Users\ayzet\Desktop\Bitirme_XGBoost';
a=fullfile(base,'tp6d4df1b7_74a1_45ad_942f_894f27391b9b','supplementary_results_20261129_093923_552368');
b=fullfile(base,'tp14a3e928_3835_46eb_918a_4a93e2ab2d31');
raw='C:\Users\ayzet\Desktop\Bitirme_Veri_Yedek\ek_test_32saat_20261128';
P=readtable(fullfile(a,'predictions.csv'),'TextType','string');
M=readtable(fullfile(a,'metrics.csv'),'TextType','string');
D=readtable(fullfile(b,'detector_record_summary_148.csv'),'TextType','string');
E=readtable(fullfile(b,'detector_rms_events.csv'),'TextType','string');
U=readtable(fullfile(b,'detector_self_tests.csv'),'TextType','string');
assert(height(P)==148 && height(D)==148 && height(E)==48);
[ok,ix]=ismember(P.file_name,D.file_name);assert(all(ok));D=D(ix,:);
classes=["referans","sebeke","yuk","sebeke_yuk"]; labels={'Reference','Grid','Load','Grid + load'};
[ok,y]=ismember(P.target_4class,classes);assert(all(ok));[ok,z]=ismember(P.predicted_label,classes);assert(all(ok));
C=accumarray([y z],1,[4 4]);assert(sum(diag(C))==142);
out=tempname(base);mkdir(out);
f=fig('Overall confusion matrix');h=heatmap(labels,labels,C);h.XLabel='Predicted class';h.YLabel='True class';h.Title='Frozen XGBoost: 148 recordings';store(f,out,'01_confusion');
f=fig('Performance by source drop');bar(100*M{2:4,{'accuracy','macro_f1','combined_recall'}});xticklabels({'8%','15.1%','19%'});ylabel('Score (%)');ylim([0 105]);legend('Accuracy','Macro-F1','Combined recall','Location','southoutside');grid on;title('Performance by assigned group severity');store(f,out,'02_severity');
f=fig('Performance by duration');bar(100*M{5:6,{'accuracy','macro_f1','combined_recall'}});xticklabels({'155 ms','230 ms'});ylabel('Score (%)');ylim([0 105]);legend('Accuracy','Macro-F1','Combined recall','Location','southoutside');grid on;store(f,out,'03_duration');
f=fig('Severity and duration');A=reshape(M.accuracy(7:12),2,3).';h=heatmap({'155 ms','230 ms'},{'8%','15.1%','19%'},100*A);h.Title='Accuracy (%)';h.ColorLimits=[0 100];store(f,out,'04_severity_duration');
f=fig('Class metrics');R=diag(C)./sum(C,2);Q=diag(C)./sum(C,1).';bar(100*[Q R 2*Q.*R./(Q+R)]);xticklabels(labels);ylabel('Score (%)');ylim([0 105]);legend('Precision','Recall','F1','Location','southoutside');grid on;store(f,out,'05_class_metrics');
f=fig('Detector counts');B=zeros(4,3);for j=1:4,k=y==j;B(j,:)=[sum(D.sag_count(k)),sum(D.swell_count(k)),sum(D.candidate_count(k))];end;bar(B);xticklabels(labels);ylabel('Event / candidate count');legend('Sag','Swell','Waveform-change candidate');grid on;store(f,out,'06_detector_counts');
f=fig('Minimum PCC voltage');hold on;for j=1:4,k=y==j;scatter(100*P.source_drop_pu(k)+0.15*(j-2.5),min(D{k,{'v_a_min_pu','v_b_min_pu','v_c_min_pu'}},[],2),25,'filled');end;yline(.9,'--','Sag threshold','HandleVisibility','off');xlabel('Assigned group source drop (%)');ylabel('Minimum phase RMS (p.u.)');legend(labels,'Location','best');grid on;store(f,out,'07_minimum_voltage');
[ok,ix]=ismember(E.file_name,P.file_name);assert(all(ok));
f=fig('Sag duration');scatter(1000*P.duration_s(ix),1000*E.Duration_s,35,'filled');hold on;plot([140 240],[140 240],'k--');xlabel('Imposed source duration (ms)');ylabel('Detected PCC sag duration (ms)');grid on;store(f,out,'08_sag_duration');
f=fig('Candidate edge association');B=zeros(3,2);drops=[.08 .151 .19];for j=1:3,k=abs(P.source_drop_pu-drops(j))<1e-8;B(j,:)=[sum(D.candidate_near_rms_edge_count(k)),sum(D.candidate_away_from_rms_edge_count(k))];end;bar(B,'stacked');xticklabels({'8%','15.1%','19%'});ylabel('Waveform-change candidates');legend('Near detected RMS edge','Not near detected RMS edge');grid on;store(f,out,'09_candidate_edges');
f=fig('Detector self-tests');tiledlayout(2,1);nexttile;bar([U.ExpectedSag U.DetectedSag U.ExpectedSwell U.DetectedSwell U.ExpectedTransient U.DetectedTransient]);xticks(1:4);xticklabels({'Normal','Sag + swell','Hysteresis','Oscillations'});ylabel('Count');legend('Sag expected','Sag detected','Swell expected','Swell detected','Osc. expected','Osc. detected','Location','eastoutside');nexttile;bar(1000*U{:,{'SagOrTransientStartError_s','SagEndError_s','SwellStartError_s','SwellEndError_s'}});hold on;plot(1:4,1000*U.TimingTolerance_s,'ko--');xticks(1:4);xticklabels({'Normal','Sag + swell','Hysteresis','Oscillations'});ylabel('Timing error (ms)');legend('Start','Sag end','Swell start','Swell end','Tolerance','Location','eastoutside');store(f,out,'10_self_tests');
f=fig('Incorrect prediction scores');k=y~=z;bar(P{k,{'prob_referans','prob_sebeke','prob_yuk','prob_sebeke_yuk'}}*100,'stacked');xticks(1:nnz(k));xticklabels(strrep(erase(P.file_name(k),'.mat'),'_',' '));xtickangle(30);ylabel('Model score (%)');legend(labels,'Location','eastoutside');store(f,out,'11_error_scores');
% Matched raw signals: one-cycle nonoverlapping RMS, not detector RMS.
groups=unique(P.group_id(k));Fs=12800;L=256;
for g=1:numel(groups)
 f=fig(char(groups(g)));tiledlayout(2,1);ax1=nexttile;hold(ax1,'on');ax2=nexttile;hold(ax2,'on');
 for j=1:4
  name=groups(g)+"_"+classes(j)+".mat";S=load(fullfile(raw,name),'sonuc','deney');t=S.sonuc.kayit.V_sag.t(:);v=double(S.sonuc.kayit.V_sag.x);i=double(S.sonuc.kayit.pq_IPCC.x);assert(isequal(size(v),[128000 3])&&isequal(size(i),size(v)));tt=mean(reshape(t,L,[]),1)-S.deney.olayBaslangici_s;vr=sqrt(mean(reshape(v(:,1),L,[]).^2,1));ir=sqrt(mean(reshape(i(:,1),L,[]).^2,1));plot(ax1,tt,vr,'LineWidth',1.2);plot(ax2,tt,ir,'LineWidth',1.2);
 end
 for ax=[ax1 ax2],xline(ax,0,'k--','HandleVisibility','off');xlim(ax,[-.4 1.8]);grid(ax,'on');end
 ylabel(ax1,'Phase A voltage RMS (V)');ylabel(ax2,'Phase A current RMS (A)');xlabel(ax2,'Time relative to imposed event (s)');legend(ax1,labels,'Location','best');title(ax1,char(groups(g)),'Interpreter','none');store(f,out,['12_' char(groups(g))]);
end
fprintf('Figures saved: %s\n',out);winopen(out);
end
function f=fig(n)
f=figure('Name',n,'Color','w','Position',[100 100 1000 650]);
end
function store(f,out,n)
drawnow;savefig(f,fullfile(out,[n '.fig']));exportgraphics(f,fullfile(out,[n '.png']),'Resolution',300);exportgraphics(f,fullfile(out,[n '.pdf']),'ContentType','vector');
end
