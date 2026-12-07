# Experimental Results

## Frozen Physical-Cause Classification

| Evaluation | Correct | Total | Accuracy |
|---|---:|---:|---:|
| Prospective | 252 | 264 | 95.45% |
| Supplementary | 142 | 148 | 95.95% |
| Combined | 394 | 412 | 95.63% |
| Electrical baseline | 395 | 412 | 95.87% |
| Amplitude baseline | 240 | 412 | 58.25% |

## Task 1 - Physical Modelling

Renewable-integrated distribution network, physical scenario generation and dataset provenance.

Evidence: results/task01 and results/technical_validation.

## Task 2 - Electrical Validation

LCL filtering, harmonic spectra, PWM behaviour, DC-link regulation and numerical time-step sensitivity.

Measured switching-frequency current attenuation: approximately 88.88%.

Evidence: results/technical_validation and figures/final_report.

## Task 3 - Disturbance Detection

| Controlled evaluation | Accuracy |
|---|---:|
| Voltage sag detection | 98.71% |
| Voltage swell detection | 98.71% |

Transient candidates are distinguished from independently verified physical events.

Evidence: results/task03.

## Task 4 - Classification and Interpretation

RMS, FFT, Haar DWT, XGBoost, permutation tests and SHAP interpretation.

Amplitude normalisation and controlled disturbance experiments.

Evidence directories:

- results/task04
- results/task04_additional
- results/controlled_pq
- results/dynamic36_analysis
- results/dynamic36_results
- results/normalization_results
- results/normalization_source
- results/conditional_evaluation

## Task 5 - Robustness and Generalisation

Frozen prospective and supplementary evaluation, noise sensitivity, baseline comparisons and operating-condition analysis.

Evidence: results/task05 and historical analysis directories.

## Task 6 - External Recorded-Data Comparisons

Selected external electrical recordings and cross-domain comparisons.

These experiments do not establish comprehensive field classification accuracy.

Evidence: results/task06.

## Scientific Interpretation

All reported metrics are conditional on their experimental definitions.
Physical-cause classification and disturbance-type detection are distinct tasks.
Electrical baselines remain important for interpreting machine learning performance.
The proposed CNN comparison was not completed within the present study.
