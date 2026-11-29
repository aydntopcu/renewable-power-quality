from pathlib import Path

import numpy as np
import pandas as pd
import xgboost
from sklearn.metrics import (
    accuracy_score,
    classification_report,
    confusion_matrix,
    f1_score,
)

folder = Path(__file__).resolve().parent
data = pd.read_csv(folder / "xgb_pcc_features.csv")

classes = ["sebeke_cukuru", "yuk_adimi", "ruzgar_turbulansi"]
class_ids = {name: index for index, name in enumerate(classes)}
features = data.drop(columns=["run_id", "cause_label", "split"])
labels = data["cause_label"].map(class_ids)

assert features.shape == (180, 84), features.shape
assert data["run_id"].is_unique, "Tekrarlanan kosu kimligi var."
assert labels.notna().all(), "Beklenmeyen sinif etiketi var."
assert np.isfinite(features.to_numpy(dtype=float)).all(), "Gecersiz ozellik var."
assert set(data["split"]) == {"train", "validation", "test"}

for split, expected in {"train": 42, "validation": 9, "test": 9}.items():
    counts = data.loc[data["split"] == split, "cause_label"].value_counts()
    assert counts.reindex(classes, fill_value=0).eq(expected).all(), counts

train = data["split"].eq("train")
model = xgboost.XGBClassifier(
    objective="multi:softprob",
    n_estimators=100,
    max_depth=3,
    learning_rate=0.05,
    tree_method="hist",
    random_state=20261116,
    n_jobs=1,
)
model.fit(features.loc[train], labels.loc[train])

output = folder / "ilk_xgb_sonuclari"
output.mkdir(exist_ok=True)
model.save_model(output / "xgb_model.json")
metrics = []

print(f"XGBoost surumu: {xgboost.__version__}")
for split in ["validation", "test"]:
    mask = data["split"].eq(split)
    actual = labels.loc[mask]
    predicted = model.predict(features.loc[mask])

    accuracy = accuracy_score(actual, predicted)
    macro_f1 = f1_score(actual, predicted, average="macro")
    matrix = pd.DataFrame(
        confusion_matrix(actual, predicted, labels=range(len(classes))),
        index=classes,
        columns=classes,
    )
    matrix.index.name = "actual"
    report = classification_report(
        actual,
        predicted,
        labels=list(range(len(classes))),
        target_names=classes,
        zero_division=0,
        output_dict=True,
    )

    metrics.append(
        {"split": split, "n_runs": int(mask.sum()),
         "accuracy": accuracy, "macro_f1": macro_f1}
    )
    matrix.to_csv(output / f"{split}_confusion_matrix.csv")
    pd.DataFrame(report).T.to_csv(output / f"{split}_class_metrics.csv")

    predictions = data.loc[mask, ["run_id", "cause_label"]].copy()
    predictions["predicted_label"] = [classes[int(i)] for i in predicted]
    predictions.to_csv(output / f"{split}_predictions.csv", index=False)

    print(f"\n{split.upper()} | {mask.sum()} kosu")
    print(f"Accuracy: {accuracy:.4f} | Macro-F1: {macro_f1:.4f}")
    print(matrix.to_string())

pd.DataFrame(metrics).to_csv(output / "metrics.csv", index=False)
print(f"\nSonuclar: {output}")