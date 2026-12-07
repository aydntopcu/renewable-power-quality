from pathlib import Path
import numpy as np,pandas as pd,h5py
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'work_nov30/results/04_Input_and_Engineering_Checks';OUT.mkdir(parents=True,exist_ok=True)
F=pd.read_csv(ROOT/'upload/features_full_10s_727.csv').set_index('file_name')
features=[c for c in F.columns if c.startswith(('v_a_','v_b_','v_c_','i_a_','i_b_','i_c_'))]
def extract(x):
    result=[]
    for y in x.T:
        rms=np.sqrt(np.mean(y.reshape(-1,256)**2,axis=1))
        spec=np.abs(np.fft.fft(y.reshape(-1,2560),axis=1))[:,np.arange(1,51)*10]
        fund=spec[:,0];thd=100*np.sqrt(np.sum(spec[:,1:]**2,axis=1))/fund
        h5=100*spec[:,4]/fund;h7=100*spec[:,6]/fund
        a=y-y.mean();energy=np.sum(a*a);rat=[]
        for _ in range(6):
            b=(a[::2]-a[1::2])/np.sqrt(2);a=(a[::2]+a[1::2])/np.sqrt(2);rat.append(np.sum(b*b)/energy)
        result.extend([np.median(rms),rms.min(),rms.max(),np.std(rms,ddof=1),np.median(thd),thd.max(),np.median(h5),np.median(h7),*rat])
    return np.array(result)
rows=[]
for p in sorted((ROOT/'work_nov30/raw_available').glob('*.mat')):
    if p.name not in F.index:continue
    with h5py.File(p) as h:
        candidates=[k for k in h if not k.startswith('#') and isinstance(h[k],h5py.Group) and 'kayit' in h[k]]
        assert len(candidates)==1,(p.name,candidates)
        pre=candidates[0]+'/kayit/'
        v=h[pre+'V_sag/x'][()].T;i=h[pre+'pq_IPCC/x'][()].T
        got=extract(np.column_stack([v,i]));expected=F.loc[p.name,features].to_numpy(dtype=float)
        diff=float(np.max(np.abs(got-expected)))
        np.testing.assert_allclose(got,expected,rtol=1e-8,atol=2e-8)
        rows.append(dict(file_name=p.name,max_abs_feature_difference=diff,features=84,passed=True))
pd.DataFrame(rows).to_csv(OUT/'raw_to_cached_feature_checks.csv',index=False)
print('RAW FEATURE MATCH',len(rows),'records; max abs difference',max(r['max_abs_feature_difference'] for r in rows))

L1=534.81e-6;L2=22.57e-6;Lg=122.47e-6;C=82.689e-6;Rd=.2802
fres=lambda le:np.sqrt((L1+le)/(L1*le*C))/(2*np.pi)
f0=fres(L2);fg=fres(L2+Lg);Rd_rule=1/(3*2*np.pi*fg*C)
fs=12800;fc=10000;electrical=2560000;n=200
gain=abs(np.sin(np.pi*fc*n/electrical)/(n*np.sin(np.pi*fc/electrical)))
S_pv=np.sqrt(3)*400*(200/np.sqrt(2));S_wind=18450;Ssc=2.449e6
checks=[('f_res_no_external_grid_Hz',f0),('f_res_with_external_grid_Hz',fg),
('Rd_implemented_ohm',Rd),('Rd_one_third_Xc_at_resonance_heuristic_ohm',Rd_rule),
('carrier_alias_frequency_Hz',abs(fc-round(fc/fs)*fs)),('box_average_10kHz_gain_dB',20*np.log10(gain)),
('PV_current_derived_base_VA',S_pv),('wind_generator_base_VA',S_wind),
('SCR_PV_only',Ssc/S_pv),('SCR_PV_plus_wind_selected_bases',Ssc/(S_pv+S_wind))]
pd.DataFrame(checks,columns=['quantity','value']).to_csv(OUT/'engineering_calculations.csv',index=False)
pd.DataFrame([dict(level=j,nominal_lower_Hz=fs/2**(j+1),nominal_upper_Hz=fs/2**j) for j in range(1,7)]).to_csv(OUT/'Haar_nominal_bands.csv',index=False)
print(pd.DataFrame(checks,columns=['quantity','value']).to_string(index=False))
