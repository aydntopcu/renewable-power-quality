%% Figure 6-9: plot saved XGBoost results in MATLAB R2024b.
% Reads existing CSV files. Does not simulate, train or alter the source CSVs.
% No Statistics or Deep Learning Toolbox is required.

klasor = fullfile('C:\Users\ayzet\Desktop\Bitirme_XGBoost', ...
    'ilk_xgb_sonuclari');
assert(isfolder(klasor), 'Sonuc klasoru bulunamadi: %s', klasor);

cikti = fullfile(fileparts(klasor), ...
    ['Rapor_Sekilleri_MATLAB_' datestr(now,'yyyymmdd_HHMMSS')]);
assert(~isfolder(cikti), 'Cikti klasoru zaten var; bir saniye sonra tekrar deneyin.');
mkdir(cikti);
kaynak = fullfile(cikti, 'kaynak_csv');
mkdir(kaynak);

dosyalar = ["test_confusion_matrix.csv", ...
    "binary_equal_2s_comparison.csv", ...
    "binary_window_comparison.csv", ...
    "binary_mild_event_test_matrix.csv", ...
    "label_permutation_scores.csv"];

for k = 1:numel(dosyalar)
    yol = fullfile(klasor, dosyalar(k));
    assert(isfile(yol), 'Dosya eksik: %s', yol);
    [ok, mesaj] = copyfile(yol, fullfile(kaynak, dosyalar(k)));
    assert(ok, 'Kaynak kopyalanamadi: %s', mesaj);
end

sinif3 = ["sebeke_cukuru", "yuk_adimi", "ruzgar_turbulansi"];
etiket3 = {'Source reduction','P/Q load step','Wind turbulence'};
sinif2 = sinif3(1:2);
etiket2 = etiket3(1:2);

%% Figure 6: initial three-class test confusion matrix.
M3 = matrisOku(fullfile(kaynak,dosyalar(1)), sinif3);
[acc3, f13] = matrisMetrikleri(M3);
f6 = matrisCiz(M3, etiket3, ...
    sprintf('Three-class test (n = %d)',sum(M3(:))));
sekliKaydet(f6,cikti,'Figure_6_Three_Class_Test');

%% Figure 7: binary test-window comparison.
esit = readtable(fullfile(kaynak,dosyalar(2)), ...
    'VariableNamingRule','preserve','TextType','string');
tam = readtable(fullfile(kaynak,dosyalar(3)), ...
    'VariableNamingRule','preserve','TextType','string');

[s1,n1] = skorOku(esit,"pre_event_2s");
[s2,n2] = skorOku(esit,"event_aligned_2s");
[s3,n3] = skorOku(tam,"full_record_10s");
assert(n1==n2 && n2==n3, 'Pencere deneylerinin test boyutlari farkli.');
skorlar = [s1;s2;s3];

f7 = yeniSekil('Binary window comparison',19,13);
ax = axes('Parent',f7);
b = bar(ax,skorlar,'grouped','BarWidth',0.76);
b(1).FaceColor = [0.12 0.34 0.55];
b(2).FaceColor = [0.83 0.48 0.16];
set(ax,'XTick',1:3,'XTickLabel', ...
    {'Pre-event, 2 s','Event-aligned, 2 s','Full record, 10 s'}, ...
    'FontName','Times New Roman','FontSize',11, ...
    'TickLabelInterpreter','none','Box','off','YGrid','on');
ax.GridAlpha = 0.15;
ylim(ax,[0 1.16]);
yticks(ax,0:0.2:1);
ylabel(ax,'Score');
title(ax,sprintf('Binary test-window comparison (n = %d)',n1), ...
    'FontWeight','normal');
legend(ax,b,{'Accuracy','Macro-F1'}, ...
    'Location','northoutside','Orientation','horizontal','Box','off');
drawnow;
for k = 1:2
    text(ax,b(k).XEndPoints,b(k).YEndPoints+0.025, ...
        compose('%.4f',skorlar(:,k)), ...
        'HorizontalAlignment','center','VerticalAlignment','bottom', ...
        'FontName','Times New Roman','FontSize',10);
end
sekliKaydet(f7,cikti,'Figure_7_Binary_Window_Comparison');

%% Figure 8: severity-held-out binary test confusion matrix.
M2 = matrisOku(fullfile(kaynak,dosyalar(4)), sinif2);
[acc2, f12] = matrisMetrikleri(M2);
f8 = matrisCiz(M2,etiket2, ...
    sprintf('Milder-event holdout (n = %d)',sum(M2(:))));
sekliKaydet(f8,cikti,'Figure_8_Milder_Event_Test');

%% Figure 9: distribution of the retained label-permutation scores.
P = readtable(fullfile(kaynak,dosyalar(5)), ...
    'VariableNamingRule','preserve','TextType','string');
assert(all(ismember({'trial','test_macro_f1'},P.Properties.VariableNames)), ...
    'Permutasyon CSV sutunlari beklenenden farkli.');
puanlar = P.test_macro_f1;
assert(isnumeric(puanlar) && ~isempty(puanlar) && ...
    all(isfinite(puanlar)) && all(puanlar>=0 & puanlar<=1), ...
    'Permutasyon puanlari gecersiz.');
assert(numel(unique(P.trial))==height(P), 'Tekrarlanan permutasyon kimligi var.');

f9 = yeniSekil('Label-permutation control',19,13);
ax = axes('Parent',f9);
h = histogram(ax,puanlar,0:0.05:1, ...
    'FaceColor',[0.40 0.55 0.68],'EdgeColor','white');
hold(ax,'on');
lm = xline(ax,mean(puanlar),'--','Color',[0.12 0.28 0.40],'LineWidth',1.4);
lo = xline(ax,f13,'-','Color',[0.72 0.17 0.17],'LineWidth',1.8);
set(ax,'FontName','Times New Roman','FontSize',11,'Box','off');
xlim(ax,[0 1.05]);
xlabel(ax,'Test macro-F1');
ylabel(ax,'Number of control scores');
title(ax,'Label-permutation control','FontWeight','normal');
legend(ax,[h lm lo], ...
    {sprintf('Control scores (n = %d)',numel(puanlar)), ...
     sprintf('Control mean = %.4f',mean(puanlar)), ...
     sprintf('Observed macro-F1 = %.4f',f13)}, ...
    'Location','northoutside','Box','off');
sekliKaydet(f9,cikti,'Figure_9_Label_Permutation_Control');

%% Save numerical values read/calculated for these figures.
ampirik = (1+sum(puanlar>=f13))/(numel(puanlar)+1);
metrik = ["three_class_test_n";"three_class_accuracy"; ...
    "three_class_macro_f1";"binary_test_n"; ...
    "pre_event_accuracy";"pre_event_macro_f1"; ...
    "event_aligned_accuracy";"event_aligned_macro_f1"; ...
    "full_record_accuracy";"full_record_macro_f1"; ...
    "mild_test_n";"mild_test_accuracy";"mild_test_macro_f1"; ...
    "permutation_count";"permutation_mean";"permutation_max"; ...
    "corrected_exceedance_fraction"];
deger = [sum(M3(:));acc3;f13;n1; ...
    s1(1);s1(2);s2(1);s2(2);s3(1);s3(2); ...
    sum(M2(:));acc2;f12;numel(puanlar); ...
    mean(puanlar);max(puanlar);ampirik];
writetable(table(metrik,deger),fullfile(cikti,'cizim_ozeti.csv'));

betikYolu = [mfilename('fullpath') '.m'];
if isfile(betikYolu)
    [ok, mesaj] = copyfile(betikYolu,fullfile(cikti,'bitirme_rapor_sekilleri.m'));
    assert(ok, 'Cizim kodu kopyalanamadi: %s', mesaj);
end

fprintf('\nTamamlandi: 4 sekil; her biri PNG, PDF ve FIG.\n');
fprintf('Uc sinifli test: Accuracy %.4f | Macro-F1 %.4f\n',acc3,f13);
fprintf('Hafif olay testi: Accuracy %.4f | Macro-F1 %.4f\n',acc2,f12);
fprintf('Permutasyon: %d skor | Ortalama %.4f | En yuksek %.4f\n', ...
    numel(puanlar),mean(puanlar),max(puanlar));
fprintf('Kayit klasoru:\n%s\n',cikti);
if ispc, winopen(cikti); end

%% Local helper functions.
function M = matrisOku(yol,siniflar)
T = readtable(yol,'VariableNamingRule','preserve','TextType','string');
assert(strcmp(T.Properties.VariableNames{1},'actual'), ...
    'Matrisin ilk sutunu actual olmali: %s',yol);
gercek = string(T{:,1});
assert(numel(unique(gercek))==numel(gercek), ...
    'Matris satirlari tekrarlaniyor.');
[bulSatir,satir] = ismember(siniflar,gercek);
[bulSutun,sutun] = ismember(siniflar,string(T.Properties.VariableNames));
assert(all(bulSatir) && all(bulSutun) && height(T)==numel(siniflar), ...
    'Matris sinif adlari beklenenden farkli: %s',yol);
M = T{satir,sutun};
assert(isnumeric(M) && all(isfinite(M(:))) && ...
    all(M(:)>=0) && all(M(:)==round(M(:))) && sum(M(:))>0, ...
    'Matris sayimlari gecersiz: %s',yol);
end

function [acc,macroF1] = matrisMetrikleri(M)
tp = diag(M);
fp = sum(M,1).'-tp;
fn = sum(M,2)-tp;
payda = 2*tp+fp+fn;
sinifF1 = zeros(size(tp));
ix = payda>0;
sinifF1(ix) = 2*tp(ix)./payda(ix);
acc = sum(tp)/sum(M(:));
macroF1 = mean(sinifF1);
end

function [s,n] = skorOku(T,pencere)
assert(all(ismember({'window','split','n','accuracy','macro_f1'}, ...
    T.Properties.VariableNames)), 'Pencere CSV sutunlari eksik.');
ix = string(T.window)==pencere & string(T.split)=="test";
assert(nnz(ix)==1,'Tek bir test satiri bekleniyor: %s',pencere);
r = T(ix,:);
s = [r.accuracy r.macro_f1];
n = r.n;
assert(all(isfinite(s)) && all(s>=0 & s<=1) && ...
    isfinite(n) && n>0 && n==round(n), 'Test metrikleri gecersiz.');
end

function f = yeniSekil(ad,w,h)
f = figure('Name',ad,'NumberTitle','off','Color','white', ...
    'Units','centimeters','Position',[3 3 w h], ...
    'InvertHardcopy','off');
end

function f = matrisCiz(M,etiketler,baslik)
f = yeniSekil(baslik,18,14);
ax = axes('Parent',f);
imagesc(ax,M);
axis(ax,'image');
ust = max(M(:));
clim(ax,[0 max(1,ust)]);
renkler = interp1([0;1],[0.96 0.98 1.00;0.06 0.25 0.50], ...
    linspace(0,1,256));
colormap(ax,renkler);
n = size(M,1);
set(ax,'XTick',1:n,'YTick',1:n, ...
    'XTickLabel',etiketler,'YTickLabel',etiketler, ...
    'YDir','reverse','FontName','Times New Roman','FontSize',11, ...
    'TickLabelInterpreter','none','TickLength',[0 0],'Box','off');
xtickangle(ax,18);
xlabel(ax,'Predicted class');
ylabel(ax,'Actual class');
title(ax,baslik,'FontWeight','normal');
for r = 1:n
    for c = 1:n
        if M(r,c)>0.55*ust, renk='white'; else, renk=[0.08 0.12 0.18]; end
        text(ax,c,r,sprintf('%d',M(r,c)), ...
            'HorizontalAlignment','center','VerticalAlignment','middle', ...
            'FontName','Times New Roman','FontSize',18,'Color',renk);
    end
end
end

function sekliKaydet(f,klasor,ad)
drawnow;
exportgraphics(f,fullfile(klasor,[ad '.png']), ...
    'Resolution',300,'BackgroundColor','white');
exportgraphics(f,fullfile(klasor,[ad '.pdf']), ...
    'ContentType','vector','BackgroundColor','white');
savefig(f,fullfile(klasor,[ad '.fig']));
fprintf('Kaydedildi: %s\n',ad);
end

