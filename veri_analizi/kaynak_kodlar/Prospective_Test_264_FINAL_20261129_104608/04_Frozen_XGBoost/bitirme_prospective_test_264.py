"""Frozen-model prospective simulation evaluation; no fitting or tuning."""
import argparse, hashlib, json, shutil, platform
from pathlib import Path
from datetime import datetime
import numpy as np
import pandas as pd

CLASSES=['referans','sebeke','yuk','sebeke_yuk']
CHANNELS=['v_a','v_b','v_c','i_a','i_b','i_c']
METRICS=['rms_median','rms_min','rms_max','rms_std','thd_median_pct','thd_max_pct','h5_median_pct','h7_median_pct']+[f'haar_d{i}_energy_ratio' for i in range(1,7)]
FEATURES=[f'{c}_{m}' for c in CHANNELS for m in METRICS]+[f'{c}_{p}_delta_pct' for c in CHANNELS for p in ['early','late']]
META=['file_name','group_id','target_4class','meter_seed','parameter_seed','source_drop_pu','duration_s']
HASH='acbce4588f1c5eb02bfb047b37b25791ff16f706c7d7076456b4c79c2ebc5a41'
def check(ok,msg):
    if not ok: raise ValueError(msg)
def digest(p): return hashlib.sha256(p.read_bytes()).hexdigest()
def validate(p,n):
    d=pd.read_csv(p)
    check(d.columns.tolist()==META+FEATURES,'Column schema mismatch')
    check(len(d)==n and d.file_name.is_unique,'Record count or duplicate mismatch')
    check(np.isfinite(d[FEATURES].to_numpy(dtype=float)).all(),'Nonfinite features')
    for r in d[META].itertuples(index=False):
        g=int(r.group_id.removeprefix('nt24_'))
        check(1<=g<=66 and r.group_id==f'nt24_{g:03d}','Group ID mismatch')
        check(r.target_4class in CLASSES and r.file_name==f'{r.group_id}_{r.target_4class}.mat','File/label mismatch')
        check(r.meter_seed==9250000+g and r.parameter_seed==9240000+g,'Seed mismatch')
        check(abs(r.source_drop_pu-[.08,.151,.19][(g-1)%3])<1e-12 and abs(r.duration_s-[.155,.230][((g-1)//3)%2])<1e-12,'Scenario mismatch')
    if n==264:
        check(d.group_id.nunique()==66 and d.groupby('group_id').target_4class.nunique().eq(4).all(),'Incomplete quartets')
    return d

def main():
    a=argparse.ArgumentParser(); a.add_argument('--features',type=Path,required=True); a.add_argument('--partial',type=Path,required=True); a.add_argument('--model',type=Path,required=True); a.add_argument('--evaluate',action='store_true'); args=a.parse_args()
    d=validate(args.features,264); p=validate(args.partial,241)
    q=d.set_index('file_name').loc[p.file_name].reset_index()
    check(q[META].equals(p[META]),'Archived partial metadata mismatch')
    check(np.array_equal(q[FEATURES].to_numpy(),p[FEATURES].to_numpy()),'Archived partial feature values changed')
    check(digest(args.model)==HASH,'Frozen model hash mismatch')
    check(json.loads(args.model.read_bytes())['learner']['feature_names']==FEATURES,'Model feature order mismatch')
    print('Kontrol tamam: 264 kayit, 66 grup, 96 ozellik; 241 eski satir ayni; model hash OK.')
    if not args.evaluate: print('Kontrol modu: tahmin yapilmadi.'); return
    import xgboost, sklearn
    from sklearn.metrics import accuracy_score,f1_score,confusion_matrix,classification_report
    model=xgboost.XGBClassifier(); model.load_model(args.model)
    check(model.get_booster().feature_names==FEATURES,'Loaded model feature mismatch')
    x=d[FEATURES]; y=d.target_4class.map({c:i for i,c in enumerate(CLASSES)}).to_numpy(); pred=model.predict(x).astype(int); prob=model.predict_proba(x)
    out=args.features.parent/('prospective_results_'+datetime.now().strftime('%Y%m%d_%H%M%S_%f')); out.mkdir(exist_ok=False)
    pr=d[META].copy(); pr['predicted_label']=[CLASSES[i] for i in pred]; pr['correct']=y==pred
    for j,c in enumerate(CLASSES): pr['prob_'+c]=prob[:,j]
    pr.to_csv(out/'predictions.csv',index=False)
    rows=[]; masks={'overall':np.ones(len(d),dtype=bool)}
    for depth in [.08,.151,.19]: masks[f'drop_{depth}']=np.isclose(d.source_drop_pu,depth)
    for dur in [.155,.230]: masks[f'duration_{dur}']=np.isclose(d.duration_s,dur)
    for depth in [.08,.151,.19]:
        for dur in [.155,.230]: masks[f'drop_{depth}_duration_{dur}']=np.isclose(d.source_drop_pu,depth)&np.isclose(d.duration_s,dur)
    for name,mask in masks.items():
        yy=y[mask]; pp=pred[mask]; cm=confusion_matrix(yy,pp,labels=range(4)); acc=accuracy_score(yy,pp); f1=f1_score(yy,pp,labels=range(4),average='macro',zero_division=0)
        rows.append(dict(subset=name,n_runs=len(yy),n_groups=d.loc[mask,'group_id'].nunique(),accuracy=acc,macro_f1=f1,combined_correct=int(cm[3,3]),combined_total=int(cm[3].sum()),combined_recall=cm[3,3]/cm[3].sum()))
        pd.DataFrame(cm,index=CLASSES,columns=CLASSES).rename_axis('actual').to_csv(out/f'{name}_confusion.csv')
        pd.DataFrame(classification_report(yy,pp,labels=range(4),target_names=CLASSES,zero_division=0,output_dict=True)).T.to_csv(out/f'{name}_class_metrics.csv')
        print(f'{name}: {len(yy)} | accuracy={acc:.4f} | macro-F1={f1:.4f} | combined={cm[3,3]}/{cm[3].sum()}')
    pd.DataFrame(rows).to_csv(out/'metrics.csv',index=False)
    info=dict(model_sha256=HASH,retrained=False,classes=CLASSES,python=platform.python_version(),xgboost=xgboost.__version__,sklearn=sklearn.__version__,numpy=np.__version__,pandas=pd.__version__,inputs={str(p):digest(p) for p in [args.features,args.partial,args.model,Path(__file__)]},scope='New simulated realizations of same scenario family; known imposed onset; no field validation.')
    (out/'experiment_info.json').write_text(json.dumps(info,indent=2),encoding='utf-8'); shutil.copy2(__file__,out/Path(__file__).name); shutil.make_archive(str(out),'zip',out)
    print('Sonuclar:',out)
if __name__=='__main__': main()
