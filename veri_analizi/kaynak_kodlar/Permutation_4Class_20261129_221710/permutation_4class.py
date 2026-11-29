import sys, json, hashlib, shutil, importlib.util
from pathlib import Path
import numpy as np
import pandas as pd
import xgboost as xgb
import sklearn
from sklearn.metrics import accuracy_score, f1_score
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt

out, root, event_path, base = map(Path, sys.argv[1:5])
source = root/'bitirme_degisim_cv.py'
info = json.loads((root/'experiment_info.json').read_text())
delta_path = root.parent/'delta_rms_train_validation_152.csv'
plan_path = base/'partition_plan_727.csv'
diag_path = root.parent/'delta_rms_diagnostics_152.csv'

def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()

assert sha(source) == info['code_sha256']
for p in [delta_path,event_path,plan_path,diag_path]:
    assert sha(p) == info['input_sha256'][p.name], str(p)
assert xgb.__version__ == info['xgboost']
assert sklearn.__version__ == info['sklearn']
assert np.__version__ == info['numpy']
assert pd.__version__ == info['pandas']
assert info['selected_feature_set'] == 'combined_96'
print('Original source, input hashes and versions: PASS',flush=True)

spec = importlib.util.spec_from_file_location('original_cv',source)
original = importlib.util.module_from_spec(spec)
spec.loader.exec_module(original)

p, sets, folds, _ = original.load_development(delta_path,event_path,plan_path)
train = p.partition.eq('train')
p = p.loc[train].reset_index(drop=True)
X = sets['combined_96'].loc[train].reset_index(drop=True)
folds = folds.loc[train].astype(int).to_numpy()
classes = info['classes']
y = p.target_4class.map({c:i for i,c in enumerate(classes)}).to_numpy(dtype=int)
params = info['parameters']

assert X.shape == (128,96)
assert p.group_id.nunique() == 32
assert p.groupby('group_id').size().eq(4).all()
assert p.groupby('group_id').target_4class.nunique().eq(4).all()
assert np.isfinite(X.to_numpy()).all()

saved = pd.read_csv(root/'cv_folds_used.csv').set_index('file_name').loc[p.file_name]
assert np.array_equal(saved.cv_fold.to_numpy(),folds)
assert np.array_equal(saved.group_id.to_numpy(),p.group_id.to_numpy())
assert np.array_equal(saved.target_4class.to_numpy(),p.target_4class.to_numpy())

for k in range(1,5):
    fit = folds != k
    held = folds == k
    assert fit.sum() == 96 and held.sum() == 32
    assert not set(p.loc[fit,'group_id']) & set(p.loc[held,'group_id'])

print('Original grouped CV folds: PASS',flush=True)

def evaluate(labels):
    scores = []
    accuracies = []
    oof = np.full(128,-1,dtype=int)
    for k in range(1,5):
        fit = folds != k
        held = folds == k
        model = xgb.XGBClassifier(**params)
        model.fit(X.loc[fit],labels[fit])
        pred = model.predict(X.loc[held]).astype(int)
        oof[held] = pred
        scores.append(f1_score(labels[held],pred,labels=list(range(4)),average='macro',zero_division=0))
        accuracies.append(accuracy_score(labels[held],pred))
    assert (oof >= 0).all()
    return scores, accuracies, oof

observed, observed_acc, observed_oof = evaluate(y)
observed_mean = float(np.mean(observed))
old = pd.read_csv(root/'cv_fold_metrics.csv')
old = old[old.feature_set.eq('combined_96')].sort_values('fold')
np.testing.assert_allclose(observed,old.macro_f1,rtol=0,atol=1e-12)
np.testing.assert_allclose(observed_acc,old.accuracy,rtol=0,atol=1e-12)

old_oof = pd.read_csv(root/'cv_oof_predictions.csv')
old_oof = old_oof[old_oof.feature_set.eq('combined_96')].set_index('file_name').loc[p.file_name]
assert np.array_equal(np.asarray(classes)[observed_oof],old_oof.predicted_label.to_numpy())

print('Original CV reproduction: PASS',flush=True)
print('Observed mean CV Macro-F1:',observed_mean,flush=True)

pd.DataFrame({'fold':range(1,5),'macro_f1':observed,'accuracy':observed_acc}).to_csv(out/'observed_fold_metrics.csv',index=False)

groups = [np.asarray(ids) for ids in p.groupby('group_id',sort=True).indices.values()]
rng = np.random.default_rng(20261129)
B = 199
records = []
permuted_labels = []

for b in range(1,B+1):
    yp = y.copy()
    for ids in groups:
        yp[ids] = rng.permutation(y[ids])
        assert np.array_equal(np.sort(yp[ids]),np.arange(4))
    scores, acc, _ = evaluate(yp)
    records.append(dict(permutation=b,mean_fold_macro_f1=float(np.mean(scores)),mean_fold_accuracy=float(np.mean(acc)),fold1_f1=scores[0],fold2_f1=scores[1],fold3_f1=scores[2],fold4_f1=scores[3]))
    permuted_labels.append(yp.copy())
    if b % 10 == 0 or b == B:
        print(f'Permutation {b}/{B}',flush=True)

R = pd.DataFrame(records)
R.to_csv(out/'permutation_results.csv',index=False)
null = R.mean_fold_macro_f1.to_numpy()
exceed = int(np.sum(null >= observed_mean))
pvalue = (1+exceed)/(B+1)

summary = dict(n_permutations=B,n_training_records=128,n_groups=32,n_features=96,n_folds=4,permutation_seed=20261129,observed_mean_fold_macro_f1=observed_mean,null_mean=float(null.mean()),null_sd=float(null.std(ddof=1)),null_median=float(np.median(null)),null_p95=float(np.quantile(null,.95)),null_max=float(null.max()),n_null_ge_observed=exceed,corrected_p_value=pvalue,permutation_scheme='Independent label permutation within each matched quartet; both fit and held-out labels permuted consistently',feature_selection_repeated=False,validation_or_test_evaluated=False)

(out/'permutation_summary.json').write_text(json.dumps(summary,indent=2))
pd.DataFrame([summary]).to_csv(out/'permutation_summary.csv',index=False)

L = p[['file_name','group_id','target_4class']].copy()
L['cv_fold'] = folds
L.to_csv(out/'training_records_used.csv',index=False)
pd.DataFrame(np.asarray(permuted_labels).T,index=p.file_name,columns=[f'perm_{b:03d}' for b in range(1,B+1)]).to_csv(out/'permuted_labels.csv')

fig,ax = plt.subplots(figsize=(8,5))
ax.hist(null,bins=20,edgecolor='black',alpha=.75,label='Permuted labels')
ax.axvline(observed_mean,color='red',linestyle='--',linewidth=2,label=f'Observed: {observed_mean:.4f}')
ax.set(xlabel='Mean four-fold Macro-F1',ylabel='Frequency',title=f'Within-group label permutation (p={pvalue:.4f})',xlim=(0,1.02))
ax.legend()
fig.tight_layout()
fig.savefig(out/'permutation_distribution.png',dpi=300)
fig.savefig(out/'permutation_distribution.pdf')
plt.close(fig)

for q in [source,root/'experiment_info.json',root/'cv_folds_used.csv',root/'cv_fold_metrics.csv']:
    shutil.copy2(q,out/q.name)

print('\n===== PERMUTATION RESULTS =====',flush=True)
print(json.dumps(summary,indent=2),flush=True)
print('RESULTS:',out,flush=True)
