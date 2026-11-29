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



FROZEN_MODEL_SHA256 = 'acbce4588f1c5eb02bfb047b37b25791ff16f706c7d7076456b4c79c2ebc5a41'
DELTA = [f'{c}_{period}_delta_pct' for c in ['v_a','v_b','v_c','i_a','i_b','i_c'] for period in ['early','late']]
PARTS = {'test':6,'held_out_mild_groups':22,'separate_operating_point_comparison':20}


def equal_series(a,b):
    if pd.api.types.is_numeric_dtype(a) and pd.api.types.is_numeric_dtype(b):
        return np.array_equal(a.to_numpy(),b.to_numpy(),equal_nan=True)
    return a.equals(b)


def load_checked(delta_path,event_path,plan_path,model_zip):
    plan=pd.read_csv(plan_path)
    check(len(plan)==727 and plan.file_name.is_unique,'727 kayitlik plan bekleniyor.')
    check(plan.groupby('group_id').partition.nunique().max()==1,'Plan grup cakismasi.')
    p=plan[plan.partition.isin(PARTS)].copy().reset_index(drop=True)
    check(len(p)==192 and p.group_id.nunique()==48,'192 kayit ve 48 grup bekleniyor.')
    d=pd.read_csv(delta_path)
    check(d.columns.tolist()==p.columns.tolist()+DELTA,'Yanlis degisim CSV: delta_rms_comparison_192.csv secilmeli.')
    check(len(d)==192 and d.file_name.is_unique and set(d.file_name)==set(p.file_name),'Degisim kayit listesi farkli.')
    d=d.set_index('file_name').loc[p.file_name].reset_index()
    for col in p:check(equal_series(d[col],p[col]),'Plan/degisim ustverisi farkli: '+col)
    for part,n in PARTS.items():
        t=p[p.partition.eq(part)]
        check(len(t)==4*n and t.target_4class.value_counts().reindex(CLASSES,fill_value=0).eq(n).all(),'Sinif sayisi farkli: '+part)
        check(t.groupby('group_id').size().eq(4).all() and t.groupby('group_id').target_4class.nunique().eq(4).all(),'Dortlu grup farkli.')
        fam='calisma_noktasi_testi_80' if part=='separate_operating_point_comparison' else 'uzun_uretim_264'
        check(t.family.eq(fam).all(),'Yanlis aile.')
    check(p.target_4class.eq(p.stored_label).all() and not p.held_out_profile.astype(bool).any(),'Etiket/profil uyusmazligi.')
    e=pd.read_csv(event_path)
    check(e.columns.tolist()==META+FEATURES and e.file_name.is_unique,'84 ozellik semasi farkli.')
    check(set(p.file_name).issubset(e.file_name),'84 ozellik tablosunda kayit eksik.')
    e=e.set_index('file_name').loc[p.file_name].reset_index()
    for col in META:
        if col=='held_out_profile':check(np.array_equal(e[col].astype(bool),p[col].astype(bool)),'Profil farkli.')
        else:check(equal_series(e[col],p[col]),'84 ozellik ustverisi farkli: '+col)
    diag_path=delta_path.parent/'delta_rms_diagnostics_192.csv'
    diag=pd.read_csv(diag_path)
    check(len(diag)==192 and diag.file_name.is_unique and set(diag.file_name)==set(p.file_name),'Tani kayit listesi farkli.')
    diag=diag.set_index('file_name').loc[p.file_name].reset_index()
    check(diag.partition.equals(p.partition) and diag.group_id.equals(p.group_id),'Tani ustverisi farkli.')
    for c in ['v_a','v_b','v_c','i_a','i_b','i_c']:
        pre=diag[f'{c}_pre_rms'].to_numpy()
        check(np.isfinite(pre).all() and (pre>1e-6).all(),'Gecersiz on-olay RMS.')
        for period in ['early','late']:
            calc=100*(diag[f'{c}_{period}_rms'].to_numpy()-pre)/pre
            check(np.allclose(calc,d[f'{c}_{period}_delta_pct'],rtol=1e-8,atol=1e-9),'Degisim formulu farkli.')
    for first,last,span in [('pre_first_s','pre_last_s',1.),('early_first_s','early_last_s',.1),('late_first_s','late_last_s',1.)]:
        check(np.allclose(diag[last]-diag[first]+1/12800,span,rtol=0,atol=1e-9),'Pencere suresi farkli.')
    for col,lo,hi in [('pre_first_s',-1.2001,-1.1999),('early_first_s',.0399,.0401),('late_first_s',.3999,.4001)]:
        check(diag[col].between(lo,hi).all(),'Pencere konumu farkli.')
    x=pd.concat([e[FEATURES].astype(float),d[DELTA].astype(float)],axis=1)
    check(x.shape==(192,96) and np.isfinite(x.to_numpy()).all(),'96 ozellik gecersiz.')
    with zipfile.ZipFile(model_zip) as z:
        required={'selected_model.json','selected_feature_names.csv','experiment_info.json','development_plan_used.csv'}
        check(required.issubset(z.namelist()),'Yanlis model ZIP dosyasi: xgb_degisim_cv sonucunu secin.')
        model_bytes=z.read('selected_model.json')
        check(hashlib.sha256(model_bytes).hexdigest()==FROZEN_MODEL_SHA256,'Secilen model degismis; beklenen sabit model degil.')
        model_json=json.loads(model_bytes)
        check(model_json['learner']['feature_names']==FEATURES+DELTA,'Model ozellik adlari/sirasi farkli.')
        info=json.loads(z.read('experiment_info.json'))
        check(info['selected_feature_set']=='combined_96','96 ozellikli model bekleniyor.')
        check(info['input_sha256']['partition_plan_727.csv']==digest(plan_path),'Modelin bolum plani farkli.')
        names=pd.read_csv(z.open('selected_feature_names.csv'))
        check(names.feature.tolist()==FEATURES+DELTA,'Kayitli ozellik listesi farkli.')
        dev=pd.read_csv(z.open('development_plan_used.csv'))
        check(dev.partition.isin(['train','validation']).all() and len(dev)==152,'Gelistirme plani farkli.')
        check(not set(dev.file_name)&set(p.file_name),'Karsilastirmaya gelistirme kaydi karismis.')
        check(not set(dev.group_id)&set(p.group_id),'Karsilastirmaya gelistirme grubu karismis.')
    return p,x,diag_path,model_bytes


def main():
    parser=argparse.ArgumentParser()
    parser.add_argument('--delta',type=Path,required=True)
    parser.add_argument('--event',type=Path,required=True)
    parser.add_argument('--plan',type=Path,required=True)
    parser.add_argument('--model-zip',type=Path,required=True)
    parser.add_argument('--check-only',action='store_true')
    args=parser.parse_args()
    p,x,diag_path,model_bytes=load_checked(args.delta,args.event,args.plan,args.model_zip)
    print('Kontrol tamam: 192 kayit, 96 ozellik; secilmis sabit model dogrulandi.',flush=True)
    print('Gelistirme sonrasi eski kayit karsilastirmasi; bagimsiz yeni test degildir.',flush=True)
    if args.check_only:return
    import xgboost
    import sklearn
    from sklearn.metrics import accuracy_score,f1_score,confusion_matrix,classification_report
    out=args.delta.parent/('xgb_sabit_model_karsilastirma_'+datetime.now().strftime('%Y%m%d_%H%M%S_%f'))
    out.mkdir(exist_ok=False)
    (out/'frozen_selected_model.json').write_bytes(model_bytes)
    model=xgboost.XGBClassifier()
    model.load_model(out/'frozen_selected_model.json')
    check(model.get_booster().feature_names==x.columns.tolist(),'Yuklenen model ozellikleri farkli.')
    y=p.target_4class.map({c:i for i,c in enumerate(CLASSES)}).astype(int)
    records=[]
    for part in PARTS:
        mask=p.partition.eq(part);actual=y.loc[mask];pred=model.predict(x.loc[mask]).astype(int)
        acc=accuracy_score(actual,pred);f1=f1_score(actual,pred,labels=list(range(4)),average='macro',zero_division=0)
        cm=pd.DataFrame(confusion_matrix(actual,pred,labels=list(range(4))),index=CLASSES,columns=CLASSES)
        cm.index.name='actual';cm.to_csv(out/f'{part}_confusion_matrix.csv')
        report=classification_report(actual,pred,labels=list(range(4)),target_names=CLASSES,zero_division=0,output_dict=True)
        pd.DataFrame(report).T.to_csv(out/f'{part}_class_metrics.csv')
        pr=p.loc[mask].copy();pr['predicted_label']=[CLASSES[i] for i in pred];pr['correct']=actual.to_numpy()==pred
        probs=model.predict_proba(x.loc[mask])
        for j,c in enumerate(CLASSES):pr[f'prob_{c}']=probs[:,j]
        pr.to_csv(out/f'{part}_predictions.csv',index=False)
        combined=actual.eq(CLASSES.index('sebeke_yuk'))
        n_combined=int(combined.sum());n_correct=int((pred[combined.to_numpy()]==CLASSES.index('sebeke_yuk')).sum())
        records.append(dict(original_partition=part,evaluation_status='postdevelopment_comparison',n_runs=int(mask.sum()),
                            n_groups=int(p.loc[mask,'group_id'].nunique()),accuracy=acc,macro_f1=f1,
                            combined_correct=n_correct,combined_total=n_combined,combined_recall=n_correct/n_combined))
        print(f'\n{part} (gelistirme sonrasi): {mask.sum()} kayit | Accuracy {acc:.4f} | Macro-F1 {f1:.4f}',flush=True)
        print(f'Birlesik olay dogru: {n_correct}/{n_combined}',flush=True)
        print(cm.to_string(),flush=True)
    pd.DataFrame(records).to_csv(out/'postdevelopment_metrics.csv',index=False)
    p.to_csv(out/'comparison_plan_used.csv',index=False)
    pd.Series(x.columns,name='feature').to_csv(out/'feature_names_used.csv',index=False)
    shutil.copy2(__file__,out/Path(__file__).name)
    info=dict(frozen_model_sha256=FROZEN_MODEL_SHA256,retrained=False,python=platform.python_version(),
              xgboost=xgboost.__version__,sklearn=sklearn.__version__,numpy=np.__version__,pandas=pd.__version__,
              input_sha256={q.name:digest(q) for q in [args.delta,args.event,args.plan,args.model_zip,diag_path]},
              code_sha256=digest(Path(__file__)),classes=CLASSES,
              note='Previously inspected records, evaluated after error-informed feature development. '
                   'Descriptive postdevelopment comparison, NOT independent confirmation. '
                   'Model loaded unchanged; no fit, tuning, threshold adjustment, or feature selection. '
                   'Requires known simulation onset and extra pre-event context.')
    (out/'experiment_info.json').write_text(json.dumps(info,indent=2,ensure_ascii=False),encoding='utf-8')
    archive=out.with_suffix('.zip')
    with zipfile.ZipFile(archive,'x',zipfile.ZIP_DEFLATED) as z:
        for q in sorted(out.iterdir()):z.write(q,q.name)
    print('\nModel yeniden egitilmedi; model dosyasi degismedi.',flush=True)
    print(f'Sonuclar: {out}\nGonderilecek ZIP: {archive}',flush=True)


if __name__=='__main__':main()
