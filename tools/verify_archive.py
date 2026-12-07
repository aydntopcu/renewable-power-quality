"""Read-only archive checks. Standard library only; never simulates or trains."""
from __future__ import annotations

import argparse
import ast
import csv
import hashlib
import json
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CLASSES = ('referans', 'sebeke', 'yuk', 'sebeke_yuk')
MODEL_HASH = 'acbce4588f1c5eb02bfb047b37b25791ff16f706c7d7076456b4c79c2ebc5a41'
EVIDENCE = Path('results/technical_validation/audit_nov29/bitirme')
BATCHES = {
    'prospective': {
        'folder': EVIDENCE / 'Prospective_Test_264_FINAL_20261129_104608',
        'features': 'prospective_features_96_264.csv', 'n': 264, 'correct': 252,
    },
    'supplementary': {
        'folder': EVIDENCE / 'Supplementary_Test_148_FINAL_20261129_095007',
        'features': 'supplementary_features_96_148.csv', 'n': 148, 'correct': 142,
    },
}
MODEL_FILES = {
    'model/grid_pq_master.slx':
        'd1943df7c46d39e73a88bf9fd92f25848b93890a5254e51695cd12e2e49bb3cb',
    'model/archived_prospective_264/grid_pq_master.slx':
        '99bb2b5f64148e2c751a065b471c9fc31cb8e89e4888690d9650c825d758688d',
}


def require(condition: bool, message: str) -> None:
    if not condition:
        raise ValueError(message)


def sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def read_csv(path: Path):
    with path.open(encoding='utf-8-sig', newline='') as handle:
        reader = csv.DictReader(handle)
        return reader.fieldnames, list(reader)


def load_batch(root: Path, name: str):
    spec = BATCHES[name]
    folder = root / spec['folder']
    model_path = folder / '04_Frozen_XGBoost/frozen_selected_model.json'
    feature_path = folder / '03_Features' / spec['features']
    prediction_path = folder / '04_Frozen_XGBoost/predictions.csv'
    require(sha256(model_path) == MODEL_HASH, f'{name}: frozen model hash mismatch')
    features = json.loads(model_path.read_text())['learner']['feature_names']
    require(len(features) == 96 and len(set(features)) == 96,
            f'{name}: expected 96 distinct model features')
    header, rows = read_csv(feature_path)
    require(header[-96:] == features, f'{name}: feature-column order mismatch')
    require(len(rows) == spec['n'], f'{name}: record count mismatch')
    names = [r['file_name'] for r in rows]
    require(len(set(names)) == len(names), f'{name}: duplicate record names')
    groups = {}
    for row in rows:
        require(row['target_4class'] in CLASSES, f'{name}: unknown target')
        require(all(math.isfinite(float(row[f])) for f in features),
                f'{name}: nonfinite feature in {row["file_name"]}')
        groups.setdefault(row['group_id'], []).append(row['target_4class'])
    require(all(len(v) == 4 and set(v) == set(CLASSES) for v in groups.values()),
            f'{name}: incomplete matched groups')
    _, saved = read_csv(prediction_path)
    require(len(saved) == len(rows), f'{name}: prediction-row count mismatch')
    predictions = {r['file_name']: r for r in saved}
    require(len(predictions) == len(saved) and set(predictions) == set(names),
            f'{name}: predictions do not match feature records')
    correct = 0
    for row in rows:
        pred = predictions[row['file_name']]
        require(pred['target_4class'] == row['target_4class'],
                f'{name}: stored target mismatch')
        require(pred['predicted_label'] in CLASSES, f'{name}: unknown prediction')
        is_correct = pred['predicted_label'] == row['target_4class']
        require(pred['correct'].lower() == str(is_correct).lower(),
                f'{name}: inconsistent stored correct flag')
        correct += is_correct
    require(correct == spec['correct'], f'{name}: archived accuracy mismatch')
    return dict(features=features, rows=rows, predictions=predictions,
                model_path=model_path, feature_path=feature_path,
                prediction_path=prediction_path, correct=correct, groups=len(groups))


def verify(root: Path):
    for path, digest in MODEL_FILES.items():
        require(sha256(root / path) == digest, f'Model snapshot hash mismatch: {path}')
    batches = {name: load_batch(root, name) for name in BATCHES}
    a, b = batches.values()
    require(not {r['file_name'] for r in a['rows']} & {r['file_name'] for r in b['rows']},
            'Prospective/supplementary record-name overlap')
    require(not {r['group_id'] for r in a['rows']} & {r['group_id'] for r in b['rows']},
            'Prospective/supplementary group overlap')
    for path in root.rglob('*.py'):
        if any(part in {'.git', '.venv', 'venv', 'reproduced_results'} for part in path.relative_to(root).parts):
            continue
        ast.parse(path.read_text(encoding='utf-8-sig'), filename=str(path))
    _, manifest = read_csv(root / 'results/task04/02_Cloud_Source_Day_Experiment/cloud_source_day_manifest.csv')
    days = {part: {r['source_day'] for r in manifest if r['partition'] == part}
            for part in ('train', 'validation', 'test')}
    require([len(days[p]) for p in days] == [8, 2, 2], 'Cloud source-day split mismatch')
    require(not days['train'] & days['validation'] and not days['train'] & days['test']
            and not days['validation'] & days['test'], 'Cloud source-day leakage')
    for name, batch in batches.items():
        n = len(batch['rows'])
        print(f'{name}: {n} records; {batch["groups"]} matched groups; '
              f'{batch["correct"]}/{n} correct = {100*batch["correct"]/n:.2f}%')
    print('Combined archived predictions: 394/412 = 95.63%')
    print('Model hashes, 96-feature order, finite values, stored predictions, Python syntax '
          'and cloud source-day separation: PASS')
    print('No simulation, fitting, model modification or fresh prediction performed.')
    return batches


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--root', type=Path, default=ROOT)
    args = parser.parse_args()
    verify(args.root.resolve())
