import json
from pathlib import Path
import joblib
import numpy as np
import pandas as pd

from sklearn.ensemble import HistGradientBoostingClassifier
from sklearn.metrics import (
    accuracy_score, average_precision_score, confusion_matrix,
    precision_score, recall_score, roc_auc_score,
)
from sklearn.model_selection import StratifiedKFold, cross_val_predict

from src.features import feature_lists

ROOT = Path(__file__).resolve().parents[1]
PROCESSED_DIR = ROOT / "data" / "processed"
MODEL_DIR = ROOT / "models"

SEED = 42
COST_MISSED = 5       # assumption: a missed defaulter costs 5 times a wrong flag
COST_WRONG_FLAG = 1

# Best settings found by the random search in notebook 05
PARAMS_A = {
    "l2_regularization": 0.04828424974818325,
    "learning_rate": 0.05347339822196823,
    "max_iter": 200,
    "max_leaf_nodes": 55,
    "min_samples_leaf": 22,
}
PARAMS_B = {
    "l2_regularization": 6.153085601625311,
    "learning_rate": 0.12857317697663637,
    "max_iter": 200,
    "max_leaf_nodes": 20,
    "min_samples_leaf": 47,
}

def make_model(params):
    return HistGradientBoostingClassifier(early_stopping=True, random_state=SEED, **params)


def total_cost(y_true, prob, threshold, cost_missed=COST_MISSED):
    """Missed defaulters cost more than wrongly flagged good loans."""
    pred = (np.asarray(prob) >= threshold).astype(int)
    tn, fp, fn, tp = confusion_matrix(y_true, pred, labels=[0, 1]).ravel()
    return fn * cost_missed + fp * COST_WRONG_FLAG

def best_threshold(y_true, prob, cost_missed=COST_MISSED):
    """Try every threshold from 0.01 to 0.99 and keep the cheapest."""
    grid = np.arange(0.01, 1.00, 0.01)
    costs = [total_cost(y_true, prob, t, cost_missed) for t in grid]
    return round(float(grid[int(np.argmin(costs))]), 2)

def test_row(name, y_true, prob, threshold):
    pred = (prob >= threshold).astype(int)
    return {
        "model": name,
        "threshold": threshold,
        "accuracy": accuracy_score(y_true, pred),
        "precision": precision_score(y_true, pred),
        "recall": recall_score(y_true, pred),
        "roc_auc": roc_auc_score(y_true, prob),
        "pr_auc": average_precision_score(y_true, prob),
        "cost": total_cost(y_true, prob, threshold),
    }

def main():
    train = pd.read_csv(PROCESSED_DIR / "train.csv")
    test = pd.read_csv(PROCESSED_DIR / "test.csv")
    features_a, features_b = feature_lists(train.columns)
    y_train, y_test = train["loan_status"], test["loan_status"]
    cv = StratifiedKFold(n_splits=5, shuffle=True, random_state=SEED)
    oof = pd.DataFrame({"loan_id": train["loan_id"], "loan_status": y_train})
    MODEL_DIR.mkdir(exist_ok=True)
    thresholds, test_prob = {}, {}
    for key, features, params in [("a", features_a, PARAMS_A), ("b", features_b, PARAMS_B)]:
        model = make_model(params)
        oof_prob = cross_val_predict(
            model, train[features], y_train, cv=cv, method="predict_proba", n_jobs=-1
        )[:, 1]
        oof["prob_model_" + key] = oof_prob
        thresholds["model_" + key] = best_threshold(y_train, oof_prob)

        model.fit(train[features], y_train)
        joblib.dump(model, MODEL_DIR / f"model_{key}.joblib")
        test_prob[key] = model.predict_proba(test[features])[:, 1]

    oof.to_csv(PROCESSED_DIR / "oof_predictions.csv", index=False)
    thresholds["cost_missed"] = COST_MISSED
    (MODEL_DIR / "thresholds.json").write_text(json.dumps(thresholds, indent=2))

    rows = [
        test_row("Model A", y_test, test_prob["a"], 0.5),
        test_row("Model A", y_test, test_prob["a"], thresholds["model_a"]),
        test_row("Model B", y_test, test_prob["b"], thresholds["model_b"]),
    ]
    print("Thresholds:", {k: v for k, v in thresholds.items() if k != "cost_missed"})
    print(pd.DataFrame(rows).round(3).to_string(index=False))

if __name__ == "__main__":
    main()
