"""Fixed exploratory renewable-cause presence tasks, separate from the frozen grid/load model."""
from pathlib import Path
from datetime import datetime
import hashlib
import json
import platform
import shutil
import sys
import zipfile
import numpy as np
import pandas as pd


def check(condition,message):
    if not condition:raise ValueError(message)


def sha(path):return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def load_checked(folder):
    cfg=json.loads((folder/'protocol.json').read_text())
    path=folder/'renewable_pilot_80.csv'
    check(sha(path)==cfg['data_sha256'],'Pilot CSV degismis. ZIP dosyasindan orijinalini kullanin.')
    d=pd.read_csv(path);names=cfg['feature_names']
    check(len(d)==80 and len(names)==84 and d.file_name.is_unique,'80 kayit /84 ozellik bekleniyor.')
    check(d.columns.tolist()==['file_name','family','group_id','role','condition','wind_present',
                               'irradiance_present','cv_fold']+names,'Ozellik/ustveri sutunlari farkli.')
    check(np.isfinite(d[names].to_numpy()).all(),'NaN/Inf ozellik var.')
    dev=d.role.eq('matched_development');held=d.role.eq('held_out_wind_profile')
    check(dev.sum()==40 and held.sum()==40 and (dev|held).all(),'Rol sayilari farkli.')
    check(d.loc[dev,'family'].eq('ortusen_olay_testi').all() and
          d.loc[held,'family'].eq('ikinci_ruzgar_profili_testi_40').all(),'Yanlis veri ailesi.')
    check(d.groupby('group_id').role.nunique().max()==1,'Roller arasinda grup sizintisi.')
    check(d.loc[dev].groupby('group_id').size().eq(4).all() and
          d.loc[dev,'group_id'].nunique()==10,'10 eslesmis dortlu grup bekleniyor.')
    for _,g in d.loc[dev].groupby('group_id'):
        check(set(zip(g.wind_present,g.irradiance_present))=={(0,0),(1,0),(0,1),(1,1)},'Dortlu etiketleri farkli.')
        check(g.cv_fold.nunique()==1,'CV icinde grup bolunmus.')
    check(d.loc[held].groupby('group_id').size().eq(2).all() and
          d.loc[held].groupby('group_id').wind_present.nunique().eq(2).all() and
          d.loc[held,'group_id'].nunique()==20,'20 eslesmis ruzgar cifti bekleniyor.')
    check(d.loc[held,'irradiance_present'].eq(0).all() and d.loc[held,'cv_fold'].isna().all(),
          'Ruzgar profil testi etiket/fold farkli.')
    for k in range(1,6):
        g=d.loc[dev & d.cv_fold.eq(k)]
        check(len(g)==8 and g.group_id.nunique()==2,'CV fold sayilari farkli.')
    return d,cfg


def main():
    folder=Path(__file__).resolve().parent
    d,cfg=load_checked(folder);names=cfg['feature_names'];x=d[names].astype(float)
    dev=d.role.eq('matched_development');held=d.role.eq('held_out_wind_profile')
    print('Kontrol tamam: 10 eslesmis dortlu grup (40 kayit); 20 egitim disi ruzgar cifti (40 kayit).',flush=True)
    print('Bu ayri bir yenilenebilir neden-varligi pilotudur; onceki 96 ozellikli model degismiyor.',flush=True)
    if '--check-only' in sys.argv:return
    import xgboost
    import sklearn
    from sklearn.metrics import accuracy_score,f1_score,confusion_matrix,classification_report
    out=folder/('yenilenebilir_pilot_sonuclari_'+datetime.now().strftime('%Y%m%d_%H%M%S_%f'))
    out.mkdir(exist_ok=False)
    params=dict(objective='binary:logistic',n_estimators=100,max_depth=3,learning_rate=.05,
                tree_method='hist',random_state=20261116,n_jobs=1)
    metrics=[];fold_metrics=[];predictions=[]
    for task in ['wind_present','irradiance_present']:
        y=d[task].astype(int);oof=np.full(len(d),-1,dtype=int);oofprob=np.full(len(d),np.nan)
        for fold in range(1,6):
            fit=dev & d.cv_fold.ne(fold);test=dev & d.cv_fold.eq(fold)
            check(not set(d.loc[fit,'group_id'])&set(d.loc[test,'group_id']),'CV grup sizintisi.')
            model=xgboost.XGBClassifier(**params);model.fit(x.loc[fit],y.loc[fit])
            pred=model.predict(x.loc[test]).astype(int);oof[test]=pred
            oofprob[test]=model.predict_proba(x.loc[test])[:,1]
            acc=accuracy_score(y.loc[test],pred)
            f1=f1_score(y.loc[test],pred,labels=[0,1],average='macro',zero_division=0)
            fold_metrics.append(dict(task=task,fold=fold,n_fit=32,n_evaluated=8,accuracy=acc,macro_f1=f1))
            print(f'{task} | fold {fold}/5 | Accuracy {acc:.4f} | Macro-F1 {f1:.4f}',flush=True)
        check((oof[dev]>=0).all(),'Eksik OOF tahmini.')
        # Evaluation helper includes both class metrics; no classifier selection/tuning.
        def report(mask,pred,prob,kind):
            actual=y.loc[mask];acc=accuracy_score(actual,pred)
            f1=f1_score(actual,pred,labels=[0,1],average='macro',zero_division=0)
            positive_f1=f1_score(actual,pred,pos_label=1,zero_division=0)
            metrics.append(dict(task=task,evaluation=kind,n_records=int(mask.sum()),
                                n_groups=int(d.loc[mask,'group_id'].nunique()),accuracy=acc,
                                macro_f1=f1,positive_f1=positive_f1))
            prefix=task+'_'+kind
            cm=pd.DataFrame(confusion_matrix(actual,pred,labels=[0,1]),index=['absent','present'],columns=['absent','present'])
            cm.index.name='actual';cm.to_csv(out/(prefix+'_confusion_matrix.csv'))
            rep=classification_report(actual,pred,labels=[0,1],target_names=['absent','present'],zero_division=0,output_dict=True)
            pd.DataFrame(rep).T.to_csv(out/(prefix+'_class_metrics.csv'))
            p=d.loc[mask,['file_name','family','group_id','condition','cv_fold']].copy()
            p['task']=task;p['evaluation']=kind;p['actual']=actual.to_numpy();p['predicted']=pred
            p['prob_present']=prob;p['correct']=actual.to_numpy()==pred;predictions.append(p)
            print(f'\n{task} | {kind}: {mask.sum()} kayit | Accuracy {acc:.4f} | Macro-F1 {f1:.4f}',flush=True)
            print(cm.to_string(),flush=True)
        report(dev,oof[dev],oofprob[dev],'grouped_cv_oof')
        model=xgboost.XGBClassifier(**params);model.fit(x.loc[dev],y.loc[dev])
        model.save_model(out/(task+'_model.json'))
        pd.DataFrame({'feature':names,'importance':model.feature_importances_}).sort_values(
            'importance',ascending=False).to_csv(out/(task+'_feature_importance.csv'),index=False)
        if task=='wind_present':
            pred=model.predict(x.loc[held]).astype(int);prob=model.predict_proba(x.loc[held])[:,1]
            report(held,pred,prob,'held_out_raised_cosine_profile')
        # No external irradiance classification score: held-out data have no positive irradiance cases.
    pd.DataFrame(metrics).to_csv(out/'pilot_metrics.csv',index=False)
    pd.DataFrame(fold_metrics).to_csv(out/'pilot_cv_fold_metrics.csv',index=False)
    pd.concat(predictions).to_csv(out/'pilot_predictions.csv',index=False)
    shutil.copy2(folder/'renewable_pilot_80.csv',out/'data_used.csv')
    shutil.copy2(folder/'protocol.json',out/'protocol.json')
    shutil.copy2(__file__,out/Path(__file__).name)
    info=dict(parameters=params,python=platform.python_version(),xgboost=xgboost.__version__,sklearn=sklearn.__version__,
              numpy=np.__version__,pandas=pd.__version__,data_sha256=cfg['data_sha256'],code_sha256=sha(__file__),
              note='Exploratory two-target cause-presence pilot. Full 10 s, 84 signal features, only 10 matched development groups. '
                   'Two independent binary models, grouped 5-fold CV; fixed hyperparameters, no model selection or tuning. '
                   '40 raised-cosine wind-profile records are never fitted; not IEC EOG. '
                   'No external positive irradiance test, no field/standard conformity, no sag/flicker classification claim. '
                   'Existing grid/load model unchanged. Test results must not be used for tuning then re-presented as independent.')
    (out/'experiment_info.json').write_text(json.dumps(info,indent=2,ensure_ascii=False),encoding='utf-8')
    archive=out.with_suffix('.zip')
    with zipfile.ZipFile(archive,'x',zipfile.ZIP_DEFLATED) as z:
        for p in sorted(out.iterdir()):z.write(p,p.name)
    print('\nIsinim icin pozitif ornekli bagimsiz profil testi bu pakette yoktur.',flush=True)
    print(f'Sonuclar: {out}\nGonderilecek ZIP: {archive}',flush=True)


if __name__=='__main__':main()
