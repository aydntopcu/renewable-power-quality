function bitirme_727_hata_gorselleri
% Post-hoc illustrations from actual saved waveforms, NOT new model tests.
% 20 ms non-overlapping RMS, phase A only. NOT the event detector.
varsayilan = 'C:\Users\ayzet\Desktop\Bitirme_Veri_Yedek\Ek_Veriler_304\uzun_uretim_264';
if isfolder(varsayilan)
    kaynak = varsayilan;
else
    kaynak = uigetdir(pwd,'uzun_uretim_264 klasorunu secin');
    if isequal(kaynak,0), return; end
end
cikti = tempname(fileparts(kaynak));
mkdir(cikti);
gruplar = [13 7]; % one failed and one correct mild combined-event example
kosullar = {'referans','sebeke','yuk','sebeke_yuk'};
adlar = {'Reference','Source reduction','Load increase','Combined'};
renkler = lines(4);
for g = gruplar
    fig = figure('Color','w','Position',[100 100 1100 740]);
    tl = tiledlayout(fig,2,1,'TileSpacing','compact','Padding','compact');
    ax1 = nexttile(tl); hold(ax1,'on'); grid(ax1,'on');
    ax2 = nexttile(tl); hold(ax2,'on'); grid(ax2,'on');
    veriTablosu = table;
    for c=1:4
        kimlik = sprintf('u56_%03d_%s',g,kosullar{c});
        yol = fullfile(kaynak,[kimlik '.mat']);
        assert(isfile(yol),'Kayit eksik: %s',yol);
        S = load(yol,'sonuc','deney','kosul','kimlik');
        assert(strcmp(S.kosul,kosullar{c}) && strcmp(S.kimlik,kimlik), ...
            'Dosya/ustveri uyusmazligi.');
        if c==1, ortakDeney=S.deney; else
            assert(isequaln(S.deney,ortakDeney),'Eslesmis grup parametreleri farkli.');
        end
        v=double(S.sonuc.kayit.V_sag.x);
        i=double(S.sonuc.kayit.pq_IPCC.x);
        t=double(S.sonuc.kayit.V_sag.t(:));
        assert(isequal(size(v),[128000 3]) && isequal(size(i),[128000 3]), ...
            'Dalga bicimi boyutu farkli.');
        assert(isequal(t,double(S.sonuc.kayit.pq_IPCC.t(:))) && ...
            all(isfinite(t)) && max(abs(diff(t)-1/12800))<1e-8, ...
            'Zaman ekseni uyusmuyor.');
        assert(all(isfinite(v(:))) && all(isfinite(i(:))), 'Gecersiz sinyal.');
        tb=reshape(t,256,[]);
        % Timestamp is the final sample of each non-overlapping RMS block.
        tr=tb(end,:)'-S.deney.olayBaslangici_s;
        vr=sqrt(mean(reshape(v(:,1),256,[]).^2,1))'/(400/sqrt(3));
        ir=sqrt(mean(reshape(i(:,1),256,[]).^2,1))';
        plot(ax1,tr,vr,'Color',renkler(c,:),'LineWidth',1.25,'DisplayName',adlar{c});
        plot(ax2,tr,ir,'Color',renkler(c,:),'LineWidth',1.25,'DisplayName',adlar{c});
        n=numel(tr);
        yeni=table(repmat(string(kimlik),n,1),tr,vr,ir, ...
            'VariableNames',{'file_name','relative_time_s','phase_a_block_rms_pu', ...
            'phase_a_net_current_block_rms_A'});
        veriTablosu=[veriTablosu; yeni]; %#ok<AGROW>
    end
    for ax=[ax1 ax2]
        xline(ax,0,'k:','HandleVisibility','off');
        xline(ax,ortakDeney.cukurSuresi_s,'k--','HandleVisibility','off');
        xlim(ax,[-0.5 2]);
    end
    ylabel(ax1,'Phase-A voltage RMS (pu)');
    ylabel(ax2,'Phase-A net PCC current RMS (A)');
    xlabel(ax2,'Time relative to imposed event onset (s)');
    legend(ax1,'Location','best');
    title(ax1,'Non-overlapping 20 ms RMS blocks');
    if g==13
        durum='Combined event predicted as source reduction';
    else
        durum='Combined event classified correctly';
    end
    title(tl,sprintf('Group %03d: %s | load increase %.2f kW', ...
        g,durum,ortakDeney.yukArtisi_W/1000));
    ad=sprintf('Group_%03d_Matched_Conditions',g);
    exportgraphics(fig,fullfile(cikti,[ad '.png']),'Resolution',300);
    exportgraphics(fig,fullfile(cikti,[ad '.pdf']),'ContentType','vector');
    savefig(fig,fullfile(cikti,[ad '.fig']));
    writetable(veriTablosu,fullfile(cikti,[ad '_block_rms.csv']));
    fprintf('Kaydedildi: %s\n',ad);
end
copyfile([mfilename('fullpath') '.m'],fullfile(cikti,[mfilename '.m']));
fprintf('Cikti klasoru: %s\n',cikti);
winopen(cikti);
end
