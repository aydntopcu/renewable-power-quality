import pandas as pd,numpy as np
from xgboost import XGBClassifier
from sklearn.metrics import f1_score
from pathlib import Path
p=Path('/workspace/Task4_Controlled_PQ'); d=pd.read_csv(p/'features.csv'); c=['normal','sag','swell','harmonic','transient']; cols=d.columns[3:]; tr=d.split=='train'; te=d.split=='test'; X=d.loc[tr,cols]; Y=d.loc[tr,'label'].map(c.index).to_numpy(); Z=d.loc[te,cols]; y=d.loc[te,'label'].map(c.index).to_numpy(); rng=np.random.default_rng(20261202)
assert np.all(Y.reshape(-1,5)==np.arange(5)); assert np.all(y.reshape(-1,5)==np.arange(5))
rows=[]
for k in range(39):
 a=np.concatenate([rng.permutation(5) for _ in range(len(Y)//5)]); b=np.concatenate([rng.permutation(5) for _ in range(len(y)//5)]); m=XGBClassifier(n_estimators=200,max_depth=3,learning_rate=.05,random_state=20261201,n_jobs=2,objective='multi:softprob');m.fit(X,a); rows.append((k+1,f1_score(b,m.predict(Z),average='macro')))
r=pd.DataFrame(rows,columns=['permutation','macro_f1']);r.to_csv('/workspace/Task4_Controlled_Permutation.csv',index=False);print(r.macro_f1.describe());print('p',(1+sum(r.macro_f1>=1))/40)
