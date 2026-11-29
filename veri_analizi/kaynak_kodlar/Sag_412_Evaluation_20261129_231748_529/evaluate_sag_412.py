import sys, json, hashlib, shutil
from pathlib import Path
import numpy as np
import pandas as pd
import xgboost as xgb
from sklearn.metrics import accuracy_score, f1_score, confusion_matrix
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt

out, root = map(Path,sys.argv[1:3])
E = pd.read_csv(out/'evaluation_data.csv')
T = pd.read_csv(root/'training_data_used.csv')
info = json.loads((root/'experiment_info.json').read_text())

assert len(E) == 412
assert E.file_name.is_unique
assert not set(E.file_name) & set(T.file_name)
assert not set(E.group_id) & set(T.group_id)
assert not E.partition.eq('train').any()
assert E.group_id.nunique() == 103
assert E.sag_label.sum() == 136
assert set(E.partition) == {'prospective_264','supplementary_148'}
assert E.groupby('partition').size().to_dict() == {'prospective_264':264,'supplementary_148':148}
assert E.groupby('partition').sag_label.sum().to_dict() == {'prospective_264':88,'supplementary_148':48}
assert not set(E.loc[E.partition.eq('prospective_264'),'group_id']) & set(E.loc[E.partition.eq('supplementary_148'),'group_id'])

def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()

assert sha(root/'training_data_used.csv') == info['training_sha256']

rows = []
predictions = []
cause_rows = []
hashes = {}

for name,cols in info['feature_sets'].items():
    path = root/f'{name}_model.json'
    hashes[name] = sha(path)
    expected_hashes = {
        'full_84':'9fbefb10c61f386d665b19c2f3ebf2dacd17b045d7b15f1d55fcb98f44f86a39',
        'without_voltage_rms_min_81':'9355d6d42289025270381fa845396aad987c1296dfe67aa9389239be87ea0e19'
    }
    assert hashes[name] == expected_hashes[name], 'Frozen model hash mismatch'
    print(name, 'SHA256 PASS', flush=True)
    model = xgb.XGBClassifier()
    model.load_model(path)
    assert model.get_booster().feature_names == cols
    X = E[cols].astype(float)
    assert np.isfinite(X.to_numpy()).all()
    pred = model.predict(X).astype(int)
    prob = model.predict_proba(X)[:,1]

    Q = E[['file_name','group_id','stored_label','partition','sag_label','source_drop_pu','source_duration_s']].copy()
    Q['feature_set'] = name
    Q['prediction'] = pred
    Q['sag_probability'] = prob
    Q['correct'] = Q.sag_label == Q.prediction
    predictions.append(Q)

    for part,G in Q.groupby('partition',sort=True):
        y = G.sag_label.to_numpy(dtype=int)
        p = G.prediction.to_numpy(dtype=int)
        cm = confusion_matrix(y,p,labels=[0,1])
        tn,fp,fn,tp = cm.ravel()
        both = len(np.unique(y)) == 2
        rows.append(dict(feature_set=name,partition=part,n=len(G),n_sag=int(y.sum()),n_no_sag=int((y==0).sum()),correct=int((y==p).sum()),accuracy=accuracy_score(y,p),macro_f1=f1_score(y,p,labels=[0,1],average='macro',zero_division=0) if both else np.nan,sag_recall=tp/(tp+fn) if tp+fn else np.nan,specificity=tn/(tn+fp) if tn+fp else np.nan,TN=tn,FP=fp,FN=fn,TP=tp))

        pd.DataFrame(cm,index=['no_sag','sag'],columns=['no_sag','sag']).to_csv(out/f'{name}_{part}_confusion.csv')

        for cause,H in G.groupby('stored_label'):
            cause_rows.append(dict(feature_set=name,partition=part,cause=cause,n=len(H),true_sag=int(H.sag_label.sum()),predicted_sag=int(H.prediction.sum()),correct=int(H.correct.sum()),accuracy=float(H.correct.mean())))

    assert sha(path) == hashes[name]
    shutil.copy2(path,out/path.name)

R = pd.DataFrame(rows)
R['sag_precision'] = R.TP / (R.TP + R.FP).replace(0,np.nan)
C = pd.DataFrame(cause_rows)
R.to_csv(out/'evaluation_summary.csv',index=False)
C.to_csv(out/'cause_conditioned_results.csv',index=False)
pd.concat(predictions,ignore_index=True).to_csv(out/'evaluation_predictions.csv',index=False)

fig,ax = plt.subplots(figsize=(10,5))
R.pivot(index='partition',columns='feature_set',values='accuracy').plot.bar(ax=ax)
ax.set_ylim(0,1.05)
ax.set_ylabel('Accuracy')
ax.set_xlabel('Evaluation partition')
ax.set_title('Frozen binary sag classifiers')
plt.xticks(rotation=25,ha='right')
fig.tight_layout()
fig.savefig(out/'evaluation_accuracy.png',dpi=300)
fig.savefig(out/'evaluation_accuracy.pdf')
plt.close(fig)

meta = dict(task='Detector-derived sag classification',training_records=128,evaluation_records=412,model_hashes=hashes,model_retraining=False,threshold_tuning=False,independent_ground_truth=False,macro_f1_single_class_partition='not reported',evaluation_sha256=sha(out/'evaluation_data.csv'))
(out/'evaluation_metadata.json').write_text(json.dumps(meta,indent=2))

print('\n===== FROZEN MODEL EVALUATION =====',flush=True)
print(R.to_string(index=False),flush=True)
print('\n===== NEW RECORDS BY CAUSE =====',flush=True)
print(C.to_string(index=False),flush=True)
print('\nRESULTS:',out,flush=True)
