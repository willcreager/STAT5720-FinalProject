# Predicting MLB End-of-Season Award Vote Shares Using Era-Adjusted Sabermetrics and Ensemble Learning

**Author:** Will Creager | **Course:** STAT 5720 Final Project

## Abstract

Every November, the Baseball Writers’ Association of America (BBWAA) votes on Major League Baseball’s MVP and Cy Young Awards in both the American League (AL) and National League (NL). Because only one player wins per league each season (~0.25% positive rate), naive binary classification discards valuable ballot signal and struggles across shifting run-scoring eras. In this project, we construct a relational SQL Server pipeline spanning 2000–2026 (`20,930` qualified player-seasons), formulate award prediction as continuous vote-share regression (\(\text{Points Won} / \text{Points Max} \in [0, 1]\)), and engineer within-`(Season, League)` Z-scores, leaderboard ranks, sabermetric run proxies (`wOBA`, `FIP`), and positional scarcity adjustments. Evaluated via Leave-One-Season-Out cross-validation (2000–2025) and tested completely out-of-sample on the **2026 BBWAA ballots**, our final models achieve **100% Top-1 Winner Accuracy (4-for-4)** on the 2026 awards—correctly identifying all four unanimous winners—and reproduce the exact 1–5 NL Cy Young ballot ordering (R² = 0.969, ρ = 0.964).

---

## Key Visuals & Results

### 1. Feature Engineering Progression (2000–2025 Leave-One-Season-Out CV)
![Model Progression Across Feature Engineering Iterations](docs/figures/01_model_progression.png)

### 2. Out-of-Sample 2026 BBWAA Ballot Predictions vs. Actuals
![2026 Predicted vs. Actual Vote Share](docs/figures/02_2026_ballot_comparison.png)

### 3. What Drives BBWAA Voters? (Permutation Feature Importance)
![Top 12 MVP and Cy Young Predictors](docs/figures/03_feature_importance.png)

---

## Key Findings

* **Era-Relative Normalization Solves Era & Pandemic Compression:** Replacing raw box-score totals with within-`(Season, League)` Z-scores and leaderboard ranks lifted MVP Leave-One-Season-Out R² from **`0.622` to `0.748`** and Cy Young R² from **`0.680` to `0.798`**, recovering previously under-predicted unanimous MVPs (2014 Mike Trout, 2015 Bryce Harper, and 2020 Freddie Freeman).
* **Positional Scarcity & 2020 Outlier Removal Maximize Historical Fit:** Adding prorated positional run adjustments (`+12.5` runs/162g for Catcher down to `-17.5` for DH) and excluding the 60-game 2020 season pushed historical CV performance to **R² = 0.7842** (`60.0%` Top-1 Winner Accuracy, ρ = 0.721) for MVP (`HistGradientBoostingRegressor`) and **R² = 0.8051** (`70.0%` Top-1 Winner Accuracy, ρ = 0.777) for Cy Young (`RandomForestRegressor`).
* **4-for-4 Out-of-Sample Accuracy on 2026 BBWAA Awards:** Trained strictly on 2000–2025 data, our models predicted all four unanimous 2026 winners out-of-sample:
  * **2026 AL MVP:** Yordan Alvarez (`0.739` pred vs. `1.000` actual) — R² = 0.8256, ρ = 0.767
  * **2026 NL MVP:** Pete Crow-Armstrong (`0.705` pred vs. `1.000` actual) — R² = 0.6834, ρ = 0.706
  * **2026 AL Cy Young:** Cam Schlittler (`0.944` pred vs. `1.000` actual) — R² = 0.9527, ρ = 0.820
  * **2026 NL Cy Young:** Jacob Misiorowski (`0.887` pred vs. `1.000` actual; **exact 1–5 ballot order**) — R² = 0.9687, ρ = 0.964

---

## Methodology & Mathematics

### Target Formulation & Validation
Rather than binary `Win/Loss` classification, we model continuous vote share for candidate i in season s and league \(\ell \in \{\text{AL}, \text{NL}\}\):

\[\text{Vote Share}_{i,s,\ell} = \frac{\text{Points Won}_{i,s,\ell}}{\text{Points Max}_{s,\ell}} \in [0, 1]\]

To prevent within-ballot data leakage, historical models are evaluated using **Leave-One-Season-Out Cross-Validation (LOSO-CV)** across 25 full seasons (2000–2025, excluding 2020), followed by a strict out-of-sample holdout test on the 2026 season.

### Sabermetric & Era-Normalized Feature Engineering
1. **Weighted On-Base Average (wOBA):**
   \[\text{wOBA} = \frac{0.69\,\text{BB} + 0.89\,\text{1B} + 1.27\,\text{2B} + 1.62\,\text{3B} + 2.10\,\text{HR}}{\text{PA}}\]
2. **Fielding Independent Pitching (FIP):**
   \[\text{FIP} = \frac{13\,\text{HR} + 3\,\text{BB} - 2\,\text{SO}}{\text{IP}} + 3.10\]
3. **Position-Adjusted Two-Way Value Proxy:** Combines batting runs above average (wOBA - 0.315) × PA, prorated FanGraphs/Baseball-Reference positional adjustments (\(\text{PosAdj}_{162} \times \frac{\text{G}}{162}\)), and pitching run prevention \(((4.30 - \text{ERA}) \times \frac{\text{IP}}{9} + 0.35\,\text{SV})\).
4. **Within-`(Season, League)` Z-Scores:** Standardizes each metric \(x_{i,s,\ell}\) relative to qualified peers in the same league and season (sign-inverted for `ERA`, `WHIP`, `FIP`, and `BB/9`):
   \[Z_{i,s,\ell} = \frac{x_{i,s,\ell} - \mu_{s,\ell}}{\sigma_{s,\ell}}\]

---


## Reproducibility Guide

### 1. Environment Setup
Clone the repository and install the required Python dependencies:

```bash
git clone https://github.com/willcreager/STAT5720-FinalProject.git
cd STAT5720-FinalProject
pip install -r requirements.txt
```

*(Core dependencies: `pandas`, `numpy`, `scipy`, `scikit-learn`, `matplotlib`, `requests`, `sqlalchemy`, `pyodbc`.)*

### 2. Running the Modeling & Evaluation Notebook
Because the consolidated, entity-resolved dataset (`data/STAT5720-ModelingData.csv`) is included directly in the repository, no local SQL Server setup is required to reproduce the experiments:

1. Open `notebooks/MLB_Award_Vote_Share_Modeling.ipynb` in JupyterLab, VS Code, or Google Colab.
2. Run all cells sequentially to execute:
   * Baseline vs. Engineered v1 vs. Engineered v2 Leave-One-Season-Out cross-validation (2000–2025).
   * Out-of-sample 2026 AL/NL MVP and Cy Young predictions and evaluation against official BBWAA totals.
   * Regeneration of all figures in `docs/figures/`.

### 3. Rebuilding the SQL Server Database from Scratch (Optional)
To re-run the full ETL pipeline against a local Microsoft SQL Server instance (`STAT5720-FinalProject`):
1. Execute `src/ingest_mlb_data.py` to pull team-stint statistics and standings from `://mlb.com` (2000–2026) and link historical `AwardsSharePlayers.csv` vote shares (`2000–2025`) via the SFBB Player ID Map and MLB API birthdate verification.
2. Run `src/build_modeling_table.sql` in SQL Server Management Studio (SSMS) to materialize `dbo.mlb_player_season_modeling`.

---

