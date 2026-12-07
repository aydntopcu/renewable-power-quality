"""Recheck existing recordings/results. No MATLAB simulation, no fit, no new raw downloads."""
from pathlib import Path
import csv,re,json,hashlib
import numpy as np,pandas as pd
from scipy.integrate import cumulative_trapezoid
from scipy.io import loadmat
import xgboost as xgb
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
R=Path(__file__).resolve().parents[1];S=R/'work_nov30/reality_sources/bitirme';C=S/'Reality_Check_Consolidated_20261129';O=R/'work_nov30/results/10_Task6_Existing';O.mkdir(parents=True,exist_ok=True)
sha=lambda p:hashlib.sha256(Path(p).read_bytes()).hexdigest()
def rms_trace(t,V,f):
 T=1/f;dt=np.median(np.diff(t));rt=t[0]+T+np.arange(int(np.floor((t[-1]-t[0]-T+dt*1e-6)/(T/2)))+1)*T/2
 rt=np.minimum(rt,t[-1]);Q=cumulative_trapezoid(V**2,t,axis=0,initial=0)
 q=np.column_stack([np.interp(rt,t,Q[:,j])-np.interp(np.maximum(t[0],rt-T),t,Q[:,j]) for j in range(3)])
 return rt,np.sqrt(np.maximum(q/T,0))
def aggregate(rt,pu,kind='sag'):
 out=[];active=False;th=.9 if kind=='sag' else 1.1
 for k,u in enumerate(pu):
  cross=u<th if kind=='sag' else u>th;recover=np.all(u>=.92) if kind=='sag' else np.all(u<=1.08)
  ext=u.min() if kind=='sag' else u.max()
  if not active and cross.any():active=True;start=k;ph=cross.copy();peak=ext;left=k==0
  if active:
   ph|=cross;peak=min(peak,ext) if kind=='sag' else max(peak,ext)
   if recover:out.append(dict(Kind=kind,Start_s=rt[start],End_s=rt[k],Duration_s=rt[k]-rt[start],Phases=','.join(np.array(list('ABC'))[ph]),ExtremeRMS_pu=peak,LeftCensored=left,RightCensored=False));active=False
 if active:out.append(dict(Kind=kind,Start_s=rt[start],End_s=rt[-1],Duration_s=rt[-1]-rt[start],Phases=','.join(np.array(list('ABC'))[ph]),ExtremeRMS_pu=peak,LeftCensored=left,RightCensored=True))
 return out
# Exact prior-cycle residual, same threshold/dead time as frozen MATLAB implementation.
def candidates(t,V,f,base):
 lag=1/f;prev=np.column_stack([np.interp(t-lag,t,V[:,j],left=np.nan) for j in range(3)]);res=V-prev
 trigger=np.nanmax(np.nan_to_num(np.abs(res),nan=0),axis=1)>.05*base*np.sqrt(2)
 i=int(np.searchsorted(t,t[0]+lag));out=[]
 while i<len(t):
  hit=np.flatnonzero(trigger[i:])
  if not len(hit):break
  i+=int(hit[0]);last=np.searchsorted(t,t[i]+lag,side='left');cut=abs(res[i:last])
  # MATLAB column-major peak index.
  pos=np.nanargmax(cut.ravel(order='F'));rr,ph=np.unravel_index(pos,cut.shape,order='F')
  out.append(dict(Start_s=t[i],PeakTime_s=t[i+rr],PeakResidual_peak_pu=cut[rr,ph]/(base*np.sqrt(2)),PeakPhase='ABC'[ph]))
  i=int(np.searchsorted(t,t[i]+.025))
 return out
checks=[];events=[];examples={};cache={}
full=pd.read_csv(C/'full_record_summary(1).csv')
for _,row in full.iterrows():
 stem=row.Hash;bus=int(row.Bus)
 if stem not in cache:
  cf=R/'audit_nov29/bitirme/Labeled_raw_v1.1/Labeled_raw_v1.1'/f'{stem}.cfg';dt=R/'audit_nov29/bitirme/Candidate_DAT_20261129_123806/Labeled_raw_v1.1'/f'{stem}.dat'
  lines=list(csv.reader(cf.read_text(errors='replace').splitlines()));na=int(lines[1][1].strip().rstrip('A'));analog=lines[2:2+na]
  A=pd.read_csv(dt,header=None).to_numpy();t=A[:,1]/1e6;cache[stem]=(analog,A,t)
 analog,A,t=cache[stem];arr=[]
 for ph in 'ABC':
  found=[a for a in analog if re.fullmatch(r'U\s*\|\s*BusBar\s*[- ]\s*'+str(bus)+r'\s*\|\s*phase\s*:\s*'+ph,a[1].strip(),re.I)]
  assert len(found)==1,(stem,bus,ph,len(found));a=found[0];arr.append(A[:,int(a[0])+1]*float(a[5])+float(a[6]))
 V=np.column_stack(arr);rt,v=rms_trace(t,V,50);u=v/(100/np.sqrt(3));e=aggregate(rt,u);sw=aggregate(rt,u,'swell')
 assert len(e)==row.FullSagCount and len(sw)==row.FullSwellCount,(row.FileName,len(e),row.FullSagCount)
 assert abs(u.min()-row.Minimum_pu)<1e-10
 for x in e:x.update(FileName=row.FileName,base_assumption='100 V line-line, conditional');events.append(x)
 other=aggregate(rt,v/100)
 checks.append(dict(file_name=row.FileName,source_record=stem,bus=bus,samples=len(t),fs_Hz=1/np.median(np.diff(t)),sag_assumed_100V_LL=len(e),swell_assumed_100V_LL=len(sw),sag_if_100V_phase_RMS=len(other),minimum_assumed_100V_LL=u.min(),censored=sum(x['LeftCensored'] or x['RightCensored'] for x in e),matches_saved_full_record=True))
 if len(e) and not any(x['LeftCensored'] or x['RightCensored'] for x in e) and len(examples)<2:examples[row.FileName]=(t,V,rt,u)
A=pd.DataFrame(checks);E=pd.DataFrame(events);A.to_csv(O/'oscgrid_full39_independent_checks.csv',index=False);E.to_csv(O/'oscgrid_full_sag_events_conditional.csv',index=False)
# Re-check saved GESL native/resampled signals, actual output Fs, candidate counts.
G=S/'GESL_Results_20261129_212447/Results_20261129_212447';saved=pd.read_csv(G/'summary.csv');grows=[]
for _,row in saved.iterrows():
 p=G/f'ID_{int(row.ID)}'/f'{row.Mode}_result.mat';d=loadmat(p,variable_names=['tt','y','cfg'],simplify_cells=True)
 t=d['tt'];V=d['y'];f=d['cfg']['Frequency_Hz'];base=d['cfg']['NominalLineLine_V']/np.sqrt(3)
 rt,v=rms_trace(t,V,f);sg=aggregate(rt,v/base);sw=aggregate(rt,v/base,'swell');cand=candidates(t,V,f,base)
 assert len(sg)==row.RelativeSag and len(sw)==row.RelativeSwell and len(cand)==row.Candidates
 native_saved=pd.read_csv(G/f'ID_{int(row.ID)}'/f'{row.Mode}_candidates.csv')
 assert np.allclose([x['Start_s'] for x in cand],native_saved.Start_s,atol=1e-10,rtol=0)
 grows.append(dict(ID=int(row.ID),mode=row.Mode,actual_fs_Hz=1/np.median(np.diff(t)),candidate_count=len(cand),relative_sag=len(sg),relative_swell=len(sw),normalization='common first-cycle RMS, not rated voltage',candidate_count_and_onsets_reproduced=True,detector_source_sha256=sha(S/'GESL_Results_20261129_212447/pq_olay_detektoru.m')))
pd.DataFrame(grows).to_csv(O/'gesl_five_records_recomputed.csv',index=False)
# Actual 12.8 kHz OscGrid recordings: 2 source recordings, 6 buses each.
N=S/'Reality_12800_MATLAB_Check/Reality_12800_MATLAB_Check'
ns=pd.read_csv(C/'matlab_summary.csv');nc=pd.read_csv(C/'matlab_candidates.csv');nr=[]
for fn in N.glob('*.mat'):
 d=loadmat(fn,simplify_cells=True);V=d['V'];fs=float(d['fs']);record=str(d['record']);assert fs==12800
 t=np.arange(V.shape[0])/fs;bases=np.ravel(d['baseLL'])
 for j in range(6):
  base=float(bases[j])/np.sqrt(3);rt,v=rms_trace(t,V[:,:,j],50);sg=aggregate(rt,v/base);sw=aggregate(rt,v/base,'swell');ca=candidates(t,V[:,:,j],50,base)
  row=ns[(ns.record==record)&(ns.bus==j+1)].iloc[0]
  assert (len(sg),len(sw),len(ca))==(row.sag,row.swell,row.candidates)
  cr=nc[(nc.record==record)&(nc.bus==j+1)]
  assert np.allclose([a['Start_s'] for a in ca],cr.Start_s,atol=1e-10,rtol=0)
  nr.append(dict(record=record,bus=j+1,fs_Hz=fs,sag=len(sg),swell=len(sw),candidates=len(ca),matched_MATLAB_counts_and_candidate_onsets=True))
pd.DataFrame(nr).to_csv(O/'oscgrid_native12800_recomputed.csv',index=False)
# Frozen-model external predictions. Never fit on real data.
M=R/'audit_nov29/bitirme/Prospective_Test_264_FINAL_20261129_104608/04_Frozen_XGBoost/frozen_selected_model.json';originalhash=sha(M);b=xgb.Booster(model_file=M);b.set_param({'nthread':1});names=b.feature_names;classes=np.array(['referans','sebeke','yuk','sebeke_yuk'])
L=S/'XGB_External_Check_20261129_195728';T=pd.read_csv(L/'real_load_features_96.csv');pred=classes[b.predict(xgb.DMatrix(T[names])).argmax(axis=1)];old=pd.read_csv(L/'external_predictions.csv')
assert T.columns[:5].tolist()==old.columns[:5].tolist();assert T.iloc[:,:5].equals(old.iloc[:,:5]);assert np.array_equal(pred,old.predicted_label)
T=T.iloc[:,:5].copy();T['predicted_label']=pred
assert len(T)==1092 and T.EventRow.nunique()==182 and T.RecordingID.nunique()==11
assert T.groupby('EventRow').predicted_label.nunique().eq(1).all()
U=T[T.CurrentMapping.eq('I4_I5_I6')].copy();assert len(U)==182
Sclass=U.groupby('EventClass').predicted_label.value_counts().unstack(fill_value=0).reindex(columns=classes,fill_value=0)
Sclass.to_csv(O/'real_load_event_class_predictions_unique182.csv')
U.to_csv(O/'real_load_predictions_unique182.csv',index=False)
# Small RWTH demonstrations kept separate; event times inferred, not expert onset labels.
rw=[]
for folder in ['RWTH_External_Check/RWTH_check','RWTH_Reference_Check/RWTH_reference_check']:
 path=S/folder;ftr=pd.read_csv(path/'features.csv');old=pd.read_csv(path/'predictions.csv');pp=classes[b.predict(xgb.DMatrix(ftr[names])).argmax(axis=1)]
 assert np.array_equal(pp,old.prediction)
 rw.append(dict(experiment=folder.split('/')[0],snapshots=len(old),reference_predictions=int(sum(pp=='referans')),load_predictions=int(sum(pp=='yuk')),grid_predictions=int(sum(pp=='sebeke')),all_saved_predictions_reproduced=True))
pd.DataFrame(rw).to_csv(O/'rwth_existing_checks_recomputed.csv',index=False)
assert sha(M)==originalhash
# Injection experiment accounting: hybrid validation, not naturally recorded events.
I=S/'Impulse_Check_20261129_212819/Impulse_Check_20261129_212819';tr=pd.read_csv(I/'trials.csv');ag=pd.read_csv(I/'summary.csv')
print('Impulse trial columns:',tr.columns.tolist())
# Cross-check exact aggregate counts from existing labelled injection trials.
amp=next(x for x in tr.columns if x.lower().startswith('amplitude'));hit=next(x for x in tr.columns if x.lower() in ['hit','detected','matched'])
for _,a in ag.iterrows():
 q=tr[np.isclose(tr[amp],a.Amplitude_peak_pu)];assert len(q)==a.Trials and q[hit].sum()==a.Hits
ag.to_csv(O/'hybrid_impulse_summary_checked.csv',index=False)
# Real load detector candidate burden, not precision against exhaustive transient truth.
D=S/'Detector_Check_20261129_171602/Detector_Check_20261129_171602';rec=pd.read_csv(D/'record_level_results.csv');ev=pd.read_csv(D/'event_level_results.csv');assert len(ev)==182 and rec.LabelCount.sum()==182
assert ev.CandidateDetected.eq(1).all()
summary=dict(oscgrid_records=39,oscgrid_unique_source_records=A.source_record.nunique(),oscgrid_full_sags_conditional=len(E),oscgrid_low_events_below_0_1_pu=int((E.ExtremeRMS_pu<.1).sum()),oscgrid_native12800_recordings=2,oscgrid_native12800_record_bus_cases=len(nr),oscgrid_full_censored_sags=int((E.LeftCensored|E.RightCensored).sum()),oscgrid_full_swell_conditional=int(A.swell_assumed_100V_LL.sum()),GESL_records=5,GESL_candidate_recomputations=10,load_lab_recordings=11,load_lab_unique_events=182,phase_mapping_repeats=6,load_exact_prediction_count=int((U.predicted_label=='yuk').sum()),load_component_prediction_count=int(U.predicted_label.isin(['yuk','sebeke_yuk']).sum()),load_lab_total_candidates=int(rec.TransientCount.sum()),load_lab_near_label_candidates=int(rec.MatchedCandidates.sum()),load_lab_unmatched_candidates=int(rec.UnmatchedCandidates.sum()),all_182_have_nearby_candidate=True,model_retrained=False,frozen_model_sha256=originalhash,DataPort_used=False,Simulink_runs=0)
(O/'audit_summary.json').write_text(json.dumps(summary,indent=2));print(summary)
# Compare complete events only and keep the real nominal-base caveat visible.
comp=[]
for ds,FN in [('OscGrid_full39_conditional',E)]:
 q=FN[~(FN.LeftCensored|FN.RightCensored)];comp.append(dict(dataset=ds,events=len(FN),censored=len(FN)-len(q),complete_events=len(q),complete_duration_min_ms=q.Duration_s.min()*1000,complete_duration_median_ms=q.Duration_s.median()*1000,complete_duration_max_ms=q.Duration_s.max()*1000,residual_min_pu=FN.ExtremeRMS_pu.min(),residual_max_pu=FN.ExtremeRMS_pu.max()))
pd.DataFrame(comp).to_csv(O/'full_record_event_scope.csv',index=False)
fig,ax=plt.subplots(1,2,figsize=(11,4.5),layout='constrained')
classes6=['Active_ON','Active_OFF','Inductive_ON','Inductive_OFF','Capacitive_ON','Capacitive_OFF'];data=Sclass.reindex(classes6).fillna(0);bottom=np.zeros(6)
for cl,color in zip(classes,['#aaa','#c45145','#247a91','#b18a36']):
 vals=data[cl].to_numpy();ax[0].bar(np.arange(6),vals,bottom=bottom,label=cl,color=color);bottom+=vals
ax[0].set_xticks(np.arange(6),['Active\nON','Active\nOFF','Inductive\nON','Inductive\nOFF','Capacitive\nON','Capacitive\nOFF']);ax[0].set(ylabel='Recorded switching events',title='Frozen synthetic model on 182 laboratory events');ax[0].legend(fontsize=8)
ax[1].plot(ag.Amplitude_peak_pu,100*ag.HitRate,'o-');ax[1].set(xlabel='Injected peak amplitude (pu)',ylabel='Matched injected events (%)',ylim=(-3,103),title='Known impulses on recorded backgrounds\nHybrid validation, not natural-transient accuracy');ax[1].grid(alpha=.25)
fig.savefig(O/'reality_generalisation_and_hybrid_control.png',dpi=170);plt.close(fig)
# Representative field RMS trace, explicitly conditional nominal interpretation.
if examples:
 name,(t,V,rt,u)=next(iter(examples.items()));fig,ax=plt.subplots(figsize=(9,3.7),layout='constrained')
 for j,ph in enumerate('ABC'):ax.plot(rt,u[:,j],label=ph)
 ax.axhline(.9,ls='--',color='k',lw=.8);ax.set(xlabel='Time from full DAT start (s)',ylabel='Voltage RMS (conditional pu)',title='Recorded OscGrid example: 100 V line-line base assumed');ax.legend();ax.grid(alpha=.2)
 fig.savefig(O/'oscgrid_conditional_RMS_example.png',dpi=170);plt.close(fig)
print('OUTPUT:',O)
