import numpy as np
import pandas as pd
from src.features import add_features, feature_lists, fill_gaps
from src.score import assign_tier, expected_loss
from src.train import best_threshold, total_cost

def test_add_features_flags_and_log_income():
    df = pd.DataFrame({
        "person_income": [10000, 20000],
        "person_age": [20, 40],
        "emp_length": [10, 3],                  # 10 years of work at age 20 is impossible
        "cb_person_cred_hist_length": [5, 4],   # 5 years of credit history at age 20 is impossible
    })
    out = add_features(df)
    assert out["emp_length_anomaly"].tolist() == [1, 0]
    assert out["cred_hist_anomaly"].tolist() == [1, 0]
    assert np.isclose(out.loc[0, "log_income"], np.log(10000))

def test_fill_gaps_uses_train_rows_only():
    train = pd.DataFrame({
        "loan_grade": ["A", "A", "A"],
        "emp_length": [2.0, 4.0, 0.0], "emp_length_missing": [0, 0, 1],
        "int_rate": [10.0, 12.0, 0.0], "int_rate_missing": [0, 0, 1],
    })
    test = pd.DataFrame({
        "loan_grade": ["A"],
        "emp_length": [99.0], "emp_length_missing": [1],
        "int_rate": [99.0], "int_rate_missing": [1],
    })
    new_train, new_test = fill_gaps(train, test)
    assert new_train.loc[2, "emp_length"] == 3.0   # median of the real train values 2 and 4
    assert new_test.loc[0, "emp_length"] == 3.0    # the test row gets the TRAIN median
    assert new_test.loc[0, "int_rate"] == 11.0     # grade A median of 10 and 12

def test_model_b_has_no_grade_or_interest_rate():
    cols = ["person_age", "int_rate", "int_rate_missing", "loan_grade_B", "loan_grade_C",
            "loan_amnt", "loan_id", "loan_status"]
    features_a, features_b = feature_lists(cols)
    assert "loan_id" not in features_a and "loan_status" not in features_a
    assert features_b == ["person_age", "loan_amnt"]

def test_total_cost_counts_missed_defaulters_more():
    y = [1, 1, 0, 0]
    prob = [0.9, 0.1, 0.8, 0.1]   # at 0.5: one missed defaulter, one wrong flag
    assert total_cost(y, prob, 0.5, cost_missed=5) == 5 + 1

def test_higher_miss_cost_gives_lower_threshold():
    rng = np.random.default_rng(0)
    y = rng.binomial(1, 0.3, 2000)
    prob = np.clip(y * 0.35 + rng.normal(0.3, 0.2, 2000), 0, 1)
    assert best_threshold(y, prob, cost_missed=10) <= best_threshold(y, prob, cost_missed=1)

def test_tier_edges():
    probs = pd.Series([0.0, 0.049, 0.05, 0.169, 0.17, 0.499, 0.50, 1.0])
    tiers = assign_tier(probs, threshold=0.17).astype(str).tolist()
    assert tiers == ["Low", "Low", "Medium", "Medium", "High", "High", "Very high", "Very high"]

def test_expected_loss_formula():
    assert np.isclose(expected_loss(0.5, 1000, lgd=0.6), 300.0)