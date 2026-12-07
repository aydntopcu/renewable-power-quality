"""Directly address the supervisor's original n=27 perfect-score question."""
from pathlib import Path
import json,zipfile,hashlib
import numpy as np,pandas as pd,xgboost as xgb
from sklearn.tree import DecisionTreeClassifier,export_text
from sklearn.metrics import accuracy_score,f1_score,confusion_matrix
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'work_nov30/results/07_Initial_and_Cloud_Explanations';OUT.mkdir(parents=True,exist_ok=True)
F=pd.read_csv(ROOT/'upload/features_full_10s_727.csv');orig=ROOT/'work_nov30/initial_ml/ilk_xgb_sonuclari'
modelpath=orig/'xgb_model.json';m=xgb.Booster(model_file=modelpath);m.set_param({'nthread':1});features=m.feature_names
D=F[F.family.eq('veri_seti')&F.stored_label.isin(['sebeke_cukuru','yuk_adimi','ruzgar_turbulansi'])].copy();assert len(D)==180
D['partition']='train';mapping={}
for part in ['test','validation']:
    saved=pd.read_csv(orig/f'{part}_predictions.csv');saved['file_name']=saved.run_id+'.mat'
    T=saved.merge(D[['file_name']+features],on='file_name',validate='one_to_one');assert len(T)==27
    indices=m.predict(xgb.DMatrix(T[features])).argmax(axis=1)
    for k in range(3):
        lab=T.loc[indices==k,'predicted_label'].unique();assert len(lab)==1
        if k in mapping:assert mapping[k]==lab[0]
        mapping[k]=str(lab[0])
    D.loc[D.file_name.isin(saved.file_name),'partition']=part
assert len(set(mapping.values()))==3
classes=[mapping[k] for k in range(3)];toidx={v:k for k,v in mapping.items()}
train=D[D.partition.eq('train')];assert len(train)==126
# A deliberately small absolute-RMS baseline, same initial training partition.
cols=[f'{a}_{p}_rms_{s}' for a in ['v','i'] for p in 'abc' for s in ['median','std']]
tree=DecisionTreeClassifier(max_depth=2,min_samples_leaf=4,random_state=20261130)
tree.fit(train[cols],train.stored_label.map(toidx))
(OUT/'initial_absolute_RMS_baseline_rules.txt').write_text(export_text(tree,feature_names=cols))
metrics=[];importance=[];checks=[]
def explain(model,T,features,classes,tag):
    dm=xgb.DMatrix(T[features]);phi=model.predict(dm,pred_contribs=True,approx_contribs=False,strict_shape=True)
    margin=model.predict(dm,output_margin=True,strict_shape=True)
    err=float(np.max(np.abs(phi.sum(axis=2)-margin)));assert err<5e-5
    checks.append(dict(model_evaluation=tag,max_abs_margin_additivity_error=err,n=len(T)))
    imp=np.abs(phi[:,:,:-1]).mean(axis=(0,1));idx=np.argsort(imp)[-14:]
    for k,c in enumerate(classes):
        for name,value in zip(features,np.abs(phi[:,k,:-1]).mean(axis=0)):
            importance.append(dict(model_evaluation=tag,output_class=c,feature=name,mean_abs_SHAP=float(value)))
    np.savez_compressed(OUT/f'{tag}_SHAP.npz',values=phi,margins=margin,file_name=T.file_name.to_numpy(dtype=str),features=np.array(features),classes=np.array(classes))
    fig,ax=plt.subplots(figsize=(9,6));ax.barh(np.array(features)[idx],imp[idx],color='#247a91');ax.set_xlabel('Mean absolute SHAP (raw class margin)');ax.set_title(tag.replace('_',' '));ax.grid(axis='x',alpha=.2);fig.tight_layout();fig.savefig(OUT/f'{tag}_SHAP_top14.png',dpi=180);fig.savefig(OUT/f'{tag}_SHAP_top14.pdf');plt.close(fig)
for part,T in D.groupby('partition'):
    pred=m.predict(xgb.DMatrix(T[features])).argmax(axis=1);y=T.stored_label.map(toidx).to_numpy()
    for name,pp in [('saved_initial_XGBoost',pred),('absolute_RMS_depth2_tree',tree.predict(T[cols]))]:
        metrics.append(dict(experiment='initial_three_cause',partition=part,method=name,n=len(T),correct=int((y==pp).sum()),accuracy=accuracy_score(y,pp),macro_f1=f1_score(y,pp,average='macro')))
        pd.DataFrame(confusion_matrix(y,pp,labels=range(3)),index=classes,columns=classes).to_csv(OUT/f'initial_{part}_{name}_confusion.csv')
    if part in ['train','test']:explain(m,T,features,classes,'initial_three_cause_'+part)

cloudout=ROOT/'work_nov30/results/02_Cloud_Source_Day_Experiment'
cm=xgb.Booster(model_file=cloudout/'new_cloud_four_cause_model.json');cm.set_param({'nthread':1})
CF=pd.read_csv(cloudout/'experiment_partition_and_features.csv')
cc=json.loads((cloudout/'experiment_info.json').read_text())['classes']
for part in ['train','test']:explain(cm,CF[CF.partition.eq(part)],cm.feature_names,cc,'cloud_four_cause_'+part)

# Direct physical baseline for the ORIGINAL 24-run binary severity holdout.
with zipfile.ZipFile(ROOT/'upload/tp87cdee58_bb56_43a9_a08a_547600bbc218_detektor.zip') as z:
    det=pd.read_csv(z.open('detector_record_summary_727.csv'))
saved=pd.read_csv(orig/'binary_mild_event_test_predictions.csv');saved['file_name']=saved.run_id+'.mat'
B=saved.merge(det[['file_name','sag_count']],on='file_name',validate='one_to_one');assert len(B)==24
B['detector_rule_prediction']=np.where(B.sag_count>0,'sebeke_cukuru','yuk_adimi')
B['detector_rule_correct']=B.cause_label.eq(B.detector_rule_prediction)
B.to_csv(OUT/'original_24_holdout_detector_baseline_predictions.csv',index=False)
for name,pred in [('saved_binary_XGBoost',B.predicted_label),('physical_sag_flag_rule',B.detector_rule_prediction)]:
    metrics.append(dict(experiment='original_binary_severity_holdout',partition='test',method=name,n=24,
        correct=int(B.cause_label.eq(pred).sum()),accuracy=accuracy_score(B.cause_label,pred),macro_f1=f1_score(B.cause_label,pred,average='macro')))
pd.DataFrame(metrics).to_csv(OUT/'direct_supervisor_baseline_comparisons.csv',index=False)
pd.DataFrame(importance).to_csv(OUT/'SHAP_initial_and_cloud_by_class.csv',index=False)
pd.DataFrame(checks).to_csv(OUT/'SHAP_additivity_checks.csv',index=False)
info=dict(initial_class_index_mapping=mapping,mapping_source='Decoded from saved original prediction labels; checked consistently on both saved partitions. No label/predictor fitting.',
    initial_model_sha256=hashlib.sha256(modelpath.read_bytes()).hexdigest(),initial_XGBoost_refitted=False,
    baseline_training='126 original training runs; fixed depth 2, leaf size 4, absolute RMS median/std features only.',
    binary_rule='sag_count > 0 -> upstream voltage reduction; otherwise P/Q load. No fitted threshold. Only valid for this two-scenario comparison.',
    caution='Post-hoc comparisons. Good baseline performance does not prove universal cause identification. Sag detector labels are not independent field ground truth.')
(OUT/'analysis_metadata.json').write_text(json.dumps(info,indent=2));print(pd.DataFrame(metrics).to_string(index=False))
