# Bank Loan Default and Credit Risk Analysis

I wanted to answer two simple questions a bank cares about: **which borrowers are likely to default, and how much money is at risk?**

I cleaned the data, explored it with SQL and Python, built models to predict default, and turned the predictions into risk tiers and an expected loss figure. The results are shown in a Power BI dashboard.

![Dashboard](dashboard/Dashboard.png)

## Data

- Source: [Credit Risk Dataset on Kaggle](https://www.kaggle.com/datasets/laotse/credit-risk-dataset)
- Raw file: 32,581 loans. After cleaning: **32,409 loans**, one row per loan.
- Target: `loan_status` (1 = defaulted, 0 = repaid). **21.87%** of loans defaulted.
- Because only about 1 in 5 loans default, a model that always says "repaid" is 78% accurate and catches nobody. So I did not trust accuracy alone.

## What I did

1. **Cleaning** (Google Sheets): removed 172 bad rows (duplicates, impossible ages and employment lengths), flagged missing values, filled employment length with the median, and filled interest rate with the median of its loan grade.
2. **SQL analysis** (SQLite): default rate by grade, home ownership, loan burden, age, loan purpose and more.
3. **Notebooks** (Python): checks, charts, features, models, evaluation and risk scoring.
4. **Scripts and tests**: the same pipeline as scripts in `src/`, with 7 tests that run automatically on GitHub Actions.
5. **Dashboard** (Power BI): one page with the key results.

## What I found

- **Loan grade** matters most. The default rate goes from 9.96% (grade A) to 98.44% (grade G), with a big jump from grade C (20.76%) to D (59.05%).
- **Loan burden** (loan as a share of income) has a clear cliff at 30%: 20.98% default below it and 61.93% above it. This still holds inside the same grade.
- **Renters** default most (31.61%) and make up about 73% of all defaults.
- **Interest rate** mostly repeats the grade. Inside one grade it adds almost nothing.
- **Previous default** looks twice as risky (37.86% against 18.44%), but the gap disappears inside the same grade, so it is mostly the grade.
- Age and credit history length are weak signals.

## Models

I compared two versions:

- **Model A** uses all 27 inputs.
- **Model B** leaves out grade and interest rate (19 inputs), because a lender sets those after judging the risk. It shows what applicant and loan details can predict alone.

I started with a baseline and logistic regression, then tried Random Forest, Extra Trees and HistGradientBoosting. **HistGradientBoosting** was the best for both (5-fold cross-validation ROC-AUC 0.943 for A and 0.894 for B).

Things I tried that did **not** help, so I left them out: three extra features, class weights (they made the probabilities worse) and calibration.

### Choosing the threshold

At the usual 0.5 cut-off the model misses too many defaulters. I assumed a missed defaulter costs **5 times** as much as turning down a good applicant, and chose the cheapest threshold on the training data: **0.17**. Results on the 6,482 test loans the model had never seen (Model A):

| Threshold | Precision | Recall | ROC-AUC | PR-AUC | Cost |
|---|---|---|---|---|---|
| 0.50 | 0.965 | 0.739 | 0.950 | 0.908 | 1,888 |
| **0.17** | **0.711** | **0.852** | 0.950 | 0.908 | **1,541** |

Recall goes from 74% to 85%, and the cost drops about 18%. The price is more good applicants flagged (491 against 38). The best threshold depends on the cost ratio: 0.25 at 3-to-1 and 0.09 at 10-to-1.

Model B at 0.17 on the test set: precision 0.539, recall 0.833, ROC-AUC 0.909, cost 2,195.

The most important inputs (permutation importance) are loan burden, income, interest rate and renting.

## Risk tiers and expected loss

Every loan got a default probability from a model that never trained on it. I grouped loans into four tiers:

| Tier | Loans | Actual default rate | Share of expected loss |
|---|---|---|---|
| Low (below 5%) | 15,177 | 2.07% | 3.6% |
| Medium (5% to 17%) | 8,760 | 9.37% | 9.5% |
| High (17% to 50%) | 3,107 | 25.30% | 10.0% |
| Very high (50% and above) | 5,365 | 96.31% | 77.0% |

- The High and Very high tiers are 26% of loans but hold **84% of all defaults** and 87% of the expected loss.
- Expected loss = probability of default × loss given default × loan amount. With a 60% loss assumption it is **45.7 million** out of 310.9 million lent (about 14.7%). The actual loss on the same basis was 46.2 million.

## Limits

- The 60% loss on default and the 5-to-1 cost ratio are my **assumptions**, not bank data. Changing them changes the numbers (for example, 30.5M to 61.0M expected loss at 40% to 80% loss).
- The dataset has no customer ID and no dates, so I could not check how the model behaves over time.
- Grade and interest rate are assumed to be known when the loan is approved. Model B is there to show how much the model depends on them.
- The test set was used only once, for the final scores.

## How this was built

I did the data cleaning and the SQL analysis myself, and I made the project decisions: which questions to ask, what to keep or drop, the 30% burden check, and the focus on recall. The Python modelling code (notebooks, scripts and tests) was drafted with an AI assistant, and I reviewed it, re-ran it and rewrote the notes in my own words.

## Project structure

```
data/         clean data, train/test files, scored loans
notebooks/    01 to 07, in order
sql/          SQL queries for the analysis
src/          features.py, train.py, score.py
tests/        test_pipeline.py
models/       saved models and thresholds
reports/      figures used in the notebooks
dashboard/    Power BI file and screenshot
.github/      GitHub Actions workflow
```

| Notebook | What it does |
|---|---|
| 01 data validation | checks the clean data and first default rates |
| 02 exploratory analysis | charts and checks inside each grade |
| 03 feature engineering | new features, train/test split, no leakage |
| 04 baseline model | baseline and logistic regression |
| 05 model training | model comparison, tuning, calibration |
| 06 model evaluation | threshold choice and test results |
| 07 risk scoring | risk tiers and expected loss |

## How to run

```bash
pip install -r requirements.txt
python -m src.features   # train/test files
python -m src.train      # models, threshold, out-of-fold probabilities
python -m src.score      # risk tiers and expected loss
python -m pytest -q      # tests
```

## Tools

Python 3.13, pandas, NumPy, scikit-learn, SciPy, matplotlib, joblib, pytest, SQLite, Google Sheets, Power BI, Git and GitHub Actions.
