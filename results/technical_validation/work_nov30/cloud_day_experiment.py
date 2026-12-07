"""Separate four-CAUSE experiment; does not modify the frozen four-CONDITION booster.
Cloud-only chronological source-day holdout, existing non-cloud split retained.
The two cloud test days give n=2: report support and do not claim field/day-wide accuracy.
"""
from pathlib import Path
import hashlib,json,zipfile
import numpy as np
import pandas as pd
import h5py
import xgboost as xgb
from sklearn.tree import DecisionTreeClassifier,export_text
from sklearn.metrics import accuracy_score,f1_score,confusion_matrix,classification_report
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'work_nov30/results/02_Cloud_Source_Day_Experiment';OUT.mkdir(parents=True,exist_ok=True)
F=pd.read_csv(ROOT/'upload/features_full_10s_727.csv')
CLASSES=['sebeke_cukuru','yuk_adimi','ruzgar_turbulansi','bulut'];M={s:i for i,s in enumerate(CLASSES)}
feat=[c for c in F if c.startswith(('v_a_','v_b_','v_c_','i_a_','i_b_','i_c_'))]
assert len(feat)==84
sha=lambda f:hashlib.sha256(Path(f).read_bytes()).hexdigest()
meta=[]
for f in sorted((ROOT/'work_nov30/raw_available').glob('bulut_*.mat')):
    with h5py.File(f,'r') as h:
        day=''.join(chr(int(c)) for c in h['girdiBilgisi/gun'][()].ravel())
        v=h['sonuc/kayit/V_sag/x'][()].T;t=h['sonuc/kayit/V_sag/t'][()].ravel()
        current=h['sonuc/kayit/pq_IPCC/x'][()].T
        assert v.shape==current.shape==(128000,3)
        assert np.isfinite(v).all() and np.isfinite(current).all()
        assert np.max(np.abs(np.diff(t)-1/12800))<1e-10
        ir=h['olay/isinim'][()][1]
        meta.append(dict(file_name=f.name,source_day=day,station=int(h['girdiBilgisi/istasyon'][()].item()),
            source_time_hst=float(h['girdiBilgisi/hst'][()].item()),irradiance_min=float(ir.min()),
            irradiance_max=float(ir.max()),irradiance_exceeds_1000=bool((ir>1000).any()),
            raw_sha256=sha(f)))
if meta:
    P=pd.DataFrame(meta)
else:
    # Reproduction without redistributing the large MAT archive: retain the
    # manifest verified against raw MATs in the original execution. This path
    # does not claim to repeat the raw waveform integrity checks.
    P=pd.read_csv(OUT/'cloud_source_day_manifest.csv',dtype={'source_day':str})
assert len(P)==12 and P.source_day.nunique()==12
P['source_day']=P.source_day.astype(str)
days=sorted(P.source_day.unique());P['partition']=P.source_day.map({d:'train' if i<8 else 'validation' if i<10 else 'test' for i,d in enumerate(days)})
P.to_csv(OUT/'cloud_source_day_manifest.csv',index=False)
noncloud=F[F.family.eq('veri_seti')&F.stored_label.isin(CLASSES[:3])].copy()
assert len(noncloud)==180
noncloud['partition']='train'
for part in ['validation','test']:
    names=pd.read_csv(ROOT/f'work_nov30/initial_ml/ilk_xgb_sonuclari/{part}_predictions.csv').run_id+'.mat'
    assert len(names)==27 and set(names)<=set(noncloud.file_name)
    noncloud.loc[noncloud.file_name.isin(names),'partition']=part
noncloud['source_day']='not_applicable_fixed_irradiance'
cloud=F[F.family.eq('veri_seti')&F.stored_label.eq('bulut')].merge(P,on='file_name',validate='one_to_one')
assert len(cloud)==12
D=pd.concat([noncloud,cloud],ignore_index=True)
assert len(D)==192 and D.file_name.is_unique and np.isfinite(D[feat]).all().all()
for a,b in [('train','validation'),('train','test'),('validation','test')]:
    aa=set(D.loc[D.partition.eq(a)&D.stored_label.eq('bulut'),'source_day'])
    bb=set(D.loc[D.partition.eq(b)&D.stored_label.eq('bulut'),'source_day']);assert not aa&bb
D.to_csv(OUT/'experiment_partition_and_features.csv',index=False)
train=D[D.partition.eq('train')];assert len(train)==134
counts=train.stored_label.value_counts();weights=train.stored_label.map(lambda x:len(train)/(4*counts[x])).to_numpy()
params=dict(objective='multi:softprob',num_class=4,max_depth=3,eta=.05,tree_method='hist',seed=20261130,nthread=1)
booster=xgb.train(params,xgb.DMatrix(train[feat],label=train.stored_label.map(M),weight=weights),num_boost_round=100)
booster.save_model(OUT/'new_cloud_four_cause_model.json')
basecols=[f'{axis}_{phase}_rms_{stat}' for axis in ['v','i'] for phase in 'abc' for stat in ['median','std']]
baseline=DecisionTreeClassifier(max_depth=3,min_samples_leaf=2,class_weight='balanced',random_state=20261130)
baseline.fit(train[basecols],train.stored_label.map(M))
(OUT/'rms_baseline_rules.txt').write_text(export_text(baseline,feature_names=basecols))
metrics=[];predrows=[]
def evaluate(T,tag):
    y=T.stored_label.map(M).to_numpy();support=sorted(np.unique(y))
    for name,pred in [('new_four_cause_xgboost',booster.predict(xgb.DMatrix(T[feat])).argmax(axis=1)),
                      ('simple_rms_tree_depth3',baseline.predict(T[basecols]))]:
        cm=confusion_matrix(y,pred,labels=range(4))
        metrics.append(dict(dataset=tag,method=name,n=len(T),correct=int((y==pred).sum()),accuracy=accuracy_score(y,pred),
            macro_f1_present_true_classes=f1_score(y,pred,labels=support,average='macro',zero_division=0),
            cloud_support=int((y==3).sum()),cloud_correct=int(((y==3)&(pred==3)).sum())))
        pd.DataFrame(cm,index=CLASSES,columns=CLASSES).to_csv(OUT/f'{tag}_{name}_confusion.csv')
        for fn,yy,pp in zip(T.file_name,y,pred):predrows.append(dict(dataset=tag,method=name,file_name=fn,actual=CLASSES[yy],predicted=CLASSES[pp]))
        if tag in ['validation','test']:
            fig,ax=plt.subplots(figsize=(7,5));ax.imshow(cm,cmap='Blues');ax.set_xticks(range(4),CLASSES,rotation=25,ha='right');ax.set_yticks(range(4),CLASSES)
            for (i,j),v in np.ndenumerate(cm):ax.text(j,i,str(v),ha='center',va='center',color='white' if v>cm.max()/2 else 'black')
            ax.set_xlabel('Predicted');ax.set_ylabel('Actual');ax.set_title(f'{tag}: {name}');fig.tight_layout();fig.savefig(OUT/f'{tag}_{name}_confusion.png',dpi=180);fig.savefig(OUT/f'{tag}_{name}_confusion.pdf');plt.close(fig)
for part,T in D.groupby('partition'):evaluate(T,part)
# Existing old groups: evaluate only causes actually represented in the model.
alias={'sebeke':'sebeke_cukuru','yuk':'yuk_adimi'}
external=F[F.family.isin(['gece_hafif_olay_testi','kontrollu_cukur','kontrollu_cukur_yuk_tekrari','ruzgar_hiz_testi','calisma_noktasi_testi_80'])].copy()
external['stored_label']=external.stored_label.replace(alias)
external=external[external.stored_label.isin(CLASSES[:3])]
assert not set(external.file_name)&set(D.file_name)
for fam,T in external.groupby('family'):evaluate(T,'old_generalisation_'+fam)
pd.DataFrame(metrics).to_csv(OUT/'cloud_experiment_metrics.csv',index=False)
pd.DataFrame(predrows).to_csv(OUT/'cloud_experiment_predictions.csv',index=False)
pd.crosstab(D.partition,D.stored_label).to_csv(OUT/'class_support_by_partition.csv')
info=dict(classes=CLASSES,features=feat,training_records=len(train),parameters=params,boost_rounds=100,
    class_weights='Inverse training-class frequency; training labels only.',
    split='Cloud days chronological: July 1-8 train, July 9-10 validation, July 11-12 test, station 10. Non-cloud original random run split retained.',
    protocol_limit='This is cloud-source-day holdout, not a full all-class field-day split. Fixed-irradiance non-cloud runs have no Oahu source day.',
    caveats=['Only 12 measured-input cloud records, one per day; cloud test support is two.',
             'Previously inspected data reused: exploratory post-hoc extension, not a newly blinded confirmation experiment.',
             'No normal/reference or combined-event class; separate from frozen reference/grid/load/combined model.',
             'Full 10 s features; no common inferred onset claimed for Oahu clouds.',
             'Records above documented irradiance range are stress-case model evaluations, not validated PV operation.',
             'Old external groups do not supply any independent positive cloud cases.'],
    input_sha256={str(ROOT/'upload/features_full_10s_727.csv'):sha(ROOT/'upload/features_full_10s_727.csv')})
(OUT/'experiment_info.json').write_text(json.dumps(info,indent=2))
print(pd.DataFrame(metrics).to_string(index=False));print('DAYS:',P[['file_name','source_day','partition','irradiance_max']].to_string(index=False))
