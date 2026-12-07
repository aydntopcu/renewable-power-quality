function [tm,Xm,cfg]=pq_olcum_modeli(t,X,secim)
% PQ_OLCUM_MODELI Simulasyon dalga bicimini gercek bir PQ olcer kaydina cevirir.
%   [tm,Xm]=pq_olcum_modeli(t,X)            % X: N-by-m (ornegin uc faz gerilim)
%   [tm,Xm]=pq_olcum_modeli(t,X,struct('fs_Hz',10240))
% Adimlar: (1) her olcer ornek araligi boyunca ortalama (entegre eden ADC,
% kaba ortusme onleme), (2) olcer orneklemesi fs_Hz, (3) Gauss gurultusu
% gurultu_pu x nominal tepe, (4) ADC nicemleme bit sayisi, olcek araligi
% aralik_pu x nominal tepe. Varsayilanlar temsilidir (IEC 61000-4-30 Class A
% cihazlar 50 Hz'de tipik olarak cevrim basina 256 ornek, 16 bit); veri
% setinde rastgele secilmeli ve raporda belirtilmelidir.
if nargin<3,secim=struct;end
cfg=struct('fs_Hz',12800,'nominalTepe',400/sqrt(3)*sqrt(2), ...
    'gurultu_pu',5e-4,'bit',16,'aralik_pu',2,'tohum',[]);
for k=fieldnames(secim)'
    assert(isfield(cfg,k{1}),'Bilinmeyen secenek: %s',k{1});cfg.(k{1})=secim.(k{1});
end
t=double(t(:));X=double(X);
assert(size(X,1)==numel(t)&&all(diff(t)>0),'t artan, X N-by-m olmali.');
dt=1/cfg.fs_Hz;
assert(median(diff(t))<dt/4,'Simulasyon ornekleme olcer hizinin en az 4 kati olmali.');
tm=(t(1)+dt:dt:t(end))';
Q=cumtrapz(t,X,1);
Xm=(interp1(t,Q,tm)-interp1(t,Q,tm-dt))/dt;
if ~isempty(cfg.tohum),rng(cfg.tohum);end
Xm=Xm+cfg.gurultu_pu*cfg.nominalTepe*randn(size(Xm));
lsb=2*cfg.aralik_pu*cfg.nominalTepe/2^cfg.bit;
Xm=lsb*round(Xm/lsb);
lim=cfg.aralik_pu*cfg.nominalTepe;Xm=min(max(Xm,-lim),lim);
tm=tm-dt/2;
end
