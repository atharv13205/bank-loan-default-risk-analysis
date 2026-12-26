import json
from pathlib import Path
import joblib
import pandas as pd

ROOT = Path(__file__).resolve().parents[1]
CLEAN_FILE = ROOT / "data" / "clean" / "credit_risk_clean_dataset.csv"
PROCESSED_DIR = ROOT / "data" / "processed"
MODEL_DIR = ROOT / "models"
SCORED_FILE = ROOT / "data" / "scored" / "scored_loans.csv"
LGD = 0.60  # assumption: a defaulted loan loses 60% of its amount (not in the data)
TIER_NAMES = ["Low", "Medium", "High", "Very high"]

def risk_bins(threshold):
    """Tier edges. The cost-based threshold is the edge between Medium and High."""
    return [0, 0.05, threshold, 0.50, 1.01]

def assign_tier(prob, threshold=0.17):
    return pd.cut(prob, bins=risk_bins(threshold), labels=TIER_NAMES, right=False)

def expected_loss(prob, amount, lgd=LGD):
    """Probability of default x loss given default x loan amount."""
    return prob * lgd * amount

def add_risk_columns(df, threshold):
    out = df.copy()
    out["risk_tier"] = assign_tier(out["default_prob"], threshold)
    out["expected_loss"] = expected_loss(out["default_prob"], out["loan_amnt"])
    out["actual_loss"] = out["loan_status"] * LGD * out["loan_amnt"]
    out["flagged_for_review"] = (out["default_prob"] >= threshold).astype(int)
    return out

def main():
    df = pd.read_csv(CLEAN_FILE)
    test = pd.read_csv(PROCESSED_DIR / "test.csv")
    oof = pd.read_csv(PROCESSED_DIR / "oof_predictions.csv")
    model_a = joblib.load(MODEL_DIR / "model_a.joblib")
    threshold = json.loads((MODEL_DIR / "thresholds.json").read_text())["model_a"]

    test_prob = model_a.predict_proba(test[list(model_a.feature_names_in_)])[:, 1]
    probs = pd.concat([
        oof.set_index("loan_id")["prob_model_a"],
        pd.Series(test_prob, index=test["loan_id"]),
    ])
    df["default_prob"] = df["loan_id"].map(probs)
    scored = add_risk_columns(df, threshold)
    scored["risk_tier"] = scored["risk_tier"].astype(str)
    scored["default_prob"] = scored["default_prob"].round(4)
    scored[["expected_loss", "actual_loss"]] = scored[["expected_loss", "actual_loss"]].round(2)

    SCORED_FILE.parent.mkdir(parents=True, exist_ok=True)
    scored.to_csv(SCORED_FILE, index=False)
    summary = scored.groupby("risk_tier").agg(
        loans=("loan_id", "count"),
        default_rate=("loan_status", "mean"),
        expected_loss=("expected_loss", "sum"),
    ).reindex(TIER_NAMES)
    summary["share_of_loss_%"] = summary["expected_loss"] / summary["expected_loss"].sum() * 100

    print("Loans without a score:", scored["default_prob"].isna().sum())
    print("Saved:", scored.shape, "->", SCORED_FILE)
    print("Total expected loss:", f"{scored['expected_loss'].sum():,.0f}")
    print(summary.round(3).to_string())

if __name__ == "__main__":
    main()