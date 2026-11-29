import sys, hashlib, json
from pathlib import Path
import numpy as np
import pandas as pd
import xgboost as xgb
from sklearn.metrics import accuracy_score, f1_score, precision_score, recall_score, confusion_matrix, classification_report
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt

out, model_path, final = map(Path, sys.argv[1:4])
classes = ['referans','sebeke','yuk','sebeke_yuk']
expected_hash = 'acbce4588f1c5eb02bfb047b37b25791ff16f706c7d7076456b4c79c2ebc5a41'
assert hashlib.sha256(model_path.read_bytes()).hexdigest() == expected_hash

df = pd.read_csv(out/'noise_sweep_features.csv')
names = pd.read_csv(out/'feature_names.csv')['feature'].tolist()
old = pd.read_csv(final/'04_Frozen_XGBoost/predictions.csv')
old_f = pd.read_csv(final/'03_Features/prospective_features_96_264.csv')

assert len(df) == 1320 and len(names) == 96
assert len(old) == len(old_f) == 264
assert np.isfinite(df[names].to_numpy()).all()
assert not df.duplicated(['file_name','snr_db']).any()

model = xgb.XGBClassifier()
model.load_model(str(model_path))
assert model.get_booster().feature_names == names
assert np.array_equal(model.classes_, np.arange(4))

levels = [np.inf,40,30,20,10]
assert set(df.snr_db.unique()) == set(levels)

baseline = df[np.isinf(df.snr_db)].set_index('file_name').sort_index()
old_f = old_f.set_index('file_name').sort_index()
old = old.set_index('file_name').sort_index()
assert baseline.index.equals(old.index)
assert baseline.index.equals(old_f.index)
assert baseline.target_4class.equals(old.target_4class)

a = baseline[names].to_numpy()
b = old_f[names].to_numpy()
np.testing.assert_allclose(a,b,rtol=1e-8,atol=1e-10)
print('Baseline feature equivalence: PASS')
print('Maximum absolute feature difference:',np.max(np.abs(a-b)))

snr_check = pd.read_csv(out/'achieved_snr.csv')
snr_cols = [c for c in snr_check if c.endswith('_achieved_snr_db')]
assert len(snr_cols) == 6
finite = np.isfinite(snr_check.snr_db)
snr_error = np.max(np.abs(snr_check.loc[finite,snr_cols].to_numpy()-snr_check.loc[finite,'snr_db'].to_numpy()[:,None]))
assert snr_error < 1e-6
print('Maximum added-noise SNR error:',snr_error)

results = []
class_results = []
severity_results = []
predictions = []
matrices = []

for level in levels:
    sub = df[df.snr_db == level].copy()
    assert len(sub) == 264
    assert sub.target_4class.value_counts().reindex(classes).eq(66).all()
    label = 'baseline' if np.isinf(level) else str(int(level))+'dB'
    prob = model.predict_proba(sub[names])
    pred = np.asarray(classes)[prob.argmax(axis=1)]
    true = sub.target_4class.to_numpy()
    sub['predicted_label'] = pred
    sub['correct'] = pred == true
    sub['condition'] = label
    for j,c in enumerate(classes):
        sub['prob_'+c] = prob[:,j]

    if np.isinf(level):
        check = sub.set_index('file_name').sort_index()
        assert check.predicted_label.equals(old.predicted_label)
        assert int(check.correct.sum()) == 252
        np.testing.assert_allclose(check[['prob_'+c for c in classes]],old[['prob_'+c for c in classes]],rtol=1e-5,atol=1e-7)
        print('Baseline predictions and probabilities: PASS')

    results.append(dict(condition=label,n=len(sub),correct=int(sub.correct.sum()),accuracy=accuracy_score(true,pred),macro_f1=f1_score(true,pred,labels=classes,average='macro',zero_division=0),macro_precision=precision_score(true,pred,labels=classes,average='macro',zero_division=0),macro_recall=recall_score(true,pred,labels=classes,average='macro',zero_division=0)))

    report = classification_report(true,pred,labels=classes,output_dict=True,zero_division=0)
    for c in classes:
        class_results.append(dict(condition=label,physical_class=c,**report[c]))

    for depth,g in sub.groupby('source_drop_pu'):
        severity_results.append(dict(condition=label,source_drop_pu=depth,n=len(g),correct=int(g.correct.sum()),accuracy=g.correct.mean(),macro_f1=f1_score(g.target_4class,g.predicted_label,labels=classes,average='macro',zero_division=0)))

    cm = confusion_matrix(true,pred,labels=classes)
    matrices.append(cm)
    pd.DataFrame(cm,index=classes,columns=classes).to_csv(out/('confusion_'+label+'.csv'))
    predictions.append(sub.drop(columns=names))

R = pd.DataFrame(results)
R['accuracy_drop_pp'] = 100*(R.accuracy.iloc[0]-R.accuracy)
R.to_csv(out/'noise_sweep_summary.csv',index=False)
pd.DataFrame(class_results).to_csv(out/'class_metrics.csv',index=False)
pd.DataFrame(severity_results).to_csv(out/'severity_metrics.csv',index=False)
pd.concat(predictions,ignore_index=True).to_csv(out/'noise_sweep_predictions.csv',index=False)

fig,ax = plt.subplots(figsize=(8,5))
ax.plot(R.condition,100*R.accuracy,'o-',label='Accuracy')
ax.plot(R.condition,100*R.macro_f1,'s--',label='Macro-F1')
ax.set(xlabel='Added noise condition',ylabel='Performance (%)',ylim=(0,105),title='Frozen XGBoost: noise robustness')
ax.grid(alpha=.25)
ax.legend()
fig.tight_layout()
fig.savefig(out/'noise_sweep_performance.png',dpi=300)
fig.savefig(out/'noise_sweep_performance.pdf')
plt.close(fig)

metadata = dict(model_sha256=expected_hash,xgboost_version=xgb.__version__,numpy_version=np.__version__,baseline_feature_max_abs_difference=float(np.max(np.abs(a-b))),maximum_snr_error_db=float(snr_error),baseline_prediction_match=True,model_retrained=False)
(out/'evaluation_metadata.json').write_text(json.dumps(metadata,indent=2))

print('\n===== NOISE SWEEP RESULTS =====')
print(R.to_string(index=False))
print('\n===== CLASS METRICS =====')
print(pd.DataFrame(class_results).to_string(index=False))
print('\n===== SEVERITY METRICS =====')
print(pd.DataFrame(severity_results).to_string(index=False))
print('\nRESULTS:',out)
