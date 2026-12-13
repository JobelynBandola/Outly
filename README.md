# Outly Travel Insights

### Data Science Project | ASEAN Tourism & SDG 8

[![Platform](https://img.shields.io/badge/Platform-Android-green)]()
[![Framework](https://img.shields.io/badge/Framework-Flutter-02569B)]()
[![Data](https://img.shields.io/badge/Data-ASEANstats-2563EB)]()
[![Goal](https://img.shields.io/badge/SDG-8-orange)]()

> **Project aim:** Measure how ASEAN tourism has recovered after the pandemic and show the Philippines' position in the Outly mobile app.

Outly is an Android-only Flutter app for planning outings with friends and family. This project adds tourism-recovery insights to the app using official ASEAN visitor-arrival data.

The findings support **SDG 8: Decent Work and Economic Growth** because tourism helps sustain jobs and local businesses. Outly turns these insights into a reminder for users to consider local shops and eateries when choosing outing stops.

---

## Table of Contents

1. [Project Summary](#project-summary)
2. [The Outly App](#the-outly-app)
3. [Problem and Objectives](#problem-and-objectives)
4. [Dataset](#dataset)
5. [Methodology](#methodology)
6. [Key Findings](#key-findings)
7. [How to Run](#how-to-run)
8. [Recommendations](#recommendations-for-outly)
9. [App Integration](#app-integration)
10. [Output and Data Dictionary](#output-and-data-dictionary)
11. [Limitations](#limitations)
12. [Project Structure](#project-structure)
13. [Team and Resources](#team-and-resources)
14. [References](#references)

---

## Project Summary

Using ASEANstats visitor-arrival data from **2019 to 2025**, this project measures the pandemic collapse and later recovery of tourism across ASEAN.

| Key measure | Result |
|---|---:|
| Philippines arrivals in 2019 | 8.26 million |
| Philippines arrivals at the 2021 low | 0.16 million |
| Philippines recovery in 2025 | 78.5% of 2019 |
| ASEAN recovery in 2025 | 99.5% of 2019 |
| Philippines rank in 2025 | 9th out of 11 |
| Philippines share of ASEAN arrivals in 2025 | 4.4% |

The results appear on an in-app **Travel insights** screen. They encourage users to support local businesses, but they do not claim that visitor-arrival figures directly measure app users or local revenue.

---

## The Outly App

Outly lets users plan an outing with:

- Stops displayed on a map
- Participants
- Expenses
- Weather information
- Reminders
- Multi-day schedules
- Route optimization
- Shareable outing-plan images
- Nearby local places and businesses

Local businesses can be marked in the stop list, and Outly already suggests nearby independent shops and eateries. This is the connection to SDG 8: choosing local stops may help keep income within the community.

The data science work adds one screen, **Travel insights**, accessible from an insights icon in the home screen top bar. It does not replace or redesign the team's existing interface.

---

## Problem and Objectives

### Problem Statement

Tourism-dependent local businesses experienced a severe loss of customers in 2020 and 2021, and recovery has been uneven across ASEAN. People planning outings do not typically see how much local economies may still need support.

### Objectives

1. Find and clean an SDG 8-related dataset from the ASEAN Data Science Explorers resources.
2. Measure the pandemic drop and recovery against 2019.
3. Compare the Philippines with other ASEAN member states.
4. Add the results to the Outly app.
5. Provide recommendations for Outly based on the findings.

---

## Dataset

| Item | Detail |
|---|---|
| Dataset name | Visitor Arrival to ASEAN Member States by Origin Countries (in person) |
| Publisher | ASEANstats, ASEAN Secretariat statistics division |
| Source | [ASEANstats Data Portal](https://data.aseanstats.org) - Visitor Arrival Statistics |
| Resource category | ASEAN Data Science Explorers resources |
| Format | Pivot-table CSV export |
| Data view used | All 11 ASEAN members and the ASEAN total, with origin **Total Country (World)** |
| Period | 2019-2025 |
| Dataset size | 12 destination rows and 7 yearly columns, or 84 values |
| Data access date | **To be completed with the actual export date** |

### Why This Dataset

It is an official ASEAN dataset that covers all member states and includes both the pre-pandemic 2019 baseline and years of pandemic recovery.

Tourism is directly relevant to **SDG 8.9**, which promotes sustainable tourism that creates jobs and supports local culture and products.

### Optional Source-Market Data

If an additional Philippines-by-origin export is provided, it can add a "Top Source Markets" chart. Otherwise, this optional finding is not included.

---

## Methodology

```text
ASEANstats CSV
  -> Load
  -> Clean and validate
  -> Analyze
  -> Write insights.json
  -> Display in the Outly app
```

The analysis is available in two complementary formats:

- [analysis/outly_eda.ipynb](analysis/outly_eda.ipynb) provides a 36-cell interactive EDA for presentation, inspection, and step-by-step execution.
- [analysis/outly_eda.py](analysis/outly_eda.py) provides the reproducible command-line workflow for producing repository and app-ready outputs.

The notebook is the recommended place to inspect and explain the exploratory process. The script remains the fastest option for regenerating the bundled files used by the app.

### Cleaning and Validation

Both analysis formats implement the same cleaning and validation approach:

| Step | Purpose |
|---|---|
| Finds the header row containing yearly columns | Handles exports with two header rows |
| Converts values such as `147 796 972` to numbers | Normalizes thousands separators |
| Converts blank cells to missing values | Prevents blanks from being treated as zero |
| Removes duplicate destination-origin-year rows | Avoids double counting |
| Removes totals of totals | Prevents rows from being counted again |
| Checks member totals against the ASEAN row | Confirms internal consistency |
| Flags unusual values | Highlights possible source-data concerns |

### Cleaning Report

The real script output reported:

- **84 rows in, 84 rows out**
- **0 duplicate rows removed**
- **0 negative values**
- **1 missing value:** Lao PDR in 2021
- **No difference** between the 11 member totals and the ASEAN row in every year
- **Viet Nam 2021:** only 3,500 visitors, or 0.0% of 2019
- **Brunei Darussalam:** arrivals fell from 2,267,960 in 2023 to 678,037 in 2024

These unusual values were preserved and documented rather than modified.

### Analysis Methods

- **Recovery index:** arrival count in a year divided by its 2019 count, multiplied by 100
- **Low point:** the lowest post-2019 recovery percentage
- **Country comparison:** each member state's latest-year recovery percentage
- **Country ranking:** descending ranking of the latest recovery percentages
- **ASEAN share:** Philippine arrivals divided by ASEAN total arrivals

### Tools

- Python
- Pandas
- NumPy
- Matplotlib
- Jupyter Notebook / VS Code Notebook

---

## Key Findings

### 1. The 2020-2021 Collapse

Philippines arrivals fell sharply:

- **2019:** 8,260,913
- **2020:** 1,482,535 (**17.9%** of 2019)
- **2021:** 163,879 (**2.0%** of 2019)

This was an **82.1% fall** from 2019 to 2020 and an extremely low point in 2021.

ASEAN as a whole reached **18.4%** of 2019 in 2020 and **2.1%** in 2021. The 2021 ASEAN figure excludes Lao PDR because that value is missing.

![Philippines visitor arrivals by year](analysis/output/home_arrivals_by_year.png)

### 2. Recovery Was Slower Than the ASEAN Average

The Philippines and ASEAN both began recovering in 2022:

| Year | Philippines | ASEAN |
|---|---:|---:|
| 2022 | 32.1% | 29.9% |
| 2023 | 66.0% | 70.5% |
| 2024 | 72.0% | 95.1% |
| 2025 | 78.5% | 99.5% |

The Philippines was close to the ASEAN recovery level in 2023, but the gap widened afterward.

![Philippines compared with ASEAN recovery](analysis/output/home_vs_asean_recovery.png)

### 3. The Philippines Ranked 9th in 2025

Malaysia and Viet Nam were already above their 2019 arrival levels:

| Country | 2025 recovery |
|---|---:|
| Malaysia | 161.7% |
| Viet Nam | 117.5% |
| Lao PDR | 95.6% |
| Indonesia | 95.5% |
| Singapore | 88.5% |
| Cambodia | 84.3% |
| Thailand | 82.6% |
| Timor-Leste | 79.4% |
| Philippines | 78.5% |
| Myanmar | 22.3% |
| Brunei Darussalam | 16.7% |

Myanmar and Brunei remain far below their 2019 baselines. Brunei's unusual 2024 figure should be checked against the national source.

![Recovery by ASEAN country](analysis/output/recovery_by_country.png)

### 4. The Philippines Has a Smaller Share of ASEAN Tourism

- Philippines share in 2019: **5.6%**
- Philippines share in 2025: **4.4%**
- Visitors below the 2019 level in 2025: approximately **1.78 million**

This means visitor arrivals fell, and the Philippines also received a smaller proportion of ASEAN tourism in 2025.

![ASEAN arrivals by year](analysis/output/asean_arrivals_by_year.png)

### Reading the Findings

These figures show **how many visitors arrived**. They do not show why recovery differed. Travel rules, flight connections, and destination competition are possible explanations, but they are hypotheses rather than conclusions tested by this analysis.

---

## How to Run

### Option 1: Interactive EDA Notebook

Open [analysis/outly_eda.ipynb](analysis/outly_eda.ipynb) in Jupyter or VS Code and select a Python 3 kernel.

Install the analysis dependencies if needed:

```powershell
cd analysis
pip install -r requirements.txt
pip install jupyter
cd ..
```

Run the notebook cells from top to bottom. The notebook:

- Loads [analysis/data/asean_arrivals_world.csv](analysis/data/asean_arrivals_world.csv)
- Presents initial inspection, cleaning, validation, descriptive statistics, and charts
- Exports cleaned CSV files, recovery data, and app-compatible JSON
- Writes results to `analysis/notebook_output/` when run from the analysis folder
- Writes results to `/kaggle/working/notebook_output/` when run in Kaggle

The notebook writes to `notebook_output/` instead of overwriting existing repository outputs or the Flutter asset. Review the generated JSON before copying it intentionally to [assets/insights.json](assets/insights.json).

### Option 2: Reproducible Python Script

Prepare the analysis dependencies:

```powershell
cd analysis
pip install -r requirements.txt
```

Place any additional ASEANstats export in [analysis/data](analysis/data). The repository already includes [analysis/data/asean_arrivals_world.csv](analysis/data/asean_arrivals_world.csv).

Run the script:

```powershell
python outly_eda.py data/asean_arrivals_world.csv
```

To add Philippines source-market analysis, provide a second export:

```powershell
python outly_eda.py data/asean_arrivals_world.csv data/ph_arrivals_by_origin.csv
```

### Update the App

Outputs are written to [analysis/output](analysis/output). Copy [analysis/output/insights.json](analysis/output/insights.json) to [assets/insights.json](assets/insights.json).

Then run the app:

```powershell
cd ..
flutter pub get
flutter run
```

---

## Recommendations for Outly

1. **Keep the Travel insights screen** so users can see that local economies may still be recovering.
2. **Highlight local-business stops** when users add places to an outing.
3. **Add a "support local" label** to the shared plan image.
4. **Refresh the analysis yearly** when ASEANstats publishes new figures.
5. **Add Philippine domestic-tourism data** if available, since Outly's users are mostly local residents.

---

## App Integration

The app reads [assets/insights.json](assets/insights.json) and displays it in [lib/screens/insights_screen.dart](lib/screens/insights_screen.dart).

The screen is opened from the insights icon in [lib/screens/home_screen.dart](lib/screens/home_screen.dart). It shows:

- The headline recovery figure
- Collapse and recovery by year
- ASEAN country comparisons
- The Philippines in context
- The data source
- Data-quality notes
- Optional top source markets
- A practical link to supporting local businesses

The values are loaded from JSON rather than hard-coded, so replacing the asset after rerunning the analysis updates the screen.

Outly uses public APIs for maps and weather:

- OpenStreetMap
- Nominatim
- Overpass
- Open-Meteo

Tourism data is stored as a bundled export because the portal provides it as a pivot-table download.

---

## Output and Data Dictionary

| File | Contents |
|---|---|
| [analysis/output/cleaned_arrivals.csv](analysis/output/cleaned_arrivals.csv) | Cleaned data: destination, origin, year, and arrivals |
| [analysis/output/recovery_index.csv](analysis/output/recovery_index.csv) | Each country's arrivals as a percentage of 2019 |
| [analysis/output/insights.json](analysis/output/insights.json) | App-ready findings |
| [analysis/output/*.png](analysis/output) | Charts used in the findings |
| [analysis/outly_eda.ipynb](analysis/outly_eda.ipynb) | Interactive EDA, visualizations, validation, findings, and compatible exports |
| `analysis/notebook_output/` | Optional exports generated by the notebook; not automatically copied into the app |

### `insights.json` Fields

| Field | Description |
|---|---|
| `title` | Display title |
| `country` | Home country: Philippines |
| `source` | Data source description |
| `baseline_year` | Recovery baseline |
| `latest_year` | Most recent year in the dataset |
| `years` | List of analysed years |
| `home` | Philippines arrivals, recovery, trough, rank, and ASEAN share |
| `asean` | ASEAN arrivals and recovery percentages |
| `countries` | Latest recovery percentage for every member |
| `notes` | Data-quality and interpretation notes |
| `top_markets` | Optional top-source-market data |

---

## Limitations

- **Visitor arrivals are not app usage.** The dataset measures international arrivals, while most Outly users may be local residents planning outings.
- **2025 may be provisional.** Check the ASEANstats portal before presenting the latest year as final.
- **Lao PDR has no 2021 value.** The 2021 ASEAN total leaves it out.
- **Viet Nam 2021 is unusually low.** Its 3,500 visitors should be checked against the source.
- **Brunei Darussalam's 2024 value dropped sharply.** It should be checked against national sources.
- **Timor-Leste has very small counts.** Its percentage changes can appear large.
- **Countries may define or count visitors differently.** Cross-country comparisons are approximate.
- **Arrivals are not spending.** Higher visitor counts do not directly prove higher income or jobs.
- **The analysis shows patterns, not causes.** It does not test whether travel rules, transport, or competition caused the differences.

---

## Project Structure

```text
Outly/
├── README.md
├── video_storyboard.md
├── analysis/
│   ├── outly_eda.py
│   ├── outly_eda.ipynb
│   ├── requirements.txt
│   ├── data/
│   │   └── asean_arrivals_world.csv
│   ├── output/
│       ├── cleaned_arrivals.csv
│       ├── recovery_index.csv
│       ├── insights.json
│       └── *.png
│   └── notebook_output/   # optional EDA notebook exports
├── assets/
│   └── insights.json
├── lib/
│   ├── screens/
│   │   ├── home_screen.dart
│   │   └── insights_screen.dart
│   ├── models/
│   ├── services/
│   ├── core/
│   └── widgets/
├── test/
├── pubspec.yaml
└── pubspec.lock
```

---

## Team and Resources

### Presentation

- **Video presentation:** https://drive.google.com/file/d/1MVv3WjDdakkQMTWjF6RaE9QopiBauoni/view?usp=sharing
- **AI Repository:** https://github.com/JobelynBandola/Outly-AI

### Data Science and AI Team

- Bajio, Sandara B.
- Bandola, Jobelyn G.
- De Los Reyes, Karylle L.

### Outly App Team

- Alvendia, Marjol F.
- Borillo, Benedict P.
- Guial, Ron Emmanuel M.

### Repositories

- [Current Outly app repository](https://github.com/JobelynBandola/Outly)
- [Original 3rd-year repository](https://github.com/ShinHank/Outly)

---

## References

ASEANstats. (n.d.). *ASEANstats Data Portal: Visitor Arrival Statistics* [Dataset]. ASEAN Secretariat. https://data.aseanstats.org

Harris, C. R., Millman, K. J., van der Walt, S. J., et al. (2020). Array programming with NumPy. *Nature, 585*, 357-362. https://doi.org/10.1038/s41586-020-2649-2

Hunter, J. D. (2007). Matplotlib: A 2D graphics environment. *Computing in Science & Engineering, 9*(3), 90-95. https://doi.org/10.1109/MCSE.2007.55

McKinney, W. (2010). Data structures for statistical computing in Python. *Proceedings of the 9th Python in Science Conference*, 56-61.

United Nations. (n.d.). *Goal 8: Promote sustained, inclusive and sustainable economic growth, full and productive employment and decent work for all.* https://sdgs.un.org/goals/goal8

United Nations World Tourism Organization. (n.d.). *Economic contribution and SDG.* https://unwto.org/tourism-statistics/economic-contribution-SDG

Wickham, H. (2014). Tidy data. *Journal of Statistical Software, 59*(1), 56-61.
