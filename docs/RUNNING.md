# Running and Checking the Research Archive

## 1. Short read-only verification

Requirements: Python 3.10 or later. No pip packages or MATLAB installation are needed.
Run from the repository root:

```bash
python tools/verify_archive.py
```

Expected stored-prediction totals:

| Batch | Records | Matched groups | Correct |
|---|---:|---:|---:|
| Prospective | 264 | 66 | 252 |
| Supplementary | 148 | 37 | 142 |
| Combined | 412 | 103 | 394 |

The verifier checks snapshot hashes, model feature order, finite feature values,
complete four-condition groups, unique file names, saved-label consistency, cloud
source-day separation, and Python source syntax. It does not prove that all physical
model assumptions are valid, reprocess raw waveforms, or execute the MATLAB code.

The two cloud test cases come from two separate days. This is a cloud-source-day
holdout with a small positive test support, not an all-class field-day evaluation.

## 2. Reproduce frozen predictions using included feature tables

Use an isolated Python environment. The archived evaluation metadata records Python
3.10.8, NumPy 2.2.6, pandas 2.3.3, scikit-learn 1.7.2 and XGBoost 3.2.0.
`requirements-frozen.txt` records these four package versions for this task only;
it is not a lockfile for all historical analyses.

```bash
python -m venv .venv
```

Activate on Windows PowerShell:

```powershell
.\.venv\Scripts\Activate.ps1
```

Activate on macOS/Linux:

```bash
source .venv/bin/activate
```

Then run:

```bash
python -m pip install -r requirements-frozen.txt
python python/evaluate_frozen_archive.py
python python/evaluate_frozen_archive.py --evaluate
```

The first evaluator command checks inputs only. The second performs inference using
the archived classifier. It never fits a model. The two input tables and classifiers
are included under `results/technical_validation/audit_nov29/bitirme/`.

Optional arguments:

```bash
python python/evaluate_frozen_archive.py --dataset prospective --evaluate
python python/evaluate_frozen_archive.py --dataset supplementary --evaluate
```

Outputs go into a newly created timestamped folder under `reproduced_results/`.
An existing `--output` directory is refused. Fresh predictions must match the saved
labels; if they do not, inspect the package versions and inputs rather than silently
replacing archived results. Model hashes are checked before and after inference.

## 3. MATLAB model and historical entry points

MATLAB R2024b, Simulink, Simscape, Simscape Electrical with Specialized Power Systems,
and Stateflow were used. The primary snapshot is `model/grid_pq_master.slx`.
The prospective snapshot is kept separately under `model/archived_prospective_264/`.

Historical MATLAB entry points are indexed in [EXPERIMENT_MAP.md](EXPERIMENT_MAP.md).
They are retained as research evidence. Some require raw `.mat` recordings, scenario
templates, or experiment-specific paths that are not included in the public archive.
The placeholder `C:\Users\USER\...` is not a portable input location.

Before using a historical script:

1. Make a separate working copy; keep archived model/code snapshots unchanged.
2. Read its header and configure the documented input and output paths.
3. Supply the corresponding raw recordings and scenario templates where required.
4. Add only the selected experiment's helper directory to MATLAB's path.
5. Confirm `which grid_pq_master -all` and the loaded model path before any execution.

Do not add every historical directory recursively: duplicate helper/model names can
shadow one another. Do not start `pq_yeni_test_264` or `pq_ek_test_32saat` merely to
check the archive. These are long simulation queues, not short verification commands.

## 4. Analyses requiring additional inputs

Raw-signal feature extraction, full simulation reproduction, cloud input reconstruction,
and third-party waveform reanalysis require inputs beyond the public feature tables.
Third-party data should be obtained from the original sources under their terms.
See `results/task06/Source_and_Claim_Registry.csv` for source-specific scope limits.

Historical scripts inside `results/` and `veri_analizi/` may refer to the original
workspace layout or input ZIP archives. They are not implicitly portable because
their source code is available. The new frozen evaluator avoids those historical
paths for the two evaluations that can be reproduced from included feature tables.

## 5. Status of the portable helpers

`verify_archive.py` and the evaluator's check-only mode were checked against the
public archive. MATLAB simulations were not rerun for this documentation update.
The optional inference mode requires XGBoost and is not a new training experiment.
Runtime verification performed for each release should be recorded separately from
the original research results.
