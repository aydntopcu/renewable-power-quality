"""Audit the returned source metadata and saved physical validation, without simulation."""
from pathlib import Path
import json,hashlib,zipfile,re
import numpy as np,pandas as pd,h5py
import scipy.io as sio
from scipy.integrate import cumulative_trapezoid
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
ROOT=Path(__file__).resolve().parents[1];D=ROOT/'work_nov30/returned_evidence'
OUT=ROOT/'work_nov30/results/05_Returned_Evidence';OUT.mkdir(parents=True,exist_ok=True)
sha=lambda f:hashlib.sha256(Path(f).read_bytes()).hexdigest()
rec=[json.loads(s) for s in (D/'record_metadata.jsonl').read_text().splitlines()]
assert len(rec)==1139 and len({r['file_name'] for r in rec})==1139
assert all(r['read_status']=='ok' for r in rec)
slx=ROOT/'audit_nov29/bitirme/Prospective_Test_264_FINAL_20261129_104608/01_Production_Protocol/grid_pq_master.slx'
modelhash=sha(slx)
with zipfile.ZipFile(slx) as z:
    rootxml=z.read('simulink/systems/system_root.xml').decode()
    assert '<P Name="ModelType">Switching devices</P>' in rootxml
    dcscript=z.read('simulink/stateflow/chart_8.xml').decode()
    dqscript=z.read('simulink/stateflow/chart_16.xml').decode()
    assert 'diag(1)=vdc;diag(2)=vf;diag(3)=vref;diag(4)=ipv;' in dcscript
    assert 'diag(5)=pf;diag(6)=idref;diag(7)=iff;diag(8)=vf-vref;' in dcscript

rows=[]
for r in rec:
    m=r['metadata'];irr=m.get('olay',{}).get('isinim');a=np.array(irr,dtype=float) if irr else None
    status='not_recorded';lo=hi=np.nan
    if a is not None:
        assert a.ndim==2 and a.shape[1]==2
        lo=float(a[:,1].min());hi=float(a[:,1].max());status='explicit_profile'
    hashvalue=m.get('modelSHA256','')
    if hashvalue:assert hashvalue==modelhash,(r['file_name'],hashvalue)
    rows.append(dict(file_name=r['file_name'],family=r['family'],recorded_model_path=m.get('modelYolu',''),
        model_sha256=hashvalue,model_hash_matches_snapshot=bool(hashvalue),
        topology_evidence='SHA-linked switching PV snapshot' if hashvalue else 'Historical production account/path; no per-record model hash',
        source_day=str(m.get('girdiBilgisi',{}).get('gun','')),irradiance_evidence=status,
        irradiance_min_Wm2=lo,irradiance_max_Wm2=hi,irradiance_above_1000=bool(hi>1000) if np.isfinite(hi) else False))
P=pd.DataFrame(rows);P.to_csv(OUT/'all_1139_provenance_and_irradiance.csv',index=False)
S=P.groupby('family').agg(records=('file_name','size'),hash_linked_records=('model_hash_matches_snapshot','sum'),
    explicit_irradiance_records=('irradiance_evidence',lambda s:int(s.eq('explicit_profile').sum())),
    above_1000_records=('irradiance_above_1000','sum')).reset_index()
S.to_csv(OUT/'production_family_summary.csv',index=False)
assert P.model_hash_matches_snapshot.sum()==676
assert P.recorded_model_path.nunique()==1

# Source code and saved profile independently agree on the alternate gust family.
src=(D/'saved_evidence/pq_ikinci_ruzgar_profili_40.m').read_text()
assert 'finite_duration_raised_cosine' in src and 'deney.IEC_EOG = false' in src
wind=[]
for r in rec:
    if r['family']!='ikinci_ruzgar_profili_testi_40':continue
    m=r['metadata'];q=m['deney'];arr=np.array(m['olay']['ruzgar']);t=arr[:,0];v=arr[:,1]
    assert q['IEC_EOG'] is False and q['egitimeDahil'] is False
    assert q['kullanim']=='held_out_profile_test'
    expected=np.full(len(t),q['temelRuzgar_ms'],dtype=float)
    if m['kosul']=='hamle':
        u=(t-q['hamleBaslangici_s'])/q['hamleSuresi_s'];use=(u>=0)&(u<=1)
        expected[use]+=.5*q['hamleGenligi_ms']*(1-np.cos(2*np.pi*u[use]))
    err=float(np.max(np.abs(v-expected)));assert err<1e-10
    wind.append(dict(file_name=r['file_name'],condition=m['kosul'],group=q['grup'],
        profile='finite-duration raised cosine',used_for_training=False,IEC_EOG=False,
        peak_amplitude_ms=q['hamleGenligi_ms'],duration_s=q['hamleSuresi_s'],
        onset_s=q['hamleBaslangici_s'],reconstruction_max_error_ms=err))
pd.DataFrame(wind).to_csv(OUT/'second_wind_profile_40_checks.csv',index=False)

# Diagnostic column schema cross-checked against the saved current model charts.
dcfile=D/'saved_evidence/oahu_akim_siniri_pwm_20261114_140134.mat'
with h5py.File(dcfile) as h:
    t=h['rOahuTani/kayit/pq_dc_diag/t'][()].ravel();x=h['rOahuTani/kayit/pq_dc_diag/x'][()].T
    tq=h['rOahuTani/kayit/pq_dq_diag/t'][()].ravel();dq=h['rOahuTani/kayit/pq_dq_diag/x'][()].T
    irradiance=h['rOahuTani/olay/isinim'][()].T
assert np.array_equal(t,tq) and x.shape==dq.shape==(200001,10)
assert np.max(np.abs(x[:,0]-dq[:,4]))<1e-10 and np.max(np.abs(x[:,5]-dq[:,2]))<1e-10
assert np.max(np.abs(x[:,2]-870))<1e-10
names=['vdc_V','vdc_filtered_V','vdc_reference_V','ipv_A','pv_filtered_W','id_command_A',
       'id_feedforward_A','dc_error_V','limited_flag','active_flag']
dc=pd.DataFrame(x,columns=names);dc.insert(0,'time_s',t)
# Original full-resolution diagnostics remain in the source MAT. CSV is the
# display trace; all statistics below use every original diagnostic sample.
dc.iloc[::10].to_csv(OUT/'high_irradiance_dc_diagnostics.csv',index=False)
summ=[]
for label,start,stop in [('reference',2.8,3.0),('high_irradiance',8.0,9.0)]:
    mask=(t>=start)&(t<stop)
    summ.append(dict(window=label,start_s=start,end_s=stop,samples=int(mask.sum()),
        vdc_mean_V=float(x[mask,0].mean()),vdc_filtered_mean_V=float(x[mask,1].mean()),
        id_command_mean_A=float(x[mask,5].mean()),limited_samples=int((x[mask,8]>.5).sum()),
        active_samples=int((x[mask,9]>.5).sum())))
pd.DataFrame(summ).to_csv(OUT/'dc_saturation_windows.csv',index=False)
fig,axs=plt.subplots(4,1,figsize=(10,9),sharex=True)
axs[0].plot(irradiance[:,0],irradiance[:,1],color='#247a91');axs[0].axhline(1000,color='gray',ls='--',lw=.8);axs[0].set_ylabel('Irradiance (W/m²)')
axs[1].plot(t[::10],x[::10,0],label='Measured DC-link');axs[1].plot(t[::10],x[::10,2],ls='--',label='870 V target');axs[1].set_ylabel('DC-link voltage (V)');axs[1].legend(fontsize=8)
axs[2].plot(t[::10],x[::10,5],label='Active-current command');axs[2].axhline(200,color='black',ls='--',lw=.8,label='200 A bound');axs[2].set_ylabel('Peak-scaled current (A)');axs[2].legend(fontsize=8)
axs[3].plot(t[::10],x[::10,8],color='#b26722');axs[3].set_ylabel('Limiting flag');axs[3].set_xlabel('Time in retained record (s)')
for ax in axs:ax.grid(alpha=.2);ax.axvspan(2.8,3,alpha=.10,color='green');ax.axvspan(8,9,alpha=.10,color='orange')
fig.suptitle('Saved high-irradiance diagnostic repeat: current limiting and DC-link rise\nMeasured irradiance exceeds the documented PV-block range',fontsize=12)
fig.tight_layout(rect=[0,0,1,.94]);fig.savefig(OUT/'high_irradiance_DC_link_and_limit.png',dpi=180);fig.savefig(OUT/'high_irradiance_DC_link_and_limit.pdf');plt.close(fig)

# Distinct EOG record: reconstruct its prescribed waveform and preserve edition/assumptions.
with h5py.File(D/'saved_evidence/iec_eog_nominal_h_pwm.mat') as h:
    ep={k:(''.join(chr(int(c)) for c in o[()].ravel()) if o.attrs.get('MATLAB_class')==b'char' else float(o[()].item())) for k,o in h['eogParam'].items()}
    a=h['olayEOG/ruzgar'][()].T
tau=a[:,0]-ep['t0_s'];ev=(tau>=0)&(tau<=ep['T_s']);expected=np.full(len(a),ep['Uhub_ms'])
expected[ev]-=.37*ep['Vgust_ms']*np.sin(3*np.pi*tau[ev]/ep['T_s'])*(1-np.cos(2*np.pi*tau[ev]/ep['T_s']))
eogerr=float(np.max(np.abs(a[:,1]-expected)));assert eogerr<1e-10
ep['waveform_reconstruction_max_error_ms']=eogerr
ep['geometry_status']='D=12 m and hub=24 m are recorded model assumptions, not independently verified turbine geometry.'
(OUT/'EOG_input_parameters.json').write_text(json.dumps(ep,indent=2))
pd.DataFrame({'time_s':a[:,0],'wind_speed_ms':a[:,1]}).to_csv(OUT/'EOG_input_profile.csv',index=False)

# Physical capacitor-energisation validation; old detector must remain unchanged.
pdroot=D/'physical_transient'
physical_model=pdroot/'grid_pq_transient_validation.slx'
with zipfile.ZipFile(physical_model) as z:
    s=z.read('simulink/systems/system_root.xml').decode()
    assert 'Transient_Test_Breaker' in s and 'Transient_Test_Capacitor' in s
    assert '<P Name="ModelType">Switching devices</P>' in s
settings=sio.loadmat(pdroot/'physical_transient_settings.mat',simplify_cells=True)
meas=sio.loadmat(pdroot/'physical_transient_measured.mat',simplify_cells=True)
tm=np.asarray(meas['tVm']);vm=np.asarray(meas['vMeasured']);im=np.asarray(meas['iMeasured']);sw=float(meas['Tswitch'])
assert vm.shape==im.shape==(4480,3) and np.isfinite(vm).all() and np.isfinite(im).all()
assert np.max(np.abs(np.diff(tm)-1/12800))<1e-10
dt=1/12800;lag=256;res=np.full_like(vm,np.nan);res[lag:]=vm[lag:]-vm[:-lag]
maxres=np.full(len(tm),np.nan)
maxres[lag:]=np.max(np.abs(res[lag:]),axis=1)/(400/np.sqrt(3)*np.sqrt(2))
eligible=(tm>=sw-.001)&(tm<=sw+.001)&(maxres>.05)
assert eligible.any();start=float(tm[np.flatnonzero(eligible)[0]])
saved=pd.read_csv(pdroot/'physical_transient_candidates.csv')
assert len(saved)==1 and abs(start-float(saved.Start_s.iloc[0]))<1e-10
phys=dict(test='Capacitor energisation in a separate copy of the switched full grid',
    capacitor_reactive_power_var=float(settings['Qc']),capacitance_per_phase_F=float(settings['Cphase']),
    switch_time_s=sw,detected_start_s=start,start_offset_ms=(start-sw)*1000,
    measured_samples=len(tm),measured_fs_Hz=12800,raw_fs_Hz=float(settings['FsRaw']),
    candidate_count=1,matched_events=1,unmatched_candidates=0,
    detector_sha256=sha(pdroot/'pq_olay_detektoru.m'),physical_model_sha256=sha(physical_model),
    scope='One known-time simulated physical switching event. Not broad transient accuracy, field validation, or a transient training dataset.')
phys['detector_matches_frozen']=phys['detector_sha256']==sha(ROOT/'work_nov30/closure/Technical_Closure_20261129_233802_615/Detector_Validation_20261129_232307_876/pq_olay_detektoru.m')
assert phys['detector_matches_frozen']
(OUT/'physical_switching_validation_checked.json').write_text(json.dumps(phys,indent=2))
pd.DataFrame({'time_s':tm,**{f'v_{p}_V':vm[:,i] for i,p in enumerate('abc')},
              **{f'i_{p}_A':im[:,i] for i,p in enumerate('abc')},'residual_peak_pu':maxres}).to_csv(OUT/'physical_switching_measured_trace.csv',index=False)
fig,axs=plt.subplots(3,1,figsize=(10,8),sharex=True)
use=(tm>=sw-.01)&(tm<=sw+.06)
for i,p in enumerate('ABC'):
    axs[0].plot(tm[use]-sw,vm[use,i],label=p,lw=.9)
    axs[1].plot(tm[use]-sw,im[use,i],label=p,lw=.9)
axs[2].plot(tm[use]-sw,maxres[use],color='#724599');axs[2].axhline(.05,ls='--',color='black',label='0.05 peak-pu threshold')
for ax in axs:ax.axvline(0,ls=':',color='black');ax.grid(alpha=.2);ax.legend(fontsize=8)
axs[0].set_ylabel('PCC voltage (V)');axs[1].set_ylabel('Net PCC current (A)');axs[2].set_ylabel('Previous-cycle residual (peak pu)');axs[2].set_xlabel('Time relative to switching command (s)')
fig.suptitle('Physical capacitor energisation: saved 12.8 kHz measured outputs\nOne matched waveform-change candidate; not a field accuracy estimate',fontsize=12)
fig.tight_layout(rect=[0,0,1,.94]);fig.savefig(OUT/'physical_capacitor_switching_checked.png',dpi=180);fig.savefig(OUT/'physical_capacitor_switching_checked.pdf');plt.close(fig)
for name in ['physical_transient_frequency.csv','physical_transient_detector_summary.csv']:
    (OUT/name).write_bytes((pdroot/name).read_bytes())
print('PROVENANCE',S.to_string(index=False));print('DC WINDOWS',pd.DataFrame(summ).to_string(index=False));print('PHYSICAL',json.dumps(phys,indent=2));print('EOG',json.dumps(ep,indent=2))
