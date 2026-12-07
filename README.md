# Data-Driven Analysis of the Physical Root Causes of Power Quality Disturbances in Renewable Energy Systems

**Author:** Zehra Aydan Topçu

**Academic Supervisor:** Lect. Basri Erdoğan

**Institution:** İstanbul Kültür University

**Department:** Electrical and Electronics Engineering

**Course:** EE0800 - Graduation Project

**Academic Year:** 2026-2027

## Project Overview

This research investigates the identification of the physical root causes of power quality disturbances in renewable-energy-integrated distribution networks using electrical system modelling, signal processing and machine learning.

The study distinguishes between observable power quality disturbance types and their underlying physical causes. Three-phase voltage and current measurements at the point of common coupling (PCC) are used to investigate whether disturbances originating from renewable generation, load variations and upstream grid conditions can be differentiated.

## Start Here: Check the Archived Results

From the repository root, run the following short, read-only check with Python 3.10 or later:

```bash
python tools/verify_archive.py
```

This uses only Python's standard library. It checks the two Simulink snapshot hashes,
the frozen classifier hashes, the 264/148 feature-table schemas, stored predictions,
and the cloud source-day separation. It does **not** launch MATLAB, simulate, train,
change the model, or make fresh predictions.

To make fresh predictions from the **existing archived features**, use a virtual
environment and the recorded frozen-evaluation dependency subset:

```bash
python -m pip install -r requirements-frozen.txt
python python/evaluate_frozen_archive.py --evaluate
```

The evaluator refuses to overwrite an existing output directory, never calls a
training method, and checks fresh labels against the archived labels. Without
`--evaluate`, it checks inputs only. This reproduces the two frozen feature-table
evaluations, not the preceding raw-waveform simulations or every research experiment.

See [docs/RUNNING.md](docs/RUNNING.md) for commands and input requirements, and
[docs/EXPERIMENT_MAP.md](docs/EXPERIMENT_MAP.md) for the evidence/source-code map.

## Research Objectives

- Develop a physically representative renewable-energy-integrated distribution network.
- Investigate electrical behaviour associated with different disturbance mechanisms.
- Detect voltage sags, swells and transient candidates.
- Extract time-domain, frequency-domain and wavelet-based features.
- Evaluate machine learning models against interpretable electrical baselines.
- Investigate classification robustness, generalisation and feature importance.
- Assess selected methods using externally recorded electrical measurements.

## System Architecture

The implemented MATLAB/Simulink model incorporates:

- A 25 kV upstream grid.
- A 500 kVA, 25 kV/400 V distribution transformer.
- A 300 m low-voltage underground feeder.
- An approximately 83 kWp photovoltaic generation system.
- A switching-device PV inverter operating at 10 kHz.
- An LCL output filter.
- A Type 4 wind generation system.
- DC-link voltage regulation and current control.
- Voltage-dependent reactive power control.
- Three-phase PCC voltage and current measurements.

The principal production model uses a switching-device representation for the PV inverter and an averaged representation for the wind generation converter.

## Research Methodology

1. Physical system modelling and electrical validation.
2. Environmental and electrical scenario generation.
3. Acquisition of three-phase voltage and current recordings.
4. Electrical disturbance detection.
5. RMS, FFT and Haar discrete wavelet transform feature extraction.
6. XGBoost classification and baseline comparisons.
7. Feature importance and SHAP-based interpretation.
8. Independent evaluation, robustness analysis and external-data comparisons.

## Dataset and Experimental Design

The principal simulation collection comprises 1,139 records across five production batches.

The standard recording configuration uses:

| Parameter | Configuration |
|---|---|
| Sampling frequency | 12.8 kHz |
| Retained recording duration | 10 seconds |
| Initialisation interval | 5 seconds |
| Measurement channels | 6 |
| Samples per channel | 128,000 |
| Initial feature representation | 84 features |
| Extended feature representation | 96 features |

The extended feature representation incorporates 12 event-related change features.

The prospective and supplementary evaluations contain 264 and 148 records, respectively. Both evaluations use the same archived frozen XGBoost classifier.

Separate controlled experiments investigate disturbance detection, amplitude normalisation, switching-related behaviour and classification sensitivity.

## Selected Results

| Evaluation | Result |
|---|---:|
| Frozen XGBoost - prospective evaluation | 95.45% |
| Frozen XGBoost - supplementary evaluation | 95.95% |
| Combined frozen evaluation, 412 records | 95.63% |
| Electrical baseline, 412 records | 95.87% |
| Amplitude-based baseline, 412 records | 58.25% |
| LCL switching-frequency current attenuation | Approximately 88.88% |
| Controlled voltage sag detection accuracy | 98.71% |
| Controlled voltage swell detection accuracy | 98.71% |

These results correspond to specific experimental configurations and should not be interpreted as universal field classification performance.

## Electrical Waveforms and Validation

The electrical investigations include:

- Cloud-induced irradiance transitions.
- Extreme wind gusts and turbulent wind profiles.
- Upstream voltage sags.
- Load switching.
- PWM frequency transitions.
- Capacitor energisation.
- Harmonic spectra and LCL filter performance.
- DC-link voltage and current-limit behaviour.
- Numerical time-step sensitivity.

Representative electrical waveforms and report figures are available in [figures/final_report](figures/final_report/).

## Experimental Evidence

| Research task | Evidence |
|---|---|
| Task 1 | Physical modelling and dataset provenance |
| Task 2 | LCL filtering, harmonics and electrical validation |
| Task 3 | Sag, swell and transient detection |
| Task 4 | Feature extraction, classification and interpretation |
| Task 5 | Robustness and generalisation experiments |
| Task 6 | External recorded-data comparisons |

The experimental evidence is organised under [results](results/) and the historical analysis directories.

## Repository Structure

| Directory | Description |
|---|---|
| model/ | Principal model and archived prospective model |
| matlab/ | MATLAB simulation and signal-processing implementations |
| python/ | Machine learning and evaluation implementations |
| results/ | Experimental results and validation evidence |
| figures/ | Report figures and electrical waveforms |
| veri_analizi/ | Earlier analysis implementations and results |
| dogrulama_r2024b/ | Earlier switching-model validation package |
| arsiv/ | Historical model versions and documentation |

Historical directories retain their original naming conventions to preserve the development history.

## Model Versions

### Principal production model

[Download the principal Simulink model](model/grid_pq_master.slx)

SHA-256:

````text
d1943df7c46d39e73a88bf9fd92f25848b93890a5254e51695cd12e2e49bb3cb
````

### Archived prospective model

[Download the archived prospective model](model/archived_prospective_264/grid_pq_master.slx)

SHA-256:

````text
99bb2b5f64148e2c751a065b471c9fc31cb8e89e4888690d9650c825d758688d
````

The two model snapshots are retained separately to preserve experimental provenance.

## Software Requirements

### MATLAB

- MATLAB R2024b
- Simulink
- Simscape
- Simscape Electrical, including Specialized Power Systems
- Stateflow

### Python

- NumPy
- pandas
- SciPy
- scikit-learn
- XGBoost
- Matplotlib
- h5py

Install the listed dependencies using:

````bash
pip install -r requirements.txt
````

The recorded dependency versions for the two frozen evaluations are provided in
`requirements-frozen.txt`. Historical versions for other analyses are not fully locked.

## Reproducibility

The repository provides model snapshots, analysis implementations, selected feature datasets, experimental metrics and supporting validation evidence.

Some archived scripts retain experiment-specific directory structures and require local input paths to be configured before execution.

Complete raw simulation recordings and externally sourced datasets are not intended for distribution as part of this repository.

Model snapshots and frozen classifiers are retained to support experimental traceability.

The archived implementations are not presented as a single-command reproduction pipeline.

## Research Limitations

- The principal machine learning experiments are based on simulation-generated data.
- External-data evaluations provide selected cross-domain comparisons rather than comprehensive field validation.
- Classification performance depends on operating conditions, measurement characteristics and disturbance severity.
- Controlled mathematical disturbance experiments do not fully represent physical switching phenomena.
- SHAP values describe model behaviour and do not independently establish physical causality.
- The proposed CNN comparison was not completed within the present study.
- Generalisation across arbitrary renewable-energy systems remains an open research question.

## Acknowledgements and Contributions

The author gratefully acknowledges the academic supervision and technical contributions of Lect. Basri Erdoğan, particularly his contributions to the refinement of the Simulink model and the electrical system validation process.

The repository preserves the model development history and distinguishes the principal experimental snapshots from earlier versions.

## Citation

Topçu, Z. A. (2026). *Data-Driven Analysis of the Physical Root Causes of Power Quality Disturbances in Renewable Energy Systems*. Graduation Project, Department of Electrical and Electronics Engineering, İstanbul Kültür University.

## Repository Status

Graduation project research archive, December 2026.

The repository is provided for academic documentation and research reference. Third-party datasets and software components remain subject to their respective terms and conditions.
