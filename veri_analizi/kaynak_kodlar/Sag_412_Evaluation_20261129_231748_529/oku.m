function [v,i,w] = oku(S,Fs)
adlar = fieldnames(S);
bulunan = 0;
w = NaN;
for j=1:numel(adlar)
    a = S.(adlar{j});
    if ~isstruct(a) || ~isscalar(a) || ~isfield(a,'kayit'), continue; end
    if ~isstruct(a.kayit) || ...
            ~all(isfield(a.kayit,{'V_sag','pq_IPCC'})), continue; end
    bulunan = bulunan+1;
    v = double(a.kayit.V_sag.x);
    i = double(a.kayit.pq_IPCC.x);
    tv = double(a.kayit.V_sag.t(:));
    ti = double(a.kayit.pq_IPCC.t(:));
    assert(isequal(size(v),[128000 3]) && ...
        isequal(size(i),[128000 3]), 'Kanal boyutu farkli.');
    assert(numel(tv)==128000 && isequal(tv,ti) && isreal(tv) && ...
        all(isfinite(tv)) && all(diff(tv)>0) && ...
        max(abs(diff(tv)-1/Fs))<1e-8, '12.8 kHz ortak zaman ekseni farkli.');
    assert(isreal(v) && isreal(i) && ...
        all(isfinite(v(:))) && all(isfinite(i(:))), 'Gecersiz dalga bicimi.');
    if isfield(a,'uyari') && isnumeric(a.uyari) && ...
            isscalar(a.uyari) && isfinite(a.uyari) && a.uyari>=0
        w = double(a.uyari);
    end
end
assert(bulunan==1, 'Tek bir PCC kayit yapisi bekleniyor.');
end

