# Experiment, Input and Evidence Map

This map separates portable short checks from historical experiments. Paths are
relative to the repository root. Existing experimental populations remain separate.

| Purpose | Code / entry point | Inputs and evidence | Execution scope |
|---|---|---|---|
| Archive verification | `tools/verify_archive.py` | Included models, feature tables, predictions and cloud manifest | Read-only; standard library only |
| Frozen 264 / 148 predictions | `python/evaluate_frozen_archive.py` | `results/technical_validation/audit_nov29/bitirme/` | Check-only by default; `--evaluate` enables inference, never training |
| Original prospective evaluator | `python/prospective_264/bitirme_prospective_test_264.py` | `--features`, `--partial` (241-record historical table), `--model` | Preserved original; needs the partial-table input |
| Original supplementary evaluator | `python/supplementary_148/bitirme_ek_test_148.py` | `--features`, `--model` | Preserved original |
| 264-record simulation queue | `matlab/prospective_264/pq_yeni_test_264.m` | Model, measurement helper, baseline/template MAT files and local output directory | Long simulation queue; do not use for a short check |
| 148-record simulation queue | `matlab/supplementary_148/pq_ek_test_32saat.m` | Corresponding templates and local output directory | Long simulation queue |
| 96-feature extraction | `matlab/prospective_264/bitirme_yeni_test_96_ozellik.m`; supplementary counterpart | Raw batch recordings, original feature CSV and frozen model JSON | Re-extracts features; needs local raw inputs |
| Electrical detector analysis | `matlab/prospective_264/bitirme_264_detektor_analizi.m`; supplementary counterpart | Record inventory and raw waveforms | MATLAB analysis, not model fitting |
| Cloud source-day experiment | `results/technical_validation/work_nov30/cloud_day_experiment.py` | Historical 727-feature table and measured-input cloud recordings | Historical training experiment; not run by the short verifier |
| Cloud split and metrics | `results/task04/02_Cloud_Source_Day_Experiment/` | Source-day manifest and saved confusion/metric tables | Included evidence: 8/2/2 cloud days, test cloud support 2 |
| Frozen SHAP and baselines | `results/technical_validation/work_nov30/analyze_frozen_model.py` | Historical feature tables plus archived frozen-model evaluations | Historical workspace paths; results in `results/task04/01_SHAP_and_Baselines/` |
| Initial / cloud SHAP | `results/technical_validation/work_nov30/explain_initial_and_cloud_models.py` | Initial and cloud models and historical feature tables | Results in `results/task04/07_Initial_and_Cloud_Explanations/` |
| Amplitude normalisation | `results/normalization_results/normalization_analysis.py` | Original feature tables, measurement-reference table and historical ZIP inputs | Separate controlled comparison; saved metrics included |
| Physical switching classification | `results/dynamic36_analysis/`, `results/dynamic36_results/` | Separate 36-record experiment and feature tables | Not pooled with the principal 1,139-record collection |
| Controlled PQ type classification | `results/controlled_pq/` | Mathematical PQ waveforms and prescribed partitions | Separate from circuit-derived physical-cause classification |
| External electrical comparisons | `results/task06/task6_existing_audit.py`; `task6_spectral_recheck.py` | Original external data / retained local source records | Requires source inputs; evidence and claim registry included |
| Report figures | `figures/final_report/` | SVG figures and corresponding result evidence | Figure archive; no simulation needed to view |

## Historical source-copy names

Two `original_feature_source.m` files under archived `veri_analizi/kaynak_kodlar/`
contain a primary function whose name differs from the archive-copy filename.
They are retained source copies, not MATLAB entry points. Use the matching named
function file or a separately named working copy when executing them. Do not rename
archived evidence files in place merely to make them look executable.

## Frozen environment provenance

The versions in `requirements-frozen.txt` come from both of these files:

- `results/technical_validation/audit_nov29/bitirme/Prospective_Test_264_FINAL_20261129_104608/04_Frozen_XGBoost/experiment_info.json`
- `results/technical_validation/audit_nov29/bitirme/Supplementary_Test_148_FINAL_20261129_095007/04_Frozen_XGBoost/experiment_info.json`

These records describe those evaluations. Other experiments may have used different
environments; no single environment is claimed to reproduce all archived workflows.
