# NYC 311 Requests: How Long Do They Take to Close?
# Sections 1-4

**Contributor:** Saket Bansal

This covers my part of the project and is to be combined with Charlotte's to form the main `README.md`.

We analyze every NYC 311 service request created in 2025 (about 3.66 million) to understand which requests take more than a week to close, whether closure times differ across boroughs once the mix of complaints is accounted for, and how well information available at submission predicts a slow closure.

**Main findings**
- **Complaint type drives closure time.** Most parking and noise complaints close the same day, while 51–63% of housing complaints (unsanitary conditions, plumbing, paint/plaster) take more than 7 days.
- **Borough differences are real but much smaller than they first appear.** Adjusting for each borough's complaint mix halves the gap between boroughs (from 4.7 to 2.3 percentage points) and changes the ranking.
- **Prediction is strong, but almost all of it comes from complaint type.** Our best model reaches a test ROC-AUC of 0.957, only 0.004 above a simple complaint-type baseline (0.953).

---

## Contents

1. Research questions
2. Repository structure
3. How to reproduce
4. Data
5. Methods and results
6. Recommendations
7. Limitations
8. Team contributions

---

## Research questions

1. **Context:** Which complaint types are most common, and how does request volume vary by month and by borough (per resident)?
2. **Boroughs:** Do closure times differ across boroughs once we account for each borough's mix of complaint types?
3. **Prediction:** How much does information available when a request is submitted help predict whether it will take **more than 7 days** to close, beyond the complaint type alone?

## How to reproduce

Running `01_download.sh` recreates the data.

**Requirements:** bash, `curl`, Python 3 with `pandas`, `numpy`, `matplotlib`, `seaborn`, `scipy` and `scikit-learn`.

1. **Download the data** (about an hour; safe to stop and re-run, since finished days are skipped):
   ```bash
   chmod +x 01_download.sh
   nohup ./01_download.sh > download.log 2>&1 &
   tail -f download.log
   ```
   This creates `data/nyc311_2025.csv` (one row per request), `data/days/` (one file per day) and `data/pull_date.txt`. The script uses GNU `date`.
2. **Run the notebook:** open `final_project.ipynb` in the same folder and choose *Restart Kernel and Run All Cells*.

Our results come from a pull on a certain day. A new download will give very slightly different numbers, because some requests that were open at that time have since closed.

## Data

- **Source:** [NYC Open Data, 311 Service Requests from 2010 to Present](https://data.cityofnewyork.us/Social-Services/311-Service-Requests-from-2010-to-Present/erm2-nwe9) (dataset `erm2-nwe9`), accessed through its public API.
- **Scope:** all requests created from 2025-01-01 to 2025-12-31: **3,655,759 requests**.
- **Columns used (12):** `unique_key`, `created_date`, `closed_date`, `status`, `agency`, `complaint_type`, `descriptor`, `location_type`, `address_type`, `incident_zip`, `borough`, `open_data_channel_type`.
- **Population figures** for per-resident rates: 2020 Census borough populations from the [NYC Department of City Planning](https://www.nyc.gov/assets/districting/downloads/pdf/dcp-presentation-5-11-22.pdf).

## Methods and results

The notebook follows the sections below. All numbers are from the full-data run.

### 1. Data fetching

`01_download.sh` calls the NYC Open Data API with `curl`. Month-sized queries timed out on the API's side, so the script makes **one request per day of 2025** (365 requests, five at a time). It uses the API's `$select` to download only the 12 columns we need, and `$where` to filter by creation date. A failed request returns JSON instead of CSV, so the script checks each file's first line and tries each day up to five times. It writes each day to a temporary file and only keeps it once it is complete. Finally it combines the days into one CSV with `head`/`tail` and records the pull date.

### 2. Data cleaning and preprocessing

- **Loading:** text columns are read as pandas `category` types to keep 3.6M rows in memory.
- **Quality checks:** missing values per column, duplicate IDs (none), and a cross-tab of status vs. closed date.
- **Cleaning:** we dropped **9,669 records (0.26%)** whose closure time can't be trusted: closed before they were created, or where status and closed date disagree (e.g. "Closed" with no closed date). **3,646,090 requests** remain.
- **Target:** `slow_7d = 1` if a request was **not closed within 7 days** of creation.
- **Unclosed requests:** 48,224 requests (1.32%) are still open. Rather than dropping them, which would bias results toward fast closures, we count them as slow. The youngest open request is 341 days old at the pull date, so every label is known. The share still open stays between 0.46% and 2.18% across months with no rise toward December, confirming there is no late-year bias. For medians, open requests are treated as taking longer than any closed one.
- **Feature engineering:** closure time in days; hour and weekday of submission; rare categories grouped as "Other" (choosing the most common values from the training months only, to avoid leakage); missing values as "Missing".
- **Normalization:** request counts are normalized by population (per 1,000 residents), and borough delay rates are standardized to the citywide complaint mix. Model features are 0/1 dummies, so no further scaling is needed.

### 3. Exploratory data analysis

- **What gets reported:** the 15 most common complaint types make up 65.6% of requests, led by Illegal Parking (577,248), Noise – Residential (463,171) and HEAT/HOT WATER (315,948).
- **Per resident:** the Bronx files 567.7 requests per 1,000 residents, Manhattan 425.3, Brooklyn 393.6, Queens 364.2 and Staten Island 270.5. This measures reporting volume, not the number of underlying problems.
- **Closure time is extremely skewed:** 24.0% of requests close within an hour and 61.4% within a day, while 17.07% take more than 7 days. The median is 0.30 days.
- **Normality tests:** `normaltest` (statistic 6,315.5) and `skewtest` (67.5) strongly reject normality (p < 0.001, on a 5,000-request sample). A log transform greatly reduces the skew (19.9), so we use medians and shares, and log times for tests.
- **By complaint type:** housing complaints are the slowest, with the share not closed within 7 days at 63% for UNSANITARY CONDITION (median 10.7 days), 54% for PLUMBING (8.1 days) and 51% for PAINT/PLASTER (7.2 days). Parking and noise complaints are near 0%.

### 4. Borough comparison and statistical analysis

- **Chi-square test of independence** (borough × slow): χ² = 7,119.6, p < 0.001. Cramér's V = 0.044 shows the association is **weak**, despite being statistically significant.
- **Heatmap** of the share not closed within 7 days for the top 15 complaint types by borough. Gaps remain within the same type, e.g. UNSANITARY CONDITION at 74% in Manhattan vs. 48% on Staten Island, and Water System at 24% in Queens vs. 3% in Manhattan.
- **Direct standardization:** we apply each borough's within-type rates to the citywide complaint mix, using the 112 complaint types with at least 30 requests in every borough (98.9% of requests). 95% confidence intervals come from 1,000 bootstrap resamples.

  | Borough | Raw % not closed in 7 days | Adjusted for complaint mix |
  |---|---|---|
  | Queens | 14.19% | 16.32% |
  | Bronx | 16.47% | 17.03% |
  | Brooklyn | 16.90% | 16.66% |
  | Staten Island | 18.18% | 14.71% |
  | Manhattan | 18.93% | 16.13% |

  Adjusting for complaint mix **halves the gap**, from 4.74 to 2.31 percentage points, and changes the ranking: Queens moves from fastest to the middle, and Staten Island from second-slowest to fastest. The confidence intervals are narrow (about ±0.1–0.2 points) and don't overlap.
- **One-way ANOVA and t-test** within one complaint type (UNSANITARY CONDITION, log closure time): median closure ranges from 6.65 days (Staten Island) to 16.16 days (Manhattan). ANOVA rejects equal means across boroughs (F = 1,141.2, p < 0.001), and a Welch t-test confirms Manhattan vs. Staten Island (t = 39.6, p < 0.001).

## My Contributions

- Wrote the data fetching script (`01_download.sh`) and downloaded the full 2025 dataset.
- Data cleaning and preprocessing: quality checks, cleaning rules, the 7-day target and the handling of unclosed requests, and feature engineering.
- Exploratory data analysis: complaint types, monthly volume, per-resident rates, closure-time distribution and normality tests.
- Borough comparison and statistical analysis: chi-square test with Cramér's V, the complaint type × borough heatmap, direct standardization with bootstrap confidence intervals, and the ANOVA and t-test.
- Presentation slides for Sections 1–4.

---

# Sections 5-6

**Contributor:** Charlotte Ma  
**Course:** Programming Tools for the Data Scientist (CSCI-UA 381), NYU · Fall 2026

This document covers my part of our NYC 311 analysis: machine learning, model evaluation, visualizing the results, and interpreting what the findings might mean. It is intended to be combined with Saket's Sections 1–4 in the main project `README.md`.

## 5. Machine Learning and Model Evaluation

**Goal.** Predict whether a 311 request will remain unclosed more than **7 days** after it is submitted (`slow_7d`). I used information available when the request was created, including complaint type, descriptor, agency, borough, channel, location, and submission time. I excluded outcome-related fields such as `status` and `closed_date` to avoid data leakage.

**Approach.** I split the 2025 requests by time: January–August for training, September for validation, and October–December for testing. I sampled 200,000 records from each period to make the models manageable. I used one-hot encoding for categorical variables and compared five approaches: a majority-class baseline, a complaint-type rate baseline, logistic regression with complaint type only, logistic regression with all available features, and random forest. I used the validation period to choose model settings and decision thresholds before testing on the final period.

**Test results** (October–December 2025):

| Model | ROC-AUC | Precision | Recall | F1 |
| --- | ---: | ---: | ---: | ---: |
| Majority class | 0.500 | 0.000 | 0.000 | 0.000 |
| Complaint-type rate baseline | 0.953 | 0.648 | 0.896 | 0.752 |
| Logistic regression: type only | 0.954 | 0.643 | 0.901 | 0.751 |
| **Logistic regression: all features** | **0.958** | **0.658** | **0.883** | **0.754** |
| Random forest | 0.955 | 0.644 | 0.879 | 0.744 |

The all-feature logistic regression performed best overall, identifying about **88% of slow requests** at our chosen threshold. But complaint type alone was already a strong predictor. Adding all features increased AUC over the complaint-type rate baseline by only **0.0042** (95% bootstrap confidence interval: **0.0039–0.0047**). I also checked ROC curves, training-versus-test AUC, model feature importance, and logistic regression borough odds ratios. The random forest did not outperform the full logistic regression model.

## 6. Results and Data Visualization

I brought the findings together into summary charts and tables showing request volume per resident, borough slow-closure rates, and model performance. The cleaned dataset contained **3,646,090 requests**; **17.07%** were not closed within seven days.

A key result is that borough differences become smaller when we account for the types of complaints being reported. The range between boroughs dropped from **4.74 to 2.31 percentage points** after adjustment. This comparison builds on the borough analysis in Sections 1–4.

The model comparison also shows why accuracy is not enough: the majority-class baseline reaches **83.6% accuracy** but does not identify any slow requests. Precision, recall, F1, and ROC-AUC give us a more useful picture of the models' performance.

## 7. Interpretation, Recommendations, and Limitations

The most important finding is that **complaint type explains much of the difference in closure time**. A simple complaint-type baseline performs almost as well as a model with many more inputs. For practical use, the city could start by giving residents expected closure times based on complaint type, and use predicted delays as an early-warning flag for staff to review rather than making automatic decisions.

Comparing boroughs after adjusting for complaint mix is also more informative than using raw rankings alone. The remaining differences should be investigated rather than treated as proof of unequal treatment.

There are important limitations. A request marked **Closed** does not necessarily mean that the problem was resolved. Reporting rates also vary by neighborhood, and our analysis covers only **2025**. The model was tested on October–December requests, so it should be checked on later years and different seasons before being used operationally.

## My Contributions

- Developed the time-based machine-learning workflow, feature encoding, baselines, logistic regression, random forest, and threshold selection.
- Evaluated the models using ROC-AUC, precision, recall, F1, bootstrap confidence intervals, ROC curves, overfitting checks, odds ratios, and feature importance.
- Prepared the results summaries and visualizations, and wrote the interpretation, recommendations, and limitations for Sections 5–7.
- Worked on the presentation design, introduction, and slides for Sections 5–7.
