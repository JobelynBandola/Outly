# Outly Travel Insights: Data Science (SDG 8)

Data Science final project built on **Outly**, an Android-only Flutter app for planning outings with friends and family. It uses ASEANstats visitor arrival data to measure how far tourism has recovered since 2019 and where the Philippines stands among the ASEAN member states. The findings are shown inside the app on a **Travel insights** screen. The link to **SDG 8 (decent work and economic growth)** is that tourism supports jobs and local businesses, and Outly encourages outings that include local shops and eateries.

> **Video presentation:** _[link to follow]_
> **AI repo (A\* route optimization, same app):** _[link to follow]_
> **App repo (fork of the 3rd-year team's repo):** https://github.com/JobelynBandola/Outly
> **Original 3rd-year repo:** https://github.com/ShinHank/Outly

| Name | Role |
|---|---|
| _[Your name]_ | Data Science and AI |
| Alvendia, Marjol F.; Borillo, Benedict P.; Guial, Ron Emmanuel M. | Outly app (original authors) |

> **How to finish this file:** every line in _[square brackets and italics]_ is a placeholder. Fill them in, then delete this note. The numbers in sections 1 and 6 come from the real output of `analysis/outly_eda.py`. If you re-export the data later, run the script again and update them.

## Contents
1. [Summary](#1-summary)
2. [Background: the Outly app](#2-background-the-outly-app)
3. [Problem statement and objectives](#3-problem-statement-and-objectives)
4. [Dataset](#4-dataset)
5. [Methodology and workflow](#5-methodology-and-workflow)
6. [Findings](#6-findings)
7. [How to run](#7-how-to-run)
8. [Recommendations for Outly](#8-recommendations-for-outly)
9. [Using the analysis in the app](#9-using-the-analysis-in-the-app)
10. [Output files and data dictionary](#10-output-files-and-data-dictionary)
11. [Limitations](#11-limitations)
12. [Project structure](#12-project-structure)
13. [References](#13-references)

## 1. Summary
Using ASEANstats visitor arrival data for 2019 to 2025, this project measures the collapse and recovery of tourism in ASEAN. Philippine arrivals fell from 8.26 million in 2019 to 0.16 million in 2021 (2.0% of 2019), and reached 6.48 million in 2025, which is 78.5% of 2019. ASEAN as a whole is at 99.5% of 2019, so the Philippines ranks 9th of 11 member states on recovery. The Outly app now shows these results on a Travel insights screen, with a reminder that choosing local businesses as outing stops supports the SDG 8 goal of jobs and local growth.

## 2. Background: the Outly app
Outly lets a user plan an outing with stops on a map, participants, expenses, weather, reminders and a shareable plan image. Local businesses are marked on the stop list, and the app already suggests nearby local spots with the note that spending at independent shops and eateries keeps income in the community. That is the link to SDG 8.

The Data Science work adds one screen, **Travel insights**, opened from an icon on the home screen. It does not change the team's existing design.

## 3. Problem statement and objectives
**Problem.** Tourism-dependent local businesses lost most of their customers in 2020 and 2021, and the recovery has been uneven across ASEAN. People planning outings do not see how much local economies still need support, and the app gives no information about it.

**Objectives**
1. Find an SDG 8 dataset from the ASEAN Data Science Explorers resource list and clean it into an analysis-ready table.
2. Measure the pandemic drop and the recovery against 2019.
3. Compare the Philippines with the other ASEAN member states.
4. Feed the results into the app so users can see them.
5. Give recommendations for Outly based on the findings.

## 4. Dataset
| Item | Detail |
|---|---|
| Name | Visitor Arrival to ASEAN Member States by Origin Countries (in person) |
| Publisher | ASEANstats, the ASEAN Secretariat statistics division |
| Link | https://data.aseanstats.org (Visitor Arrival Statistics) |
| Listed in | ASEAN Data Science Explorers resources (ASEANstats Data Portal) |
| Format | Pivot-table export (CSV). Rows are destination country, columns are years |
| Used view | Destination (all 11 ASEAN members and the ASEAN total) by origin "Total Country (World)" |
| Period | 2019 to 2025, yearly |
| Size | 12 rows (11 members plus the ASEAN total) by 7 years = 84 values |
| Date accessed | _[date you exported it]_ |

**Why this dataset.** It is official, covers all ASEAN members, and includes both the pre-pandemic baseline (2019) and the recovery years. Tourism is a direct part of SDG 8 (Target 8.9, promoting sustainable tourism that creates jobs and promotes local culture and products).

_[Optional, if you exported it: a second file, "Philippines by origin country", adds the top source markets chart. Describe it here.]_

## 5. Methodology and workflow
```
ASEANstats export (CSV)  ->  load  ->  clean and check  ->  analyse  ->  insights.json  ->  Outly app screen
```

**Cleaning** (`analysis/outly_eda.py`, which prints a report)
| Step | Why |
|---|---|
| Find the header row with the years | the export has two header rows |
| Convert numbers written as "147 796 972" to numeric | the export uses spaces as thousands separators |
| Treat blank cells as missing | blanks are not zeros |
| Remove duplicate rows and total-of-totals rows | prevents double counting |
| Check that the 11 members add up to the ASEAN row | confirms the data is internally consistent |
| Flag suspicious values | very small values and large falls after recovery |

**Cleaning report (real output)**
- Rows in: 84. Rows out: 84. Duplicates removed: 0. Negative values: 0.
- Missing values: 1 (Lao PDR, 2021).
- The 11 members add up to the ASEAN row in every year (difference 0.00%).
- Flags: Viet Nam 2021 is only 3,500 visitors (0.0% of 2019); Brunei Darussalam falls from 2,267,960 in 2023 to 678,037 in 2024. These are reported as limitations. They were **not** changed.

**Analysis methods**
- **Recovery index:** arrivals in a year divided by arrivals in 2019, times 100. 100 means back to the 2019 level.
- **First-year drop and low point:** the fall from 2019 to 2020 and the lowest year.
- **Country comparison:** the latest year's recovery index for each member, ranked.
- **Share of ASEAN:** Philippine arrivals divided by the ASEAN total.

Tools: Python, Pandas, NumPy, Matplotlib.

## 6. Findings

**Finding 1. The 2020 to 2021 collapse.** Philippine arrivals dropped from 8,260,913 in 2019 to 1,482,535 in 2020 (17.9% of 2019, an 82.1% fall) and to 163,879 in 2021 (2.0%). ASEAN as a whole followed almost the same path (18.4% in 2020 and 2.1% in 2021, where the 2021 ASEAN figure excludes Lao PDR because its value is missing). Figure: `home_arrivals_by_year.png`.

**Finding 2. A slower recovery than ASEAN.** Both started recovering in 2022 and were close in 2023 (Philippines 66.0%, ASEAN 70.5%). The gap then widened: in 2024 the Philippines was at 72.0% and ASEAN at 95.1%, and in 2025 the Philippines was at 78.5% and ASEAN at 99.5%. Figure: `home_vs_asean_recovery.png`.

**Finding 3. Rank among the 11 member states.** In 2025 the Philippines ranks 9th of 11 on recovery. Malaysia (161.7%) and Viet Nam (117.5%) are above their 2019 level; Lao PDR (95.6%) and Indonesia (95.5%) are close. Myanmar (22.3%) and Brunei Darussalam (16.7%) are far behind, but see the limitations for Brunei. Figure: `recovery_by_country.png`.

**Finding 4. A smaller share of ASEAN tourism.** The Philippines had 5.6% of ASEAN arrivals in 2019 and 4.4% in 2025. In 2025 it is still about 1.78 million visitors below its 2019 level. Figure: `asean_arrivals_by_year.png`.

_[Optional Finding 5 if you add the second export: the top source markets for the Philippines, their share, and how each compares with 2019. Figure: `top_source_markets.png`.]_

**Reading the findings.** The data shows how many visitors arrived, not why. Possible reasons for the slower Philippine recovery (travel rules, flight connections, competition from other destinations) are hypotheses and are not tested here.

## 7. How to run
```bash
cd analysis
pip install -r requirements.txt
# 1. Put the ASEANstats export in analysis/data/ (the file in this repo is
#    data/asean_arrivals_world.csv)
# 2. Run it
python outly_eda.py data/asean_arrivals_world.csv
# Optional: add the Philippines-by-origin export for the top source markets chart
python outly_eda.py data/asean_arrivals_world.csv data/ph_arrivals_by_origin.csv
```
Outputs are written to `analysis/output/`. Copy `analysis/output/insights.json` to `assets/insights.json` in the app, then run the app with `flutter run`.

## 8. Recommendations for Outly
1. Keep the Travel insights screen so users see that local economies are still recovering, with a link to the app's local-business suggestions.
2. When a user adds stops, highlight the stops marked as local businesses and say that they support local jobs.
3. Consider a "support local" tag in the shared plan image.
4. Refresh the analysis each year when ASEANstats publishes new figures.
5. Add Philippine domestic tourism data if it becomes available, because Outly's users are mostly local.

## 9. Using the analysis in the app
The app reads `assets/insights.json` and shows it on the **Travel insights** screen (`lib/screens/insights_screen.dart`), opened from the insights icon in the home screen's top bar. The screen shows the headline recovery figure, the collapse-and-recovery by year, how the ASEAN countries compare (with the Philippines highlighted), the data source, and the data notes. Nothing is hard-coded, so running the analysis again and replacing the JSON file updates the screen.

The app already uses public APIs for maps and weather (OpenStreetMap, Nominatim, Overpass, Open-Meteo). The tourism series is used as a downloaded export because the portal offers it as a pivot-table download. _[If you also use the ASEANstats API (api.aseanstats.org), describe how here. Only claim it if you really use it.]_

## 10. Output files and data dictionary
| File | Contents |
|---|---|
| `analysis/output/cleaned_arrivals.csv` | cleaned data: `destination`, `origin`, `year`, `arrivals` |
| `analysis/output/recovery_index.csv` | each country's arrivals as a percent of 2019, by year |
| `analysis/output/insights.json` | results used by the app (below) |
| `analysis/output/*.png` | charts used in the findings |

`insights.json` fields: `title`, `country`, `source`, `baseline_year`, `latest_year`, `years`, `home` (arrivals and `percent_of_2019` by year, `trough_year`, `latest_percent_of_2019`, `visitors_below_baseline`, `rank_by_recovery`, `rank_of`, `share_of_asean_percent`), `asean` (arrivals and `percent_of_2019` by year), `countries` (name and latest recovery for each member), `notes` (data-quality notes), and `top_markets` when the second file is provided.

## 11. Limitations
- **Visitors are not Outly's users.** The data counts international visitor arrivals, while most Outly users are local residents planning outings. The link to the app is through SDG 8 and local businesses, not through a direct measure of user behavior.
- **2025 may be provisional.** Check the portal's note for the latest year before you present it as final.
- **Possible data quirks, left as published.** Lao PDR has no 2021 value (so the 2021 ASEAN total leaves it out). Viet Nam 2021 is 3,500 visitors, which is very low. Brunei Darussalam falls sharply in 2024. Timor-Leste has very small numbers, so its percentages swing a lot. These should be checked against the national sources.
- **Different countries may count visitors differently** (for example by nationality or by border crossing), so cross-country comparisons are approximate.
- **Arrivals are not spending.** More visitors does not directly mean more income or jobs for local businesses.
- The analysis shows patterns, not causes.

## 12. Project structure
```
outly-ds/
├── README.md
├── video_storyboard.md
├── analysis/
│   ├── outly_eda.py          # cleaning and analysis script
│   ├── requirements.txt
│   ├── data/                 # the ASEANstats export(s)
│   └── output/               # figures, cleaned data, insights.json
└── app/                      # the files added to the Outly app
    ├── lib/screens/insights_screen.dart   # new screen
    ├── lib/screens/home_screen.dart       # adds the insights icon
    ├── pubspec.yaml                       # registers assets/insights.json
    └── assets/insights.json               # copy of the analysis output
```

## 13. References
ASEANstats. (n.d.). _ASEANstats Data Portal: Visitor Arrival Statistics_ [Data set]. ASEAN Secretariat. https://data.aseanstats.org

Harris, C. R., Millman, K. J., van der Walt, S. J., et al. (2020). Array programming with NumPy. _Nature, 585_, 357-362. https://doi.org/10.1038/s41586-020-2649-2

Hunter, J. D. (2007). Matplotlib: A 2D graphics environment. _Computing in Science & Engineering, 9_(3), 90-95. https://doi.org/10.1109/MCSE.2007.55

McKinney, W. (2010). Data structures for statistical computing in Python. _Proceedings of the 9th Python in Science Conference_, 56-61.

United Nations. (n.d.). _Goal 8: Promote sustained, inclusive and sustainable economic growth, full and productive employment and decent work for all._ https://sdgs.un.org/goals/goal8

United Nations World Tourism Organization. (n.d.). _Economic contribution and SDG._ https://unwto.org/tourism-statistics/economic-contribution-SDG

Wickham, H. (2014). Tidy data. _Journal of Statistical Software, 59_(10), 1-23. https://doi.org/10.18637/jss.v059.i10

> Check each reference before submission, and add any others you use.
