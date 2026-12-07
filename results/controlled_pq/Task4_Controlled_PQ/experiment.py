import numpy as np,pandas as pd,json
from pathlib import Path
from sklearn.metrics import accuracy_score,f1_score,classification_report,confusion_matrix
from xgboost import XGBClassifier
out=Path(__file__).parent
fs=12800;t=np.arange(2*fs)/fs; classes=['normal','sag','swell','harmonic','transient']; rng=np.random.default_rng(20261201)
rows=[]; params=[]
for g in range(600):
 split='train' if g<300 else 'validation' if g<400 else 'test' if g<500 else 'parameter_holdout'
 hard=g>=500; phase=rng.uniform(0,2*np.pi); amp=rng.uniform(.85,1.15); onset=rng.uniform(.4,.9); dur=rng.uniform(.08,.35) if not hard else rng.uniform(.025,.075); depth=rng.uniform(.15,.45) if not hard else rng.uniform(.10,.15); h=rng.uniform(.06,.18) if not hard else rng.uniform(.025,.06); freq=rng.uniform(700,1800) if not hard else rng.uniform(1900,3000); tau=rng.uniform(.008,.035); tr=rng.uniform(.15,.5) if not hard else rng.uniform(.06,.15); snr=rng.uniform(30,50) if not hard else rng.uniform(20,30); base=amp*np.sin(2*np.pi*50*t+phase); noise=rng.normal(0,amp/np.sqrt(2)*10**(-snr/20),len(t)); mask=(t>=onset)&(t<onset+dur)
 for c,name in enumerate(classes):
  y=base.copy(); u=t-onset
  if c==1:y[mask]*=1-depth
  if c==2:y[mask]*=1+depth
  if c==3:y[mask]+=amp*h*(np.sin(2*np.pi*250*t[mask]+phase)+.5*np.sin(2*np.pi*350*t[mask]+phase))
  if c==4:y[u>=0]+=amp*tr*np.exp(-u[u>=0]/tau)*np.sin(2*np.pi*freq*u[u>=0])
  y+=noise; y/=np.sqrt(np.mean(y[t<.3]**2)); r=np.sqrt(np.mean(y.reshape(-1,256)**2,axis=1)); a=np.abs(np.fft.rfft(y.reshape(-1,2560),axis=1))[:,10:501:10]; thd=100*np.sqrt(np.sum(a[:,1:]**2,axis=1))/a[:,0]; z=y-y.mean(); e=np.sum(z*z); ds=[]
  for _ in range(6):
   d=(z[::2]-z[1::2])/np.sqrt(2);z=(z[::2]+z[1::2])/np.sqrt(2);ds.append(np.sum(d*d)/e)
  f=[np.median(r),min(r),max(r),np.std(r,ddof=1),np.median(thd),max(thd),np.median(100*a[:,4]/a[:,0]),np.median(100*a[:,6]/a[:,0]),*ds];rows.append([g,split,name,*f]);params.append([g,split,name,amp,phase,onset,dur,depth,h,freq,tau,tr,snr])
cols=['rms_median','rms_min','rms_max','rms_std','thd_median','thd_max','h5_median','h7_median']+[f'haar_d{i}_ratio' for i in range(1,7)]
df=pd.DataFrame(rows,columns=['group','split','label',*cols]);df.to_csv(out/'features.csv',index=False);pd.DataFrame(params,columns=['group','split','label','amplitude_peak','phase_rad','onset_s','duration_s','depth','h5_ratio','transient_Hz','tau_s','transient_ratio','snr_dB']).to_csv(out/'parameters.csv',index=False)
m=XGBClassifier(n_estimators=200,max_depth=3,learning_rate=.05,random_state=20261201,n_jobs=2,objective='multi:softprob'); train=df.split=='train';m.fit(df.loc[train,cols],df.loc[train,'label'].map(classes.index));m.save_model(out/'model.json'); metrics=[];preds=[]
for s,d in df.groupby('split'):
 y=d.label.map(classes.index);p=m.predict(d[cols]);metrics.append([s,len(d),accuracy_score(y,p),f1_score(y,p,average='macro')]);pd.DataFrame(confusion_matrix(y,p,labels=range(5)),index=classes,columns=classes).to_csv(out/f'{s}_confusion.csv');pd.DataFrame(classification_report(y,p,labels=range(5),target_names=classes,output_dict=True,zero_division=0)).T.to_csv(out/f'{s}_class_metrics.csv');preds.append(d[['group','split','label']].assign(predicted=[classes[i] for i in p]))
pd.concat(preds).to_csv(out/'predictions.csv',index=False);pd.DataFrame(metrics,columns=['split','n','accuracy','macro_f1']).to_csv(out/'metrics.csv',index=False);print(metrics)
(out/'README.txt').write_text('Single-channel mathematical voltage waveforms only; exclusive injected event labels, no physical network or mixed events. Shared nuisance parameters and noise within each group. Holdout jointly shifts severity, duration, frequency and noise; not an independent effect estimate. No tuning or validation-based selection. 14 features; not the 96-feature physical cause model. No standards compliance claim. Known generator timing is not used as predictor; fixed first 0.3 s normalization. Harmonic labels are injected distortion, not standards exceedance. SNR is relative to nominal fundamental before events. Python seed 20261201.\n')
