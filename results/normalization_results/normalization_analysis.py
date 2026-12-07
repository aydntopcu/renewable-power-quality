import pandas as pd,numpy as np,zipfile,json,hashlib,xgboost as xgb
from sklearn.metrics import accuracy_score,f1_score,confusion_matrix
z=zipfile.ZipFile('/workspace/Bitirme_Teknik_20261130_V2(1).zip')
def get(s):
 n=[n for n in z.namelist() if n.endswith(s)];return z.read(n[0])
import io
def read(s):return pd.read_csv(io.BytesIO(get(s)))
b=get('Prospective_Test_264_FINAL_20261129_104608/04_Frozen_XGBoost/frozen_selected_model.json');print(hashlib.sha256(b).hexdigest());m=xgb.Booster();m.load_model(bytearray(b));f=m.feature_names
print(xgb.__version__); print(json.loads(m.save_config())['learner']['gradient_booster'])
e=read('features_event_aligned_2s_344.csv');d=read('delta_rms_train_validation_152.csv').merge(e[['file_name']+f[:84]],on='file_name',validate='one_to_one');a=read('prospective_features_96_264.csv').assign(partition='prospective_264');c=read('supplementary_features_96_148.csv').assign(partition='supplementary_148');t=pd.concat([d,a,c]);r=pd.read_csv('/workspace/Task4_PreEvent_RMS_564.csv');t=t.merge(r,on=['file_name','group_id','target_4class','partition'],validate='one_to_one');assert len(t)==564
X=t[f].copy();N=X.copy();
for ch in ['v_a','v_b','v_c','i_a','i_b','i_c']:
 for k in ['median','min','max','std']:N[ch+'_rms_'+k]/=t[ch+'_pre_rms']
y=t.target_4class.map(dict(zip(['referans','sebeke','yuk','sebeke_yuk'],range(4))));tr=t.partition=='train';params=dict(objective='multi:softprob',n_estimators=100,max_depth=3,learning_rate=.05,tree_method='hist',random_state=20261116,n_jobs=1)
for name,xx in [('raw',X),('normalized',N)]:
 model=xgb.XGBClassifier(**params);model.fit(xx[tr],y[tr]);pred=model.predict(xx);print(name,'match frozen',np.mean(pred==m.predict(xgb.DMatrix(X)).argmax(1)))
 for p in t.partition.unique():
  k=t.partition==p;print(p,sum(pred[k]==y[k]),f1_score(y[k],pred[k],average='macro'),confusion_matrix(y[k],pred[k]).tolist())
import pathlib
out=pathlib.Path('/workspace/Task4_Normalization_Results');out.mkdir(exist_ok=True)
rows=[];preds=[]
for name,xx in [('raw',X),('normalized',N)]:
 model=xgb.XGBClassifier(**params);model.fit(xx[tr],y[tr]);pred=model.predict(xx);model.save_model(out/f'{name}_comparison_model.json')
 for p in t.partition.unique():
  k=t.partition==p;rows.append(dict(method=name,partition=p,n=int(k.sum()),correct=int(sum(pred[k]==y[k])),accuracy=accuracy_score(y[k],pred[k]),macro_f1=f1_score(y[k],pred[k],average='macro')));pd.DataFrame(confusion_matrix(y[k],pred[k]),index=['referans','sebeke','yuk','sebeke_yuk'],columns=['referans','sebeke','yuk','sebeke_yuk']).to_csv(out/f'{name}_{p}_confusion.csv')
 preds.append(t[['file_name','group_id','partition','target_4class']].assign(method=name,predicted=np.array(['referans','sebeke','yuk','sebeke_yuk'])[pred]))
pd.DataFrame(rows).to_csv(out/'metrics.csv',index=False);pd.concat(preds).to_csv(out/'predictions.csv',index=False);pd.concat([t[['file_name','group_id','partition','target_4class']],N],axis=1).to_csv(out/'normalized_features.csv',index=False)
(out/'method.json').write_text(json.dumps(dict(params=params,xgboost=xgb.__version__,source_model_sha256=hashlib.sha256(b).hexdigest(),note='Post-development sensitivity analysis. 24 RMS features divided by same-channel pre-event RMS; other 72 unchanged. No test tuning. Raw refit predictions match frozen model on all 564 records.'),indent=2))
import shutil
shutil.copy('/tmp/norm.py',out/'normalization_analysis.py');shutil.make_archive(str(out),'zip',out)
