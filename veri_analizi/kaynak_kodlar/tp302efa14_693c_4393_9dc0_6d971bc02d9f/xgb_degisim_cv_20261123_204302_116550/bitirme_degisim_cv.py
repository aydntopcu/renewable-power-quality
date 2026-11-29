"""Fixed four-condition baseline; uses a frozen group partition and 84 signal features.
No tuning, early stopping, preprocessing fitting or test-driven selection.
"""
from pathlib import Path
from datetime import datetime
import argparse
import hashlib
import json
import platform
import shutil
import zipfile
import numpy as np
import pandas as pd

CLASSES = ['referans', 'sebeke', 'yuk', 'sebeke_yuk']
EXPECTED = {'train': 32, 'validation': 6, 'test': 6,
            'held_out_mild_groups': 22, 'separate_operating_point_comparison': 20}
META = ['file_name', 'family', 'stored_label', 'group_id', 'meter_seed', 'held_out_profile']
METRICS = ['rms_median', 'rms_min', 'rms_max', 'rms_std',
           'thd_median_pct', 'thd_max_pct', 'h5_median_pct', 'h7_median_pct']
METRICS += [f'haar_d{j}_energy_ratio' for j in range(1, 7)]
FEATURES = [f'{c}_{m}' for c in ['v_a','v_b','v_c','i_a','i_b','i_c'] for m in METRICS]


def check(condition, message):
    if not condition:
        raise ValueError(message)


def digest(path):
    h = hashlib.sha256()
    with open(path, 'rb') as fh:
        for block in iter(lambda: fh.read(1024*1024), b''):
            h.update(block)
    return h.hexdigest()



DELTA = [f'{c}_{period}_delta_pct' for c in ['v_a','v_b','v_c','i_a','i_b','i_c'] for period in ['early','late']]


def load_development(delta_path,event_path,plan_path):
    full_plan=pd.read_csv(plan_path)
    check(full_plan.file_name.is_unique and len(full_plan)==727,'727 kayitlik plan bekleniyor.')
    check(full_plan.groupby('group_id').partition.nunique().max()==1,'Plan grup cakismasi.')
    p=full_plan[full_plan.partition.isin(['train','validation'])].copy().reset_index(drop=True)
    check(len(p)==152 and p.group_id.nunique()==38,'152 gelistirme kaydi ve 38 grup bekleniyor.')
    d=pd.read_csv(delta_path)
    check(len(d)==152 and d.file_name.is_unique and set(d.file_name)==set(p.file_name),'Degisim kayit listesi farkli.')
    check(d.columns.tolist()==p.columns.tolist()+DELTA,'Degisim tablosu sutunlari farkli.')
    d=d.set_index('file_name').loc[p.file_name].reset_index()
    for col in p:
        if pd.api.types.is_numeric_dtype(d[col]) and pd.api.types.is_numeric_dtype(p[col]):
            same=np.array_equal(d[col].to_numpy(),p[col].to_numpy(),equal_nan=True)
        else:
            same=d[col].equals(p[col])
        check(same,'Plan/degisim ustverisi farkli: '+col)
    for part,n in [('train',32),('validation',6)]:
        t=p[p.partition.eq(part)]
        check(len(t)==4*n and t.target_4class.value_counts().reindex(CLASSES,fill_value=0).eq(n).all(),'Sinif sayilari farkli.')
        check(t.groupby('group_id').size().eq(4).all() and t.groupby('group_id').target_4class.nunique().eq(4).all(),'Dortlu grup eksik.')
    check(p.family.eq('uzun_uretim_264').all() and p.source_drop_pu.isin([.151,.19]).all(),'Yanlis deney ailesi/seviye.')
    check(not p.held_out_profile.astype(bool).any(),'Egitim disi profil bulundu.')
    e=pd.read_csv(event_path)
    check(e.columns.tolist()==META+FEATURES and e.file_name.is_unique,'84 ozellik semasi farkli.')
    check(set(p.file_name).issubset(e.file_name),'Eski ozellik tablosunda kayit eksik.')
    # Subset before inspecting numeric feature values; other records are not evaluated.
    e=e.set_index('file_name').loc[p.file_name].reset_index()
    for col in META:
        if col=='held_out_profile':check(np.array_equal(e[col].astype(bool),p[col].astype(bool)),'Profil farkli.')
        else:check(e[col].equals(p[col]),'Eski ozellik ustverisi farkli: '+col)
    diag_path=delta_path.parent/'delta_rms_diagnostics_152.csv'
    diag=pd.read_csv(diag_path)
    check(diag.file_name.is_unique and len(diag)==152 and set(diag.file_name)==set(p.file_name),'Tani kayitlari farkli.')
    diag=diag.set_index('file_name').loc[p.file_name].reset_index()
    check(diag.partition.equals(p.partition) and diag.group_id.equals(p.group_id),'Tani grup bilgisi farkli.')
    for c in ['v_a','v_b','v_c','i_a','i_b','i_c']:
        pre=diag[f'{c}_pre_rms'].to_numpy()
        check(np.isfinite(pre).all() and (pre>1e-6).all(),'Gecersiz on-olay RMS.')
        for period in ['early','late']:
            reconstructed=100*(diag[f'{c}_{period}_rms'].to_numpy()-pre)/pre
            check(np.allclose(reconstructed,d[f'{c}_{period}_delta_pct'],rtol=1e-8,atol=1e-9),'Degisim hesabi farkli.')
    for first,last,duration in [('pre_first_s','pre_last_s',1.),('early_first_s','early_last_s',.1),('late_first_s','late_last_s',1.)]:
        check(np.allclose(diag[last]-diag[first]+1/12800,duration,rtol=0,atol=1e-9),'Pencere suresi farkli.')
    for col,lo,hi in [('pre_first_s',-1.2001,-1.1999),('early_first_s',.0399,.0401),('late_first_s',.3999,.4001)]:
        check(diag[col].between(lo,hi).all(),'Pencere konumu farkli.')
    for _,ids in p.groupby('group_id').groups.items():
        pre=diag.loc[list(ids),[f'{c}_pre_rms' for c in ['v_a','v_b','v_c','i_a','i_b','i_c']]].to_numpy()
        check(np.array_equal(pre,np.repeat(pre[:1],4,axis=0)),'Grup on-olay RMS farkli.')
    x84=e[FEATURES].astype(float);x12=d[DELTA].astype(float)
    check(np.isfinite(x84.to_numpy()).all() and np.isfinite(x12.to_numpy()).all(),'Gecersiz ozellik.')
    groups=p[p.partition.eq('train')].drop_duplicates('group_id')
    check(len(groups)==32,'32 egitim grubu bekleniyor.')
    fold_for_group={};rng=np.random.RandomState(20261123)
    for _,cell in groups.groupby(['source_drop_pu','source_duration_s'],sort=True):
        group_names=sorted(cell.group_id)
        check(len(group_names)==8,'Her derinlik-sure hucresinde 8 egitim grubu bekleniyor.')
        for k,g in enumerate(rng.permutation(group_names)):fold_for_group[g]=k%4+1
    folds=p.group_id.map(fold_for_group)
    for k in range(1,5):
        held=p[folds.eq(k)]
        check(len(held)==32 and held.group_id.nunique()==8,'CV fold boyutu farkli.')
    return p,{'original_84':x84,'change_12':x12,'combined_96':pd.concat([x84,x12],axis=1)},folds,diag_path


def main():
    parser=argparse.ArgumentParser()
    parser.add_argument('--delta',type=Path,required=True)
    parser.add_argument('--event',type=Path,required=True)
    parser.add_argument('--plan',type=Path,required=True)
    parser.add_argument('--check-only',action='store_true')
    args=parser.parse_args()
    p,sets,folds,diag_path=load_development(args.delta,args.event,args.plan)
    print('Kontrol tamam: 128 egitim +24 dogrulama; test verileri degerlendirilmiyor.',flush=True)
    print('4 CV bolmesi: her birinde 24 egitim grubu /8 ic degerlendirme grubu.',flush=True)
    if args.check_only:return
    import xgboost
    import sklearn
    from sklearn.metrics import accuracy_score,f1_score,confusion_matrix,classification_report
    out=args.delta.parent/('xgb_degisim_cv_'+datetime.now().strftime('%Y%m%d_%H%M%S_%f'))
    out.mkdir(exist_ok=False)
    y=p.target_4class.map({c:i for i,c in enumerate(CLASSES)}).astype(int)
    train=p.partition.eq('train');val=p.partition.eq('validation')
    params=dict(objective='multi:softprob',n_estimators=100,max_depth=3,
                learning_rate=.05,tree_method='hist',random_state=20261116,n_jobs=1)
    records=[];summaries=[];oof_records=[]
    for name,x in sets.items():
        oof=np.full(len(p),-1,dtype=int)
        for fold in range(1,5):
            fit=train & folds.ne(fold);held=train & folds.eq(fold)
            check(not (set(p.loc[fit,'group_id']) & set(p.loc[held,'group_id'])),'CV grup sizintisi.')
            model=xgboost.XGBClassifier(**params);model.fit(x.loc[fit],y.loc[fit])
            pred=model.predict(x.loc[held]).astype(int);oof[held]=pred
            acc=accuracy_score(y.loc[held],pred)
            f1=f1_score(y.loc[held],pred,labels=list(range(4)),average='macro',zero_division=0)
            records.append(dict(feature_set=name,n_features=x.shape[1],fold=fold,n_fit=96,n_holdout=32,accuracy=acc,macro_f1=f1))
            print(f'{name} | fold {fold}/4 | Accuracy {acc:.4f} | Macro-F1 {f1:.4f}',flush=True)
        check((oof[train]>=0).all(),'Eksik CV tahmini.')
        fold_metrics=[r['macro_f1'] for r in records if r['feature_set']==name]
        summaries.append(dict(feature_set=name,n_features=x.shape[1],mean_fold_macro_f1=float(np.mean(fold_metrics)),
                              sd_fold_macro_f1=float(np.std(fold_metrics,ddof=1)),
                              oof_accuracy=accuracy_score(y.loc[train],oof[train]),
                              oof_macro_f1=f1_score(y.loc[train],oof[train],labels=list(range(4)),average='macro',zero_division=0)))
        oo=p.loc[train,['file_name','group_id','target_4class']].copy()
        oo['feature_set']=name;oo['fold']=folds.loc[train].astype(int)
        oo['predicted_label']=[CLASSES[i] for i in oof[train]]
        oof_records.append(oo)
    # Frozen rule: highest mean fold macro-F1; tie -> fewer features, then name.
    selected=sorted(summaries,key=lambda r:(-round(r['mean_fold_macro_f1'],12),r['n_features'],r['feature_set']))[0]['feature_set']
    pd.DataFrame(records).to_csv(out/'cv_fold_metrics.csv',index=False)
    pd.DataFrame(summaries).to_csv(out/'cv_feature_comparison.csv',index=False)
    pd.concat(oof_records).to_csv(out/'cv_oof_predictions.csv',index=False)
    fold_table=p.loc[train,['file_name','group_id','target_4class','source_drop_pu','source_duration_s']].copy()
    fold_table['cv_fold']=folds.loc[train].astype(int);fold_table.to_csv(out/'cv_folds_used.csv',index=False)
    x=sets[selected];model=xgboost.XGBClassifier(**params);model.fit(x.loc[train],y.loc[train])
    pred=model.predict(x.loc[val]).astype(int)
    acc=accuracy_score(y.loc[val],pred);f1=f1_score(y.loc[val],pred,labels=list(range(4)),average='macro',zero_division=0)
    model.save_model(out/'selected_model.json')
    pd.DataFrame([dict(selected_feature_set=selected,n_features=x.shape[1],n_validation=24,accuracy=acc,macro_f1=f1)]).to_csv(out/'selected_validation_metrics.csv',index=False)
    cm=pd.DataFrame(confusion_matrix(y.loc[val],pred,labels=list(range(4))),index=CLASSES,columns=CLASSES)
    cm.index.name='actual';cm.to_csv(out/'selected_validation_confusion_matrix.csv')
    rep=classification_report(y.loc[val],pred,labels=list(range(4)),target_names=CLASSES,zero_division=0,output_dict=True)
    pd.DataFrame(rep).T.to_csv(out/'selected_validation_class_metrics.csv')
    pr=p.loc[val,['file_name','group_id','target_4class']].copy();pr['predicted_label']=[CLASSES[i] for i in pred]
    pr['correct']=y.loc[val].to_numpy()==pred;pr.to_csv(out/'selected_validation_predictions.csv',index=False)
    pd.Series(x.columns,name='feature').to_csv(out/'selected_feature_names.csv',index=False)
    pd.DataFrame({'feature':x.columns,'importance':model.feature_importances_}).sort_values('importance',ascending=False).to_csv(out/'selected_feature_importance.csv',index=False)
    p.to_csv(out/'development_plan_used.csv',index=False)
    shutil.copy2(__file__,out/Path(__file__).name)
    info=dict(selected_feature_set=selected,selection_rule='Mean four-fold macro-F1 descending; tie fewer features then name; 12 decimal ranking',
              parameters=params,classes=CLASSES,cv_seed=20261123,python=platform.python_version(),xgboost=xgboost.__version__,
              sklearn=sklearn.__version__,numpy=np.__version__,pandas=pd.__version__,
              input_sha256={q.name:digest(q) for q in [args.delta,args.event,args.plan,diag_path]},code_sha256=digest(Path(__file__)),
              note='Post-hoc feature development informed by previously observed test errors. '
                   'Only 128 training records used in grouped CV; 24 existing validation records evaluated for the CV-selected model. '
                   'No test/mild/comparison predictions. Validation is development evidence, not a new independent test. '
                   'Change features use extra pre-event context: -1.2 to -0.2 s, early +.04 to +.14 s, late +.4 to +1.4 s. '
                   'The original event-aligned features use -.2 to +1.8 s; context duration differs. Known simulation onset required.')
    (out/'experiment_info.json').write_text(json.dumps(info,indent=2,ensure_ascii=False),encoding='utf-8')
    archive=out.with_suffix('.zip')
    with zipfile.ZipFile(archive,'x',zipfile.ZIP_DEFLATED) as z:
        for q in sorted(out.iterdir()):z.write(q,q.name)
    print('\nCV karsilastirmasi:\n'+pd.DataFrame(summaries).to_string(index=False),flush=True)
    print(f'\nSecilen: {selected} | Dogrulama Accuracy {acc:.4f} | Macro-F1 {f1:.4f}',flush=True)
    print('Test/hafif olay/ayri calisma noktasi tahmini yapilmadi.',flush=True)
    print(f'\nSonuclar: {out}\nGonderilecek ZIP: {archive}',flush=True)


if __name__=='__main__':main()
