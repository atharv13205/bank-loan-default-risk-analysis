from pathlib import Path
import numpy as np
import pandas as pd
from sklearn.model_selection import train_test_split

ROOT = Path(__file__).resolve().parents[1]
CLEAN_FILE = ROOT / "data" / "clean" / "credit_risk_clean_dataset.csv"
PROCESSED_DIR = ROOT / "data" / "processed"
SEED = 42
TEXT_COLS = ["person_home_ownership", "loan_intent", "loan_grade", "cb_person_default_on_file"]

def add_features(df):
    """Add log income and two anomaly flags. Each uses one row only, so nothing can leak."""
    out = df.copy()
    out["log_income"] = np.log(out["person_income"])
    out["emp_length_anomaly"] = (out["emp_length"] > out["person_age"] - 16).astype(int)
    out["cred_hist_anomaly"] = (out["cb_person_cred_hist_length"] > out["person_age"] - 18).astype(int)
    return out

def split_data(df):
    """80/20 split with the same default share in both parts. The ID and target are not inputs."""
    X = df.drop(columns=["loan_id", "loan_status"])
    y = df["loan_status"]
    return train_test_split(X, y, test_size=0.2, random_state=SEED, stratify=y)

def fill_gaps(X_train, X_test):
    """Fill missing emp_length and int_rate. The fill values come from TRAIN rows only."""
    X_train, X_test = X_train.copy(), X_test.copy()

    emp_median = X_train.loc[X_train["emp_length_missing"] == 0, "emp_length"].median()
    rate_median = (
        X_train.loc[X_train["int_rate_missing"] == 0].groupby("loan_grade")["int_rate"].median()
    )

    for data in (X_train, X_test):
        data.loc[data["emp_length_missing"] == 1, "emp_length"] = emp_median
        rows = data["int_rate_missing"] == 1
        data.loc[rows, "int_rate"] = data.loc[rows, "loan_grade"].map(rate_median)
    return X_train, X_test

def encode(X_train, X_test):
    """Turn text columns into 0/1 columns. The test set gets exactly the train columns."""
    X_train = pd.get_dummies(X_train, columns=TEXT_COLS, drop_first=True, dtype=int)
    X_test = pd.get_dummies(X_test, columns=TEXT_COLS, drop_first=True, dtype=int)
    X_test = X_test.reindex(columns=X_train.columns, fill_value=0)
    return X_train, X_test

def feature_lists(columns):
    """Model A uses every input. Model B leaves out grade and interest rate."""
    features_a = [c for c in columns if c not in ("loan_id", "loan_status")]
    features_b = [c for c in features_a if not c.startswith(("loan_grade", "int_rate"))]
    return features_a, features_b

def build(clean_file=CLEAN_FILE, out_dir=PROCESSED_DIR):
    df = add_features(pd.read_csv(clean_file))
    X_train, X_test, y_train, y_test = split_data(df)
    X_train, X_test = fill_gaps(X_train, X_test)
    X_train, X_test = encode(X_train, X_test)

    train = X_train.assign(loan_id=df.loc[X_train.index, "loan_id"], loan_status=y_train)
    test = X_test.assign(loan_id=df.loc[X_test.index, "loan_id"], loan_status=y_test)

    out_dir = Path(out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)
    train.to_csv(out_dir / "train.csv", index=False)
    test.to_csv(out_dir / "test.csv", index=False)

    features_a, features_b = feature_lists(train.columns)
    print("Train:", train.shape, "| Test:", test.shape)
    print("Default rate % - train:", round(y_train.mean() * 100, 2), "| test:", round(y_test.mean() * 100, 2))
    print("Model A inputs:", len(features_a), "| Model B inputs:", len(features_b))
    print("Saved train.csv and test.csv in", out_dir)
    return train, test

if __name__ == "__main__":
    build()