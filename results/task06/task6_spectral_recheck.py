from pathlib import Path
import hashlib,json
import numpy as np,pandas as pd,h5py
from scipy.signal import welch
R=Path(__file__).resolve().parents[1];S=R/'work_nov30/reality_sources/bitirme';O=R/'work_nov30/results/10_Task6_Existing'
md5=lambda p:hashlib.md5(Path(p).read_bytes()).hexdigest()
assert md5(S/'GroupedSpectralDataA.mat')=='3b81195ed8fd3ea42fd1b7a2f61199cc'
assert md5(S/'F08_EV_PLC_Data_V2.csv')=='da1e4eb44dc188b87019e9dd1aa2b42f'
# Reconstruct the published subgroup distortion ratios directly from source arrays.
with h5py.File(S/'GroupedSpectralDataA.mat') as h:
 def cols(group):return np.column_stack([h[r][()].ravel() for r in h['#refs#/'+group+'/data'][()].ravel()])
 H=cols('s');IH=cols('Pb');th=h['#refs#/f'][()].ravel();tih=h['#refs#/m'][()].ravel();t=h['#refs#/c'][()].ravel()/1000
 assert np.array_equal(t,h['#refs#/j'][()].ravel()/1000) and np.array_equal(t,h['#refs#/q'][()].ravel()/1000)
 finite=np.isfinite(H).all(axis=1)&np.isfinite(th)&np.isfinite(tih)
 calc=np.sqrt((H[:,1:]**2).sum(axis=1))/H[:,0];ci=np.sqrt(np.nansum(IH[:,1:]**2,axis=1))/H[:,0]
 et=float(np.max(abs(calc[finite]-th[finite])));ei=float(np.max(abs(ci[finite]-tih[finite])))
 assert et<1e-10 and ei<1e-10,(et,ei)
# Fixed reanalysis protocol: each inverter >=100 W -> ON, all below -> OFF;
# use closed intervals between measured power samples; trim 10/2 s ON, 2/10 s OFF.
P=pd.read_csv(S/'PVPower.csv');tp=P.iloc[:,0].to_numpy(float)/1000;pv=P.iloc[:,1:5].apply(pd.to_numeric,errors='coerce').to_numpy(float)
valid=np.isfinite(tp)&np.isfinite(pv).all(axis=1);tp=tp[valid];pv=pv[valid]
days=pd.to_datetime(tp,unit='s',utc=True).floor('D');ints=[]
for day in days.unique():
 mask=(days==day);dt=pd.to_datetime(tp,unit='s',utc=True);mask&=(dt.hour>=7)&(dt.hour<15)
 for state,z,bs,be in [('ON',np.all(pv>=100,axis=1),10,2),('OFF',np.all(pv<100,axis=1),2,10)]:
  on=mask&z;edges=np.diff(np.r_[False,on,False].astype(int));starts=np.flatnonzero(edges==1);ends=np.flatnonzero(edges==-1)-1
  for a,b in zip(starts,ends):
   start=tp[a]+bs;end=tp[b]-be
   if end>start:ints.append(dict(day=str(day.date()),state=state,start_epoch_s=start,end_epoch_s=end,start_buffer_s=bs,end_buffer_s=be))
masks={st:np.zeros(len(t),bool) for st in ['ON','OFF']}
for a in ints:masks[a['state']]|=(t>=a['start_epoch_s'])&(t<=a['end_epoch_s'])
assert not (masks['ON']&masks['OFF']).any()
rows=[]
for st,mask in masks.items():
 keep=mask&finite
 for key,value in [('THDS_pct',th*100),('TIHDS_pct',tih*100)]:rows.append(dict(state=st,metric=key,windows=int(keep.sum()),mean=float(value[keep].mean()),median=float(np.median(value[keep]))))
pd.DataFrame(rows).to_csv(O/'KIT_source_reanalysis_fixed_buffers.csv',index=False)
pd.DataFrame(ints).to_csv(O/'KIT_source_reanalysis_intervals.csv',index=False)
meta=dict(source_MD5=md5(S/'GroupedSpectralDataA.mat'),source_rows=len(t),finite_rows=int(finite.sum()),harmonic_columns=40,interharmonic_first_subgroup_excluded=True,all_nan_final_interharmonic_subgroup_omitted=True,max_THDS_ratio_reconstruction_error=et,max_TIHDS_ratio_reconstruction_error=ei,power_threshold_per_inverter_W=100,ON_buffers_s=[10,2],OFF_buffers_s=[2,10],scope='Independent declared reanalysis of published grouped spectra. Saved original summary retained separately; no threshold tuning to match it. Correlated windows are not independent experiments.',original_summary='KIT_PV_Check_20261129_194257/distortion_summary.csv')
(O/'KIT_source_verification.json').write_text(json.dumps(meta,indent=2))
# Direct recomputation of recorded high-frequency band spectra.
x=pd.read_csv(S/'F08_EV_PLC_Data_V2.csv',header=None).to_numpy().ravel();assert len(x)==2000000 and np.isfinite(x).all()
f,p=welch(x,fs=1e6,nperseg=200000);br=[]
for lo,hi in [(18000,22000),(35000,90000)]:
 m=(f>=lo)&(f<=hi);br.append(dict(low_Hz=lo,high_Hz=hi,peak_Hz=float(f[m][np.argmax(p[m])]),band_RMS_V=float(np.sqrt(p[m].sum()*(f[1]-f[0])))))
B=pd.DataFrame(br);old=pd.read_csv(S/'Reality_Check_Consolidated_20261129/Reality_Spectral_Verification/supraemi_bands.csv');assert np.allclose(B,old,rtol=1e-12)
B.to_csv(O/'SupraEMI_bands_recomputed_from_source.csv',index=False)
print('KIT:',pd.DataFrame(rows).to_string(index=False));print('Ratio reconstruction max errors',et,ei);print('SupraEMI:',B.to_string(index=False))
