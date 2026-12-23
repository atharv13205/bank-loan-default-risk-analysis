-- =====================================================================
--  LOAN DEFAULT & CREDIT RISK ANALYSIS  |  SQL ANALYSIS
-- =====================================================================
--  Author   : Atharv Dadage
--  Database : credit_risk.db (SQLite, DB Browser for SQLite)
--  Table    : credit_risk_final_dataset (32,409 loans, 15 columns)
--  Data     : cleaned version of the Kaggle "Credit Risk Dataset"
--             (32,581 raw rows; 165 duplicates and 7 impossible rows removed)
--  Target   : loan_status (1 = defaulted, 0 = repaid)
--  Note     : one row is one loan, not one customer (no customer ID in the data)
--
--  HOW TO RUN
--   Import the CSV as credit_risk_final_dataset. Run Section 0 once (skip it
--   if DB Browser says "duplicate column name"). Then run one query at a
--   time, because DB Browser shows only the last result of a batch.
--
-- ---------------------------------------------------------------------
--  QUERY SUMMARY
-- ---------------------------------------------------------------------
--   Section                                      Statements
--   0  Setup: two anomaly flag columns                  4
--   1  Database checks                                  9
--   2  Logic checks (employment, credit, income)       12
--   3  Default rate by one column                       9
--   4  Default rate by two columns                     12
--   Total                                              46
--                                  (42 queries + 4 setup statements)
--
-- ---------------------------------------------------------------------
--  KEY INSIGHTS
-- ---------------------------------------------------------------------
--   1. Overall, 7,088 of 32,409 loans defaulted (21.87%).
--   2. Grade: the default rate rises from 9.96% (A) to 70.54% (F). The
--      biggest jump is C to D (20.76% to 59.05%). Grade D has the most
--      defaults (2,137).
--   3. Loan burden: the default rate stays at or below 21% up to 30% of
--      income, then jumps to 61.93% (30-40%) and 73.57% (above 40%).
--   4. Home ownership: renters default at 31.61%, owners at 7.49%.
--      Renters account for 73% of all defaults (5,176 of 7,088).
--   5. Interest rate: the default rate rises with the rate (10.71% below
--      10%, 57.40% at 15-20%), but the rate follows the grade, so it is
--      not a separate signal.
--   6. Missing employment length: those loans default at 31.68% against
--      21.59%. A missing interest rate shows no signal (20.72% vs 21.99%).
--   7. Loan purpose and amount: debt consolidation is the highest (28.68%),
--      venture the lowest (14.86%). Loans above 15,000 default most (32.40%).
--   8. Age and credit history length are weak signals (about a 3-point spread).
--   9. Priority segment: grade D renters. 2,109 loans, 73.78% default rate,
--      1,556 defaults (22% of all defaults).
--  10. Data quality: 735 employment-length rows (2.3%) and 773 credit-history
--      rows (2.4%) were flagged and kept. The 10 highest incomes look valid
--      (all repaid, loans under 3.5% of income).
--  11. To verify in Python: previous default looks strong overall (37.86% vs
--      18.44%) but probably reflects the grade, and the burden effect
--      should be tested inside each grade.
-- =====================================================================


-- SECTION 0: SETUP (run once)
-- Employment flag: employment length longer than age - 16 (735 rows, kept)
ALTER TABLE credit_risk_final_dataset
ADD COLUMN emp_length_anomaly INTEGER DEFAULT 0;
UPDATE credit_risk_final_dataset
SET emp_length_anomaly = 1
WHERE emp_length > person_age - 16;
-- Result: 735 rows flagged

-- Credit history flag: history longer than age - 18 (773 rows, kept)
ALTER TABLE credit_risk_final_dataset
ADD COLUMN cred_hist_anomaly INTEGER DEFAULT 0;
UPDATE credit_risk_final_dataset
SET cred_hist_anomaly = 1
WHERE cb_person_cred_hist_length > (person_age - 18);
-- Result: 773 rows flagged

-- =====================================================================
-- SECTION 1: DATABASE CHECKS
-- =====================================================================
-- 1.1 Total rows and distinct loan IDs
SELECT
COUNT(*) AS Total_Rows,
COUNT(DISTINCT loan_id) AS Unique_Loan_IDs
FROM credit_risk_final_dataset;
-- Result: 32,409 and 32,409

-- 1.2 Column names and data types
PRAGMA table_info(credit_risk_final_dataset);
-- Result: 5 text, 2 real and 8 integer columns, plus the 2 flag columns from Section 0

-- 1.3 Storage type of int_rate
SELECT
    int_rate,
    typeof(int_rate) AS Storage_Type
FROM credit_risk_final_dataset
LIMIT 1;
-- Result: real

-- 1.4 Blank or wrong-length loan IDs
SELECT *
FROM credit_risk_final_dataset
WHERE loan_id IS NULL
OR TRIM(loan_id) = ''
OR LENGTH(loan_id) != 7;
-- Result: 0 rows

-- 1.5 Blank values in emp_length and int_rate
SELECT
SUM(CASE
    WHEN emp_length IS NULL OR TRIM(CAST(emp_length AS TEXT)) = ''
    THEN 1 ELSE 0
END) AS Blank_Emp_Length,
SUM(CASE
    WHEN int_rate IS NULL OR TRIM(CAST(int_rate AS TEXT)) = ''
    THEN 1 ELSE 0
END) AS Blank_Int_Rate
FROM credit_risk_final_dataset;
-- Result: 0 and 0

-- 1.6 Oldest age
SELECT
max(person_age) AS Oldest_Age
FROM credit_risk_final_dataset;
-- Result: 94

-- 1.7 Missing-value flags
SELECT
    emp_length_missing,
    COUNT(*) AS Total_Rows
FROM credit_risk_final_dataset
GROUP BY emp_length_missing;
SELECT
    int_rate_missing,
    COUNT(*) AS Total_Rows
FROM credit_risk_final_dataset
GROUP BY int_rate_missing;
-- Result: emp_length_missing 887 rows, int_rate_missing 3,094 rows

-- 1.8 Duplicate check on the 12 data columns
SELECT
person_age,
person_income,
person_home_ownership,
emp_length,
loan_intent,
loan_grade,
loan_amnt,
int_rate,
loan_status,
loan_percent_income,
cb_person_default_on_file,
cb_person_cred_hist_length,
COUNT(*) AS Duplicate_Count
FROM credit_risk_final_dataset
GROUP BY
person_age,
person_income,
person_home_ownership,
emp_length,
loan_intent,
loan_grade,
loan_amnt,
int_rate,
loan_status,
loan_percent_income,
cb_person_default_on_file,
cb_person_cred_hist_length
HAVING COUNT(*) > 1;
-- Result: 0 rows

-- =====================================================================
-- SECTION 2: LOGIC CHECKS
-- =====================================================================
-- 2.1 Employment length longer than age - 14, age - 16 and age - 18
SELECT
SUM(CASE WHEN emp_length > person_age - 14 THEN 1 ELSE 0 END) AS Flag_Starting_14,
SUM(CASE WHEN emp_length > person_age - 16 THEN 1 ELSE 0 END) AS Flag_Starting_16,
SUM(CASE WHEN emp_length > person_age - 18 THEN 1 ELSE 0 END) AS Flag_Starting_18
FROM credit_risk_final_dataset;
-- Result: 0, 735 and 7,829

-- 2.2 Employment anomalies at the age - 18 cut-off, by age group
SELECT
    CASE
        WHEN person_age < 25 THEN 'Under 25'
        WHEN person_age BETWEEN 25 AND 34 THEN '25-34'
        WHEN person_age BETWEEN 35 AND 44 THEN '35-44'
        ELSE '45 and above'
    END AS Age_Group,
    COUNT(*) AS Total_Anomalies
FROM credit_risk_final_dataset
WHERE emp_length IS NOT NULL
  AND emp_length > (person_age - 18)
GROUP BY Age_Group
ORDER BY Total_Anomalies DESC;
-- Result: under 25 4,552 | 25-34 3,144 | 35-44 128 | 45 and above 5

-- 2.3 Estimated starting age of the flagged rows (long output)
SELECT
person_age,
emp_length,
person_age - emp_length AS Estimated_Starting_Age
FROM credit_risk_final_dataset
WHERE emp_length > person_age - 16
ORDER BY Estimated_Starting_Age ASC;
SELECT
person_age - emp_length AS Estimated_Starting_Age,
COUNT(*) AS Total_Applicants
FROM credit_risk_final_dataset
WHERE emp_length > person_age - 16
GROUP BY Estimated_Starting_Age
ORDER BY Estimated_Starting_Age;
-- Result: all 735 rows started work at age 15

-- 2.4 Check the employment flag
SELECT
COUNT(*) AS Potential_Anomalies
FROM credit_risk_final_dataset
WHERE emp_length > person_age - 16;
SELECT
emp_length_anomaly,
COUNT(*) AS Total_Applicants
FROM credit_risk_final_dataset
GROUP BY emp_length_anomaly;
-- Result: 0 = 31,674 rows, 1 = 735 rows

-- 2.5 Credit history longer than age - 18
SELECT
COUNT(*)AS Credit_History_anomalies
FROM credit_risk_final_dataset
WHERE cb_person_cred_hist_length >(person_age-18);
-- Result: 773
SELECT
CASE
WHEN person_age< 25 THEN 'Under 25'
WHEN person_age BETWEEN 25 AND 34 THEN '25-34'
WHEN person_age BETWEEN 35 AND 44 THEN '35-44'
ELSE '45 and above'
END AS Age_Group,
COUNT(*)AS Total_Anomalies
FROM credit_risk_final_dataset
WHERE cb_person_cred_hist_length>(person_age - 18)
GROUP BY Age_Group
ORDER BY Total_Anomalies DESC;
-- Result: under 25 409 | 25-34 364
SELECT
    cred_hist_anomaly,
    COUNT(*) AS Total_Records
FROM credit_risk_final_dataset
GROUP BY cred_hist_anomaly;
-- Result: 0 = 31,636 rows, 1 = 773 rows

-- 2.6 Ten highest incomes
SELECT
loan_id,
person_age,
person_income,
emp_length,
loan_amnt,
person_home_ownership
FROM credit_risk_final_dataset
ORDER BY person_income DESC
LIMIT 10;
-- Result: highest income 2,039,784; all 10 kept

-- The same ten rows, with the loan as a share of income
SELECT
    loan_id,
    person_age,
    person_income,
    emp_length,
    loan_amnt,
    ROUND(loan_amnt * 100.0 / person_income, 2) AS Loan_Income_Percentage
FROM credit_risk_final_dataset
ORDER BY person_income DESC
LIMIT 10;
-- Result: every loan is under 3.5% of income (highest 3.33%)

-- 2.7 Loan_percent_income against loan amount / income (top 10 incomes)
SELECT
    loan_id,
    person_income,
    loan_amnt,
    loan_percent_income,
    ROUND(loan_amnt * 1.0 / person_income, 4) AS Calculated_Ratio
FROM credit_risk_final_dataset
ORDER BY person_income DESC
LIMIT 10;
-- Result: matches loan_percent_income, apart from rounding

-- =====================================================================
-- SECTION 3: DEFAULT RATE BY ONE COLUMN
-- =====================================================================
-- 3.1 By loan grade
SELECT
loan_grade,
COUNT(*) AS Total_Loans,
SUM(
 CASE
WHEN loan_status = 1 THEN 1
ELSE 0
END
) AS Defaulted_Loans,
 ROUND(
 AVG(loan_status) * 100, 2
 ) AS Default_Rate
FROM credit_risk_final_dataset
GROUP BY loan_grade
ORDER BY loan_grade ASC;
-- Result: A 9.96% | B 16.32% | C 20.76% | D 59.05% | E 64.49% | F 70.54% | G 98.44%

-- 3.2 By home ownership
SELECT
person_home_ownership,
COUNT(*) AS Total_Loans,
SUM(CASE WHEN loan_status = 1 THEN 1 ELSE 0 END) AS Defaulted_Loans,
ROUND(AVG(loan_status) * 100, 2) AS Default_Rate
FROM credit_risk_final_dataset
GROUP BY person_home_ownership
ORDER BY Default_Rate DESC;
-- Result: RENT 31.61% | OTHER 31.13% | MORTGAGE 12.62% | OWN 7.49%

-- 3.3 By age group
SELECT
CASE
WHEN person_age < 25 THEN 'Under 25'
WHEN person_age BETWEEN 25 AND 34 THEN '25-34'
WHEN person_age BETWEEN 35 AND 44 THEN '35-44'
ELSE '45 and above'
END AS Age_Group,
COUNT(*) AS Total_Loans,
SUM(CASE WHEN loan_status = 1 THEN 1 ELSE 0 END) AS Defaulted_Loans,
ROUND(AVG(loan_status) * 100, 2) AS Default_Rate
FROM credit_risk_final_dataset
GROUP BY Age_Group
ORDER BY Default_Rate DESC;
-- Result: under 25 23.34% | 45 and above 22.68% | 25-34 20.99% | 35-44 20.54%

-- 3.4 By loan purpose
SELECT
loan_intent,
COUNT(*) AS Total_Loans,
SUM(CASE WHEN loan_status = 1 THEN 1 ELSE 0 END) AS Defaulted_Loans,
ROUND(AVG(loan_status) * 100, 2) AS Default_Rate
FROM credit_risk_final_dataset
GROUP BY loan_intent
ORDER BY Default_Rate DESC;
-- Result: debt consolidation 28.68% | medical 26.76% | home improvement 26.15%
--         personal 19.89% | education 17.26% | venture 14.86%

-- 3.5 By interest rate band
SELECT
CASE
WHEN int_rate < 10 THEN 'Below 10%'
WHEN int_rate BETWEEN 10 AND 15 THEN '10%-15%'
WHEN int_rate BETWEEN 15 AND 20 THEN '15%-20%'
ELSE 'Above 20%'
END AS Interest_Rate_Group,
COUNT(*) AS Total_Loans,
SUM(CASE WHEN loan_status = 1 THEN 1 ELSE 0 END) AS Defaulted_Loans,
ROUND(AVG(loan_status) * 100, 2) AS Default_Rate
FROM credit_risk_final_dataset
WHERE int_rate IS NOT NULL
GROUP BY Interest_Rate_Group
ORDER BY Default_Rate DESC;
-- Result: above 20% 86.08% | 15-20% 57.40% | 10-15% 21.82% | below 10% 10.71%

-- 3.6 By loan amount band
SELECT
CASE
WHEN loan_amnt < 5000 THEN 'Below 5000'
WHEN loan_amnt BETWEEN 5000 AND 10000 THEN '5000-10000'
WHEN loan_amnt BETWEEN 10001 AND 15000 THEN '10001-15000'
ELSE 'Above 15000'
END AS Loan_Amount_Group,
COUNT(*) AS Total_Loans,
SUM(CASE WHEN loan_status = 1 THEN 1 ELSE 0 END) AS Defaulted_Loans,
ROUND(AVG(loan_status) * 100, 2) AS Default_Rate
FROM credit_risk_final_dataset
GROUP BY Loan_Amount_Group
ORDER BY Default_Rate DESC;
-- Result: above 15,000 32.40% | 10,001-15,000 23.08% | below 5,000 20.81% | 5,000-10,000 18.22%

-- 3.7 By loan burden (loan as a share of income)
SELECT
    CASE
        WHEN loan_percent_income < 0.10 THEN 'Below 10%'
        WHEN loan_percent_income < 0.20 THEN '10-20%'
        WHEN loan_percent_income < 0.30 THEN '20-30%'
        WHEN loan_percent_income < 0.40 THEN '30-40%'
        ELSE 'Above 40%'
    END AS Loan_Income_Band,
    COUNT(*) AS Total_Loans,
    SUM(CASE WHEN loan_status = 1 THEN 1 ELSE 0 END) AS Defaulted_Loans,
    ROUND(AVG(loan_status) * 100, 2) AS Default_Rate
FROM credit_risk_final_dataset
GROUP BY Loan_Income_Band
ORDER BY MIN(loan_percent_income);
-- Result: below 10% 11.59% | 10-20% 14.74% | 20-30% 20.98% | 30-40% 61.93% | above 40% 73.57%

-- 3.8 By credit history length
SELECT
    CASE
        WHEN cb_person_cred_hist_length <= 2 THEN '0-2 Years'
        WHEN cb_person_cred_hist_length <= 5 THEN '3-5 Years'
        WHEN cb_person_cred_hist_length <= 10 THEN '6-10 Years'
        WHEN cb_person_cred_hist_length <= 15 THEN '11-15 Years'
        ELSE 'Above 15 Years'
    END AS Credit_History_Band,
    COUNT(*) AS Total_Loans,
    SUM(CASE WHEN loan_status = 1 THEN 1 ELSE 0 END) AS Defaulted_Loans,
    ROUND(AVG(loan_status) * 100, 2) AS Default_Rate
FROM credit_risk_final_dataset
GROUP BY Credit_History_Band
ORDER BY MIN(cb_person_cred_hist_length);
-- Result: 0-2 years 23.70% | 3-5 22.14% | 6-10 20.65% | 11-15 20.63% | above 15 21.70%

-- 3.9 By previous default on file
SELECT
    cb_person_default_on_file,
    COUNT(*) AS Total_Loans,
    SUM(CASE WHEN loan_status = 1 THEN 1 ELSE 0 END) AS Defaulted_Loans,
    ROUND(AVG(loan_status) * 100, 2) AS Default_Rate
FROM credit_risk_final_dataset
GROUP BY cb_person_default_on_file
ORDER BY cb_person_default_on_file;
-- Result: N 18.44% | Y 37.86%

-- =====================================================================
-- SECTION 4: DEFAULT RATE BY TWO COLUMNS
-- =====================================================================
-- 4.1 Loans per age group and grade
SELECT
 CASE
 WHEN person_age < 25 THEN 'Under 25'
 WHEN person_age BETWEEN 25 AND 34 THEN '25-34'
 WHEN person_age BETWEEN 35 AND 44 THEN '35-44'
 ELSE '45 and above'
 END AS Age_Group,
 loan_grade,
 COUNT(*) AS Total_Loans
FROM credit_risk_final_dataset
GROUP BY Age_Group, loan_grade
ORDER BY loan_grade ASC, Total_Loans DESC;
-- Result: ages 25-34 have the most loans in every grade, then under 25

-- 4.2 Applicants per age group
SELECT
    CASE
        WHEN person_age < 25 THEN 'Under 25'
        WHEN person_age BETWEEN 25 AND 34 THEN '25-34'
        WHEN person_age BETWEEN 35 AND 44 THEN '35-44'
        ELSE '45 and above'
    END AS Age_Group,
    COUNT(*) AS Total_Applicants
FROM credit_risk_final_dataset
GROUP BY Age_Group
ORDER BY
    CASE Age_Group
        WHEN 'Under 25' THEN 1
        WHEN '25-34' THEN 2
        WHEN '35-44' THEN 3
        WHEN '45 and above' THEN 4
    END;
-- Result: under 25 12,220 | 25-34 16,115 | 35-44 3,320 | 45 and above 754

-- 4.3 Grade mix inside each age group
-- Under 25
SELECT
    loan_grade,
    COUNT(*) AS Total_Applicants,
    ROUND(
        COUNT(*) * 100.0 / 12220, 2
    ) AS Grade_Distribution_Percentage
FROM credit_risk_final_dataset
WHERE person_age < 25
GROUP BY loan_grade
ORDER BY loan_grade;

-- 25-34
SELECT
    loan_grade,
    COUNT(*) AS Total_Applicants,
    ROUND(
        COUNT(*) * 100.0 / 16115, 2
    ) AS Grade_Distribution_Percentage
FROM credit_risk_final_dataset
WHERE person_age BETWEEN 25 AND 34
GROUP BY loan_grade
ORDER BY loan_grade;

-- 35-44
SELECT
    loan_grade,
    COUNT(*) AS Total_Applicants,
    ROUND(
        COUNT(*) * 100.0 / 3320, 2
    ) AS Grade_Distribution_Percentage
FROM credit_risk_final_dataset
WHERE person_age BETWEEN 35 AND 44
GROUP BY loan_grade
ORDER BY loan_grade;

-- 45 and above
SELECT
    loan_grade,
    COUNT(*) AS Total_Applicants,
    ROUND(
        COUNT(*) * 100.0 / 754, 2
    ) AS Grade_Distribution_Percentage
FROM credit_risk_final_dataset
WHERE person_age >= 45
GROUP BY loan_grade
ORDER BY loan_grade;
-- Result: grade A is the largest share in every group except 35-44, where grade B is

-- 4.4 Grade A against grade B by age group
SELECT
    CASE
        WHEN person_age < 25 THEN 'Under 25'
        WHEN person_age BETWEEN 25 AND 34 THEN '25-34'
        WHEN person_age BETWEEN 35 AND 44 THEN '35-44'
        ELSE '45 and above'
    END AS Age_Group,
    SUM(CASE WHEN loan_grade = 'A' THEN 1 ELSE 0 END) AS Grade_A_Loans,
    SUM(CASE WHEN loan_grade = 'B' THEN 1 ELSE 0 END) AS Grade_B_Loans
FROM credit_risk_final_dataset
GROUP BY Age_Group
ORDER BY Grade_B_Loans DESC;
-- Result: A leads in every group except 35-44 (B 1,069 vs A 1,033)

-- 4.5 Default rate by the missing-value flags
SELECT
    emp_length_missing,
    COUNT(*) AS Total_Loans,
    SUM(CASE WHEN loan_status = 1 THEN 1 ELSE 0 END) AS Defaulted_Loans,
    ROUND(AVG(loan_status) * 100, 2) AS Default_Rate
FROM credit_risk_final_dataset
GROUP BY emp_length_missing
ORDER BY emp_length_missing;
SELECT
    int_rate_missing,
    COUNT(*) AS Total_Loans,
    SUM(CASE WHEN loan_status = 1 THEN 1 ELSE 0 END) AS Defaulted_Loans,
    ROUND(AVG(loan_status) * 100, 2) AS Default_Rate
FROM credit_risk_final_dataset
GROUP BY int_rate_missing
ORDER BY int_rate_missing;
-- Result: emp_length_missing 1 = 31.68% (0 = 21.59%) | int_rate_missing 1 = 20.72% (0 = 21.99%)

-- 4.6 Default rate by grade and home ownership
SELECT
    loan_grade,
    person_home_ownership,
    COUNT(*) AS Total_Loans,
    SUM(CASE WHEN loan_status = 1 THEN 1 ELSE 0 END) AS Defaulted_Loans,
    ROUND(AVG(loan_status) * 100, 2) AS Default_Rate
FROM credit_risk_final_dataset
GROUP BY
    loan_grade,
    person_home_ownership
ORDER BY
    loan_grade,
    person_home_ownership;
-- Result: RENT is highest in every grade. Grade D: OWN 6.43%, MORTGAGE 45.62%, RENT 73.78%

-- 4.7 Default rate by age group inside each grade
SELECT
    loan_grade,
    CASE
        WHEN person_age < 25 THEN 'Under 25'
        WHEN person_age BETWEEN 25 AND 34 THEN '25-34'
        WHEN person_age BETWEEN 35 AND 44 THEN '35-44'
        ELSE '45 and above'
    END AS Age_Group,
    COUNT(*) AS Total_Loans,
    SUM(CASE WHEN loan_status = 1 THEN 1 ELSE 0 END) AS Defaulted_Loans,
    ROUND(AVG(loan_status) * 100, 2) AS Default_Rate
FROM credit_risk_final_dataset
GROUP BY loan_grade, Age_Group
ORDER BY loan_grade, Age_Group;
-- Result: age moves the default rate by only a few points inside a grade

-- 4.8 Segments with at least 200 loans
SELECT
    loan_grade,
    person_home_ownership,
    COUNT(*) AS Total_Loans,
    SUM(CASE WHEN loan_status = 1 THEN 1 ELSE 0 END) AS Defaulted_Loans,
    ROUND(AVG(loan_status) * 100, 2) AS Default_Rate
FROM credit_risk_final_dataset
GROUP BY
    loan_grade,
    person_home_ownership
HAVING COUNT(*) >= 200
ORDER BY Default_Rate DESC;
-- Result: E + RENT 75.54% | D + RENT 73.78% (1,556 defaults, the most of any segment)
