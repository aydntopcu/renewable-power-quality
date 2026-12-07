"""Post-hoc explanation and fixed simple baselines; original booster is never fitted/saved.
Run from the workspace root. Labels, seeds and source-event settings are not predictors.
"""
from pathlib import Path
import hashlib, json, sys
import numpy as np
import pandas as pd
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from sklearn.tree import DecisionTreeClassifier, export_text, plot_tree
from sklearn.metrics import accuracy_score, f1_score, confusion_matrix
import xgboost as xgb

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT/'work_nov30/results/01_SHAP_and_Baselines'
OUT.mkdir(parents=True, exist_ok=True)
CLS = ['referans','sebeke','yuk','sebeke_yuk']
MAP = dict(zip(CLS, range(4)))
MODEL = ROOT/'audit_nov29/bitirme/Prospective_Test_264_FINAL_20261129_104608/04_Frozen_XGBoost/frozen_selected_model.json'
sha = lambda p: hashlib.sha256(Path(p).read_bytes()).hexdigest()
EXPECTED = 'acbce4588f1c5eb02bfb047b37b25791ff16f706c7d7076456b4c79c2ebc5a41'
assert sha(MODEL) == EXPECTED
booster = xgb.Booster(model_file=MODEL)
booster.set_param({'nthread': 1})
features = booster.feature_names
assert len(features) == 96

def read(p):
    return pd.read_csv(ROOT/p)

event = read('upload/features_event_aligned_2s_344.csv')
dev = read('upload/delta_rms_train_validation_152.csv')
delta_old = read('upload/delta_rms_comparison_192.csv')
assert event.file_name.is_unique and dev.file_name.is_unique and delta_old.file_name.is_unique
base_names = features[:84]
def combine(meta):
    ans = meta.merge(event[['file_name']+base_names],on='file_name',validate='one_to_one',how='left')
    assert np.isfinite(ans[features].to_numpy()).all()
    return ans
development = combine(dev)
old = combine(delta_old)
train = development[development.partition.eq('train')].copy()
assert len(train)==128 and train.group_id.nunique()==32
assert not set(train.file_name)&set(old.file_name)
assert not set(train.group_id)&set(old.group_id)
sets = {'training_descriptive': train,
        'validation_postdevelopment': development[development.partition.eq('validation')].copy()}
for part,g in old.groupby('partition',sort=False):
    sets['old_'+part+'_postdevelopment'] = g.copy()

for stem,tag,n in [('Prospective_Test_264_FINAL_20261129_104608','prospective_264',264),
                   ('Supplementary_Test_148_FINAL_20261129_095007','supplementary_148',148)]:
    d=ROOT/'audit_nov29/bitirme'/stem
    f=next((d/'03_Features').glob('*96_'+str(n)+'.csv'))
    t=pd.read_csv(f)
    assert len(t)==n and t.file_name.is_unique and np.isfinite(t[features]).all().all()
    assert not set(t.file_name)&set(development.file_name)
    assert not set(t.meter_seed)&set(train.meter_seed)
    saved=pd.read_csv(d/'04_Frozen_XGBoost/predictions.csv')
    pred=booster.predict(xgb.DMatrix(t[features])).argmax(axis=1)
    check=t[['file_name']].assign(predicted_label=np.array(CLS)[pred]).merge(
        saved[['file_name','predicted_label']],on='file_name',validate='one_to_one')
    assert check.predicted_label_x.eq(check.predicted_label_y).all()
    t['partition']=tag
    sets[tag]=t

def physical_frame(t):
    return pd.DataFrame({f'mean_{axis}_{period}_delta_pct':t[[f'{axis}_{p}_{period}_delta_pct' for p in 'abc']].mean(axis=1)
                         for axis in ['v','i'] for period in ['early','late']},index=t.index)

def amplitude_frame(t):
    # Absolute minima deliberately retain scale/operating-point dependence.
    return pd.DataFrame({'mean_phase_voltage_min_V': t[[f'v_{p}_rms_min' for p in 'abc']].mean(axis=1),
                         'mean_phase_current_min_A': t[[f'i_{p}_rms_min' for p in 'abc']].mean(axis=1)},index=t.index)

# Fixed depth and leaf count, no validation/test tuning or search.
baselines={}
for name,frame in [('physical_4delta_depth2',physical_frame),('absolute_amplitude_2feature_depth2',amplitude_frame)]:
    tree=DecisionTreeClassifier(max_depth=2,min_samples_leaf=4,random_state=20261130)
    tree.fit(frame(train), train.target_4class.map(MAP))
    baselines[name]=(tree,frame)
    (OUT/f'{name}_rules.txt').write_text(export_text(tree,feature_names=frame(train).columns.tolist()))
    fig,ax=plt.subplots(figsize=(12,5))
    plot_tree(tree,feature_names=frame(train).columns.tolist(),class_names=CLS,filled=True,rounded=True,ax=ax,fontsize=8)
    fig.tight_layout();fig.savefig(OUT/f'{name}_rules.png',dpi=180);fig.savefig(OUT/f'{name}_rules.pdf');plt.close(fig)

metrics=[];predictions=[];additivity=[];importance=[]
def score(t,part,name,pred):
    y=t.target_4class.map(MAP).to_numpy()
    metrics.append(dict(partition=part,method=name,n=len(t),correct=int((y==pred).sum()),
                        accuracy=accuracy_score(y,pred),macro_f1=f1_score(y,pred,labels=range(4),average='macro',zero_division=0)))
    pd.DataFrame(confusion_matrix(y,pred,labels=range(4)),index=CLS,columns=CLS).to_csv(OUT/f'{part}_{name}_confusion.csv')
    for fn,yy,pp in zip(t.file_name,y,pred):
        predictions.append(dict(partition=part,method=name,file_name=fn,actual=CLS[yy],predicted=CLS[pp]))

for part,t in sets.items():
    dm=xgb.DMatrix(t[features])
    probabilities=booster.predict(dm)
    pred=probabilities.argmax(axis=1)
    score(t,part,'frozen_xgboost_96',pred)
    for name,(tree,frame) in baselines.items():
        score(t,part,name,tree.predict(frame(t)))
    # Native exact tree SHAP in raw class-margin space, not probabilities.
    contrib=booster.predict(dm,pred_contribs=True,approx_contribs=False,strict_shape=True)
    margin=booster.predict(dm,output_margin=True,strict_shape=True)
    assert contrib.shape==(len(t),4,97)
    error=float(np.max(np.abs(contrib.sum(axis=2)-margin)))
    assert error<5e-5, error
    additivity.append(dict(partition=part,max_abs_margin_additivity_error=error,n=len(t)))
    np.savez_compressed(OUT/f'{part}_shap_values.npz',values=contrib,features=np.array(features),classes=np.array(CLS),
                        file_name=t.file_name.to_numpy(dtype=str),margins=margin,probabilities=probabilities)
    for k,c in enumerate(CLS):
        for feature,val in zip(features,np.abs(contrib[:,k,:-1]).mean(axis=0)):
            importance.append(dict(partition=part,output_class=c,feature=feature,mean_abs_SHAP=float(val)))
    imp=np.abs(contrib[:,:,:-1]).mean(axis=(0,1)); ix=np.argsort(imp)[-16:]
    fig,ax=plt.subplots(figsize=(9,6))
    ax.barh(np.array(features)[ix],imp[ix],color='#247a91')
    ax.set_xlabel('Mean absolute SHAP contribution (raw class margin)')
    ax.set_title(part.replace('_',' '));ax.grid(axis='x',alpha=.2);fig.tight_layout()
    fig.savefig(OUT/f'{part}_shap_top16.png',dpi=200);fig.savefig(OUT/f'{part}_shap_top16.pdf');plt.close(fig)

M=pd.DataFrame(metrics);M.to_csv(OUT/'baseline_comparison.csv',index=False)
pd.DataFrame(predictions).to_csv(OUT/'baseline_predictions.csv',index=False)
pd.DataFrame(additivity).to_csv(OUT/'SHAP_additivity_checks.csv',index=False)
I=pd.DataFrame(importance);I.to_csv(OUT/'SHAP_importance_by_class.csv',index=False)
def fg(x):
    if '_delta_' in x:return 'Early/late RMS changes (12)'
    if '_haar_' in x:return 'Haar detail energies (36)'
    if '_rms_' in x:return 'RMS statistics (24)'
    return 'FFT harmonic descriptors (24)'
I['feature_group']=I.feature.map(fg)
# Sum feature-wise absolute attributions; not a group Shapley interaction attribution.
G=I.groupby(['partition','output_class','feature_group'],as_index=False).mean_abs_SHAP.sum()
G.to_csv(OUT/'SHAP_feature_group_absolute_sums.csv',index=False)
fig,ax=plt.subplots(figsize=(10,4.8))
for name,group in M[M.partition.isin(['prospective_264','supplementary_148'])].groupby('method'):
    ax.plot(group.partition,group.accuracy,'o-',label=name)
ax.set_ylim(0,1.05);ax.set_ylabel('Accuracy');ax.legend(fontsize=8);ax.grid(alpha=.2);fig.tight_layout()
fig.savefig(OUT/'baseline_comparison.png',dpi=200);fig.savefig(OUT/'baseline_comparison.pdf');plt.close(fig)
assert sha(MODEL)==EXPECTED
meta=dict(model_sha256=EXPECTED,xgboost=xgb.__version__,original_model_retrained=False,
          original_model_file_modified=False,baseline_training_records=128,baseline_training_groups=32,
          baseline_specification='Two depth-2 decision trees, min_samples_leaf=4, no search; post-hoc comparisons.',
          shap='Native exact pred_contribs, raw class margins, additive bias included, no probability attribution.',
          caution='SHAP explains this fitted model, not physical causality. Baselines are post-hoc and do not establish amplitude independence.',
          sources={str(p.relative_to(ROOT)):sha(p) for p in [MODEL,ROOT/'upload/features_event_aligned_2s_344.csv',
             ROOT/'upload/delta_rms_train_validation_152.csv',ROOT/'upload/delta_rms_comparison_192.csv']})
(OUT/'analysis_metadata.json').write_text(json.dumps(meta,indent=2))
print(M.to_string(index=False))
print('TOP SHAP:',I[I.partition.eq('prospective_264')].groupby('feature').mean_abs_SHAP.mean().sort_values(ascending=False).head(8).to_string())
print('OUTPUT:',OUT)
