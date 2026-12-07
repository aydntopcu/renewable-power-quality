# Reproducibility and Experimental Provenance

## Software Environment

MATLAB R2024b, Simulink, Simscape, Simscape Electrical including Specialized Power Systems, and Stateflow.

Python dependencies are listed in requirements.txt.
The two frozen-evaluation metadata files record Python 3.10.8, NumPy 2.2.6,
pandas 2.3.3, scikit-learn 1.7.2 and XGBoost 3.2.0. These are captured in
`requirements-frozen.txt` for the portable frozen evaluator. A complete environment
lockfile for all historical experiments is not available.

Start with `python tools/verify_archive.py` for a read-only check with no simulation,
training or fresh prediction. See [RUNNING.md](RUNNING.md) and
[EXPERIMENT_MAP.md](EXPERIMENT_MAP.md) for executable and archival entry points.

## Model Snapshots

Principal model: model/grid_pq_master.slx

SHA-256:
d1943df7c46d39e73a88bf9fd92f25848b93890a5254e51695cd12e2e49bb3cb

Prospective model: model/archived_prospective_264/grid_pq_master.slx

SHA-256:
99bb2b5f64148e2c751a065b471c9fc31cb8e89e4888690d9650c825d758688d

## Standard Recording Configuration

- Sampling frequency: 12.8 kHz.
- Initialisation interval: 5 seconds.
- Retained duration: 10 seconds.
- Three voltage and three current channels.
- 128000 samples per channel.
- Initial feature representation: 84 features.
- Extended feature representation: 96 features.

## Main Dataset

| Production batch | Records |
|---|---:|
| Initial dataset | 423 |
| Additional wind-profile dataset | 40 |
| Extended dataset | 264 |
| Prospective evaluation | 264 |
| Supplementary evaluation | 148 |
| Total | 1139 |

The prospective and supplementary evaluations use the same archived frozen classifier.

Frozen classifier SHA-256:
acbce4588f1c5eb02bfb047b37b25791ff16f706c7d7076456b4c79c2ebc5a41

## Experimental Separation

The principal frozen evaluation contains 412 records.
Controlled disturbance experiments and external-data comparisons are documented separately.
Different experimental datasets must not be pooled without accounting for their labels, sampling configurations and evaluation protocols.

## Execution Notes

Archived scripts may require local directory configuration.
Complete raw recordings and third-party source datasets are not intended for redistribution.
Historical scripts are not presented as a single-command reproduction pipeline.

Preserve archived model snapshots when performing new experiments.
Use separate working copies for model modifications.

## Provenance Limitations

Individual model hashes are not available for all historical records.
Some historical records retain only their documented production model path.
Model hashes identify archived snapshots rather than independently proving the origin of every recording.
