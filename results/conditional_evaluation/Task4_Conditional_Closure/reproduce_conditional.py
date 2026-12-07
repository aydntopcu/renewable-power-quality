import pandas as pd, zipfile, pathlib
from sklearn.metrics import confusion_matrix, f1_score
p=pathlib.Path('/mnt/data'); out=p/'Task4_Conditional_Closure';out.mkdir(exist_ok=True)
def read(z,s):
 with zipfile.ZipFile(p/z) as f:
  names=[n for n in f.namelist() if s in n];assert len(names)==1,names
  return pd.read_csv(f.open(names[0]))
a=read('Bitirme_Teknik_20261130_V2(1).zip','01_SHAP_and_Baselines/baseline_predictions.csv'); b=read('Task4_Last_Check.zip','Sag_412_Evaluation_20261129_231748_529/evaluation_predictions.csv'); b=b[b.feature_set=='full_84']; assert len(b)==412 and b.file_name.is_unique
print(a.partition.value_counts());print(b.partition.value_counts());
a=a[a.file_name.isin(b.file_name)].merge(b[['file_name','stored_label','sag_label','group_id']],on='file_name',validate='many_to_one');assert (a.actual==a.stored_label).all(); assert len(a)==1236; assert not a.duplicated(['method','file_name']).any()
labels=['referans','sebeke','yuk','sebeke_yuk']; rows=[]; matrices=[]
for part,d in list(a.groupby('partition'))+[('combined_412',a)]:
 for (method,sag),g in d.groupby(['method','sag_label']):
  cm=confusion_matrix(g.actual,g.predicted,labels=labels); present=sorted(g.actual.unique()); rows.append(dict(partition=part,method=method,sag_label=sag,n=len(g),correct=(g.actual==g.predicted).sum(),accuracy=(g.actual==g.predicted).mean(),macro_f1_present_true_classes=f1_score(g.actual,g.predicted,labels=present,average='macro',zero_division=0)))
  for i,x in enumerate(labels):
   for j,y in enumerate(labels):matrices.append(dict(partition=part,method=method,sag_label=sag,actual=x,predicted=y,count=cm[i,j]))
pd.DataFrame(rows).to_csv(out/'conditional_metrics.csv',index=False);pd.DataFrame(matrices).to_csv(out/'conditional_confusion_matrices.csv',index=False);a.to_csv(out/'joined_predictions.csv',index=False)
print(pd.DataFrame(rows).to_string(index=False));
