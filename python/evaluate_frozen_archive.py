"""Portable frozen-model evaluation of the two archived feature tables; no fitting."""
from __future__ import annotations

import argparse
import csv
import json
import platform
import sys
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
from verify_archive import CLASSES, MODEL_HASH, load_batch, require, sha256


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--root', type=Path, default=ROOT)
    parser.add_argument('--dataset', choices=['both', 'prospective', 'supplementary'], default='both')
    parser.add_argument('--evaluate', action='store_true', help='Make fresh predictions using the frozen model; never fit.')
    parser.add_argument('--output', type=Path, help='New output directory; an existing path is refused.')
    args = parser.parse_args()
    root = args.root.resolve()
    selected = ['prospective', 'supplementary'] if args.dataset == 'both' else [args.dataset]
    batches = {name: load_batch(root, name) for name in selected}
    if not args.evaluate:
        print('Input/model checks passed. Add --evaluate for fresh frozen-model predictions.')
        return
    # Optional dependencies are deliberately imported only for actual prediction.
    import numpy as np
    import pandas as pd
    import xgboost as xgb

    timestamp = datetime.now(timezone.utc).strftime('%Y%m%d_%H%M%S_%f')
    output = args.output or root / 'reproduced_results' / ('frozen_' + timestamp)
    require(not output.exists(), f'Output already exists: {output}')
    output.mkdir(parents=True, exist_ok=False)
    metrics = []
    for name, batch in batches.items():
        model = xgb.Booster()
        model.load_model(batch['model_path'])
        matrix = pd.DataFrame(batch['rows'])[batch['features']].astype(float)
        probability = model.predict(xgb.DMatrix(matrix, feature_names=batch['features']))
        require(probability.shape == (len(matrix), 4), f'{name}: unexpected prediction shape')
        require(np.isfinite(probability).all(), f'{name}: nonfinite probabilities')
        predicted = probability.argmax(axis=1)
        results = []
        for i, row in enumerate(batch['rows']):
            label = CLASSES[int(predicted[i])]
            expected = batch['predictions'][row['file_name']]['predicted_label']
            require(label == expected, f'{name}: fresh prediction differs for {row["file_name"]}; inspect package versions')
            results.append(dict(file_name=row['file_name'], target_4class=row['target_4class'],
                                predicted_label=label, correct=label == row['target_4class']))
        correct = sum(r['correct'] for r in results)
        pd.DataFrame(results).to_csv(output / (name + '_predictions.csv'), index=False)
        metrics.append(dict(dataset=name, n=len(results), correct=correct, accuracy=correct/len(results)))
        require(sha256(batch['model_path']) == MODEL_HASH, f'{name}: model file changed')
        print(f'{name}: {correct}/{len(results)}; fresh predictions match the archive')
    pd.DataFrame(metrics).to_csv(output / 'metrics.csv', index=False)
    (output / 'environment.json').write_text(json.dumps(dict(
        python=platform.python_version(), numpy=np.__version__, pandas=pd.__version__,
        xgboost=xgb.__version__, model_sha256=MODEL_HASH, fitted=False,
        scope='Existing archived features; no new simulation or raw-waveform extraction.'), indent=2))
    print('Saved:', output)


if __name__ == '__main__':
    main()
