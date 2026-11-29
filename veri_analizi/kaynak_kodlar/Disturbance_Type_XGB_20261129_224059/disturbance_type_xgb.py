import sys, json, shutil, hashlib
from pathlib import Path
import numpy as np
import pandas as pd
import xgboost as xgb
from sklearn.metrics import accuracy_score, f1_score, precision_score, recall_score, confusion_matrix
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt

out = Path(sys.argv[1])
root = Path(sys.argv[2])
T = pd.read_csv(out/'training_data_used.csv')
info = json.loads((root/'experiment_info.json').read_text())
params = info['parameters'].copy()
params['objective'] = 'binary:logistic'

features = T.columns[6:90].tolist()
assert len(features) == 84
assert len(T) == 128
assert T.group_id.nunique() == 32
assert T.file_name.is_unique
assert T.groupby('group_id').cv_fold.nunique().eq(1).all()
assert T.groupby('group_id').sag_label.sum().eq(2).all()

y = T.sag_label.to_numpy(dtype=int)
folds = T.cv_fold.to_numpy(dtype=int)
assert np.bincount(y).tolist() == [64,64]

excluded = ['v_a_rms_min','v_b_rms_min','v_c_rms_min']
assert all(c in features for c in excluded)

sets = {
    'full_84': features,
    'without_voltage_rms_min_81': [c for c in features if c not in excluded]
}

records = []
summaries = []
predictions = []

for name, cols in sets.items():
    X = T[cols].astype(float)
    assert np.isfinite(X.to_numpy()).all()
    oof = np.full(len(T),-1,dtype=int)
    prob = np.full(len(T),np.nan)
    fold_f1 = []

    for k in range(1,5):
        fit = folds != k
        held = folds == k
        assert fit.sum() == 96 and held.sum() == 32
        assert np.bincount(y[held]).tolist() == [16,16]
        assert not set(T.loc[fit,'group_id']) & set(T.loc[held,'group_id'])

        model = xgb.XGBClassifier(**params)
        model.fit(X.loc[fit],y[fit])
        pred = model.predict(X.loc[held]).astype(int)
        oof[held] = pred
        prob[held] = model.predict_proba(X.loc[held])[:,1]

        acc = accuracy_score(y[held],pred)
        f1 = f1_score(y[held],pred,average='macro',zero_division=0)
        fold_f1.append(f1)

        records.append(dict(feature_set=name,fold=k,n_features=len(cols),accuracy=acc,macro_f1=f1))
        print(f'{name} | Fold {k}/4 | Accuracy {acc:.6f} | Macro-F1 {f1:.6f}',flush=True)

    assert (oof >= 0).all()
    assert np.isfinite(prob).all()

    cm = confusion_matrix(y,oof,labels=[0,1])
    pd.DataFrame(cm,index=['no_sag','sag'],columns=['no_sag','sag']).to_csv(out/f'{name}_confusion_matrix.csv')

    summaries.append(dict(feature_set=name,n_features=len(cols),n_records=len(T),accuracy=accuracy_score(y,oof),macro_f1=f1_score(y,oof,average='macro',zero_division=0),mean_fold_macro_f1=float(np.mean(fold_f1)),sd_fold_macro_f1=float(np.std(fold_f1,ddof=1)),sag_precision=precision_score(y,oof,zero_division=0),sag_recall=recall_score(y,oof,zero_division=0),specificity=cm[0,0]/cm[0].sum(),TN=int(cm[0,0]),FP=int(cm[0,1]),FN=int(cm[1,0]),TP=int(cm[1,1])))

    P = T[['file_name','group_id','stored_label','cv_fold','sag_label']].copy()
    P['feature_set'] = name
    P['prediction'] = oof
    P['sag_probability'] = prob
    P['correct'] = oof == y
    predictions.append(P)

    model = xgb.XGBClassifier(**params)
    model.fit(X,y)
    model.save_model(out/f'{name}_model.json')

    pd.Series(cols,name='feature').to_csv(out/f'{name}_feature_names.csv',index=False)

    pd.DataFrame({'feature':cols,'importance':model.feature_importances_}).sort_values('importance',ascending=False).to_csv(out/f'{name}_feature_importance.csv',index=False)

    fig,ax = plt.subplots(figsize=(5,4))
    im = ax.imshow(cm,cmap='Blues')
    for i in range(2):
        for j in range(2):
            ax.text(j,i,str(cm[i,j]),ha='center',va='center',color='white' if cm[i,j]>cm.max()/2 else 'black',fontsize=14)
    ax.set_xticks([0,1],['No sag','Sag'])
    ax.set_yticks([0,1],['No sag','Sag'])
    ax.set(xlabel='Predicted label',ylabel='Detector label',title=name+' - Grouped CV')
    fig.colorbar(im,ax=ax)
    fig.tight_layout()
    fig.savefig(out/f'{name}_confusion_matrix.png',dpi=300)
    fig.savefig(out/f'{name}_confusion_matrix.pdf')
    plt.close(fig)

R = pd.DataFrame(summaries)
R.to_csv(out/'type_classification_summary.csv',index=False)
pd.DataFrame(records).to_csv(out/'cv_fold_metrics.csv',index=False)
pd.concat(predictions).to_csv(out/'cv_oof_predictions.csv',index=False)

meta = dict(task='Detector-derived binary sag classification',label_source='sag_count > 0',parameters=params,n_training_records=128,n_groups=32,n_folds=4,feature_sets=sets,feature_selection=False,validation_or_test_evaluated=False,independent_ground_truth=False,note='No sag does not mean normal. Harmonic and transient classification are not evaluated. Voltage RMS minimum ablation is diagnostic, not model selection.',training_sha256=hashlib.sha256((out/'training_data_used.csv').read_bytes()).hexdigest())

(out/'experiment_info.json').write_text(json.dumps(meta,indent=2))
shutil.copy2(root/'cv_folds_used.csv',out/'original_cv_folds.csv')

print('\n===== DISTURBANCE TYPE RESULTS =====',flush=True)
print(R.to_string(index=False),flush=True)
print('\nRESULTS:',out,flush=True)
