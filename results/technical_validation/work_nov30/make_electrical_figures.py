"""Measured-output plots from saved simulation MATs. No simulation or invented waveforms."""
from pathlib import Path
import hashlib,json
import numpy as np,pandas as pd,h5py
from scipy.integrate import cumulative_trapezoid
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'work_nov30/results/03_Electrical_Figures';OUT.mkdir(parents=True,exist_ok=True)
records=[('bulut_0006.mat','Measured-irradiance input (Oahu 2010-07-05)'),
         ('sag_d190_t230.mat','Controlled upstream voltage reduction'),
         ('hafif_yuk_adimi_0001.mat','P/Q demand increase'),
         ('ruzgar_turbulansi_0001.mat','Kaimal wind-turbulence input'),
         ('iec_eog_nominal_h_pwm.mat','Separate nominal-inertia EOG input')]
rows=[]
def text(h,path):return ''.join(chr(int(c)) for c in h[path][()].ravel())
for filename,title in records:
    f=ROOT/'work_nov30/raw_available'/filename
    if not f.is_file():f=ROOT/'work_nov30/returned_evidence/saved_evidence'/filename
    with h5py.File(f,'r') as h:
        # All selected files use the recorded PCC data structure.
        if 'sonuc' not in h:
            groups=[k for k in h if not k.startswith('#') and isinstance(h[k],h5py.Group) and 'kayit' in h[k]]
            assert len(groups)==1,(filename,list(h));prefix=groups[0]
        else:prefix='sonuc'
        keys=list(h[prefix+'/kayit']);print(filename,keys)
        t=h[prefix+'/kayit/V_sag/t'][()].ravel();v=h[prefix+'/kayit/V_sag/x'][()].T
        ti=h[prefix+'/kayit/pq_IPCC/t'][()].ravel();cur=h[prefix+'/kayit/pq_IPCC/x'][()].T
        assert np.allclose(t,ti,atol=1e-12) and v.shape==cur.shape and v.shape[1]==3
        assert abs(1/np.median(np.diff(t))-12800)<1e-4
        rt=np.arange(t[0]+.02,t[-1]+1e-10,.01)
        vr=np.column_stack([np.sqrt(np.maximum(0,(np.interp(rt,t,cumulative_trapezoid(v[:,i]**2,t,initial=0))-
            np.interp(rt-.02,t,cumulative_trapezoid(v[:,i]**2,t,initial=0)))/.02)) for i in range(3)])
        ir=np.column_stack([np.sqrt(np.maximum(0,(np.interp(rt,t,cumulative_trapezoid(cur[:,i]**2,t,initial=0))-
            np.interp(rt-.02,t,cumulative_trapezoid(cur[:,i]**2,t,initial=0)))/.02)) for i in range(3)])
        pu=vr/(400/np.sqrt(3))
        # Display interval selected deterministically around largest RMS change.
        event=float(rt[1:][np.argmax(np.abs(np.diff(vr.mean(axis=1))))]);start=max(t[0],event-.03);stop=min(t[-1],start+.12)
        mask=(t>=start)&(t<=stop)
        fig,axs=plt.subplots(4,1,figsize=(10,9),gridspec_kw={'height_ratios':[1,1,1.2,1.2]})
        colors=['#1976b8','#d67619','#734caa']
        for i,p in enumerate('ABC'):
            axs[0].plot(t[mask],v[mask,i],color=colors[i],lw=.85,label=p)
            axs[1].plot(t[mask],cur[mask,i],color=colors[i],lw=.85,label=p)
            axs[2].plot(rt,pu[:,i],color=colors[i],lw=1,label=p)
            axs[3].plot(rt,ir[:,i],color=colors[i],lw=1,label=p)
        axs[0].set_ylabel('PCC voltage (V)');axs[1].set_ylabel('Net PCC current (A)')
        axs[2].set_ylabel('PCC voltage RMS (pu)');axs[3].set_ylabel('Net PCC current RMS (A)')
        axs[2].axhline(.9,color='black',ls='--',lw=.8,label='Sag start 0.90 pu')
        axs[2].axhline(.92,color='gray',ls=':',lw=.8,label='Sag recovery 0.92 pu')
        axs[2].axhline(1.10,color='black',ls='-.',lw=.8,label='Swell start 1.10 pu')
        if 'wind' in title or 'EOG' in title:
            lo,hi=float(pu.min()),float(pu.max());pad=max(.0003,.1*(hi-lo))
            axs[2].set_ylim(lo-pad,hi+pad)
        for ax in axs:ax.grid(alpha=.2);ax.set_xlabel('Time in retained record (s)')
        axs[0].legend(ncol=3,loc='upper right',fontsize=8);axs[2].legend(fontsize=7,ncol=3)
        fig.suptitle(title+'\n20 ms integration RMS, refreshed every 10 ms',fontsize=12)
        fig.tight_layout(rect=[0,0,1,.94]);fig.savefig(OUT/f'{f.stem}_waveform_RMS.png',dpi=200);fig.savefig(OUT/f'{f.stem}_waveform_RMS.pdf');plt.close(fig)
        R=pd.DataFrame({'time_s':rt,**{f'v_{p}_rms_pu':pu[:,i] for i,p in enumerate('abc')},**{f'i_{p}_rms_A':ir[:,i] for i,p in enumerate('abc')}})
        R.to_csv(OUT/f'{f.stem}_RMS_trace.csv',index=False)
        pd.DataFrame({'time_s':t[mask],**{f'v_{p}_V':v[mask,i] for i,p in enumerate('abc')},**{f'i_{p}_A':cur[mask,i] for i,p in enumerate('abc')}}).to_csv(OUT/f'{f.stem}_waveform_zoom.csv',index=False)
        # Ten nominal cycles; low-order descriptors only, not IEEE grouping/aggregation.
        begin=1.0;idx=int(np.searchsorted(t,begin));n=2560
        V=np.fft.rfft(v[idx:idx+n],axis=0)*np.sqrt(2)/n
        I=np.fft.rfft(cur[idx:idx+n],axis=0)*np.sqrt(2)/n
        harmonic=np.arange(1,51);bins=harmonic*10
        Vh=np.abs(V[bins]);Ih=np.abs(I[bins])
        specs=[]
        for i,p in enumerate('abc'):
            for j,hh in enumerate(harmonic):specs.append(dict(phase=p,harmonic=hh,voltage_rms_V=Vh[j,i],current_rms_A=Ih[j,i],voltage_pct_fund=100*Vh[j,i]/Vh[0,i],current_pct_fund=100*Ih[j,i]/Ih[0,i]))
        pd.DataFrame(specs).to_csv(OUT/f'{f.stem}_harmonic_spectrum.csv',index=False)
        fig,axs=plt.subplots(2,1,figsize=(10,6),sharex=True)
        for i,p in enumerate('ABC'):
            axs[0].plot(harmonic[1:],100*Vh[1:,i]/Vh[0,i],'o-',ms=2,lw=.75,label=p,color=colors[i])
            axs[1].plot(harmonic[1:],100*Ih[1:,i]/Ih[0,i],'o-',ms=2,lw=.75,label=p,color=colors[i])
        axs[0].set_ylabel('Voltage harmonic / fundamental (%)');axs[1].set_ylabel('Current harmonic / fundamental (%)');axs[1].set_xlabel('Harmonic order')
        for ax in axs:ax.grid(alpha=.2);ax.legend(ncol=3,fontsize=8)
        fig.suptitle(f'{title}: PCC spectra\nSaved record window {t[idx]:.6f}–{t[idx+n-1]:.6f} s; source background distortion included',fontsize=11)
        fig.tight_layout(rect=[0,0,1,.92]);fig.savefig(OUT/f'{f.stem}_spectrum.png',dpi=200);fig.savefig(OUT/f'{f.stem}_spectrum.pdf');plt.close(fig)
        rows.append(dict(file_name=filename,raw_sha256=hashlib.sha256(f.read_bytes()).hexdigest(),samples=len(t),fs_Hz=12800,
            rms_method='one-cycle integral refreshed every half-cycle, nominal time grid',zoom_start_s=start,zoom_end_s=stop,
            spectrum_start_s=float(t[idx]),spectrum_sample_count=n,phase_min_pu=float(pu.min())))
pd.DataFrame(rows).to_csv(OUT/'figure_provenance.csv',index=False)
(OUT/'README.txt').write_text('Figures use actual saved simulated PCC voltage and net current. No new simulation.\n'
 'RMS timing reproduces the nominal-time-grid integration convention; this is not full IEC Class A.\n'
 'FFT uses ten nominal cycles and discrete bins, no harmonic grouping; spectra include the imposed source harmonics.\n'
 'Selected P/Q demand variation is not a physical breaker-switching transient validation.\n'
 'Wind/EOG records added from returned local evidence. High-irradiance diagnostics are processed separately.\n')
