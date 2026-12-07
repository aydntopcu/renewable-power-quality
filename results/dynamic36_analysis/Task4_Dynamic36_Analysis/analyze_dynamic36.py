import zipfile,io,pandas as pd,numpy as np
from scipy.io import loadmat
from sklearn.tree import DecisionTreeClassifier
from sklearn.metrics import accuracy_score,f1_score,confusion_matrix
from xgboost import XGBClassifier
z=zipfile.ZipFile('/workspace/Task4_Dynamic36_Results.zip'); read=lambda n:pd.read_csv(z.open(n)); a=read('features_96.csv'); b=read('features_normalized_96.csv'); h=read('high_frequency_features.csv'); print(a.columns[:20]); print(a.groupby('parameter_range_partition').group_id.nunique()); print(a.cause_label.unique()); print(h.columns.tolist());
rows=[]
for _,r in a.iterrows():
 m=loadmat(io.BytesIO(z.read(r.file_name))); t=m['tm'].ravel(); y=m['Y']; fs=25600; n=512; ix=np.where((t>=2)&(t<2.025))[0]; res=np.abs(y[ix,:3]-y[ix-n,:3]); peak=res.max(); j=np.unravel_index(res.argmax(),res.shape)[0]; post=y[(t>=2.2)&(t<2.4),:]; f=np.fft.rfftfreq(len(post),1/fs); sp=np.abs(np.fft.rfft(post,axis=0)); band=(f>=7500)&(f<=10500); dom=f[band][np.argmax(np.sum(sp[band,3:]**2,axis=1))]; rows.append([r.file_name,r.cause_label,r.PWM_Hz,dom,peak,t[ix[j]],peak/(400/np.sqrt(3)*np.sqrt(2))]);
p=pd.DataFrame(rows,columns=['file_name','cause_label','command_Hz','dominant_current_band_Hz','residual_V','peak_time_s','residual_pu']); print(p.to_string(index=False));
y=pd.Categorical(a.cause_label).codes; labels=list(pd.Categorical(a.cause_label).categories); print(labels)
X=a.filter(regex='^x_'); N=b.filter(regex='^norm_'); H=h.filter(regex='^(pre|post)_'); print(X.shape,N.shape,H.shape)
# physical baseline: voltage RMS change from waveform features and band ratio post (no metadata)
phys=pd.DataFrame({'delta':X.filter(regex='V._early_change_pct').abs().max(axis=1),'bandratio':H.filter(regex='^post_I._band8to9p5').sum(axis=1)/(H.filter(regex='^post_I._band10').sum(axis=1)+1e-12)})
metrics=[]; preds=[]
for split in ['parameter_range_partition','group_random_partition']:
 tr=a[split]=='train'
 for name,xx in [('raw96',X),('norm96',N),('norm96_plus24',pd.concat([N,H],axis=1)),('physical_tree',phys)]:
  model=DecisionTreeClassifier(max_depth=2,random_state=42) if name=='physical_tree' else XGBClassifier(n_estimators=100,max_depth=2,learning_rate=.1,n_jobs=1,random_state=42,eval_metric='mlogloss'); model.fit(xx[tr],y[tr]);
  for part in ['train','validation','test']:
   q=a[split]==part; pred=model.predict(xx[q]); cm=confusion_matrix(y[q],pred,labels=[0,1,2]); metrics.append([split,name,part,q.sum(),accuracy_score(y[q],pred),f1_score(y[q],pred,average='macro'),str(cm.tolist())]);
   for idx,pr in zip(a.index[q],pred):preds.append([split,name,part,a.file_name[idx],labels[y[idx]],labels[pr]])
met=pd.DataFrame(metrics,columns=['split','model','partition','n','accuracy','macro_f1','confusion']); print(met.to_string(index=False));
import os
out='/workspace/Task4_Dynamic36_Analysis';os.makedirs(out,exist_ok=True);p.to_csv(out+'/physical_spectral_screen.csv',index=False);met.to_csv(out+'/metrics.csv',index=False);pd.DataFrame(preds,columns=['split','model','partition','file_name','true','predicted']).to_csv(out+'/predictions.csv',index=False)
