"""Outly - Data Science (SDG 8: Decent work and economic growth)

How far has ASEAN tourism recovered since 2019, and where does the
Philippines stand? Cleans the ASEANstats "Visitor Arrival to ASEAN Member
States by Origin Countries" export, measures the pandemic collapse and the
recovery, makes charts, and writes insights.json for the Outly app.

Run (from the analysis folder):
    python outly_eda.py data/asean_arrivals_world.csv
    python outly_eda.py data/asean_arrivals_world.csv data/ph_arrivals_by_origin.csv

The second file is optional. It adds the Philippines' top source markets.
Each "# %%" is a cell, so you can also run it step by step in VS Code.

Source: ASEANstats Data Portal, Visitor Arrival Statistics
        https://data.aseanstats.org
"""

# %% Imports and config
import csv
import json
import re
import sys
from pathlib import Path

import matplotlib

matplotlib.use("Agg")  # draw to files; no window needed
import matplotlib.pyplot as plt
import pandas as pd

CONFIG = {
    "home": "Philippines",          # the country Outly is built for
    "asean_row": "ASEAN",           # the row that is the total of all members
    "baseline_year": 2019,          # the last normal year before the pandemic
    "source_note": (
        "ASEANstats Data Portal, Visitor Arrival Statistics (visitor arrivals "
        "to ASEAN Member States by origin country, in person), https://data.aseanstats.org"
    ),
    # Names in the "origin" column that mean "all origins together".
    "origin_total_pattern": r"^(total|world|all)\b",
}

OUT = Path("output")
BLUE, ORANGE, GRAY, INK, MUTED = "#257de0", "#f47230", "#b8c4bf", "#191919", "#666666"


# %% Load the pivot export
def parse_number(text):
    """'147 796 972' -> 147796972.0; blanks and '-' -> NaN."""
    cleaned = re.sub(r"[\s  ,]", "", str(text))
    try:
        return float(cleaned)
    except ValueError:
        return float("nan")


def read_pivot(path):
    """Reads a pivot-table export (years as columns) into a tidy table.

    Returns columns: destination, origin, year, arrivals.
    """
    path = Path(path)
    if path.suffix.lower() in (".xlsx", ".xls"):
        rows = pd.read_excel(path, header=None, dtype=str).fillna("").values.tolist()
    else:
        with open(path, newline="", encoding="utf-8-sig") as f:
            rows = list(csv.reader(f))

    header_at = next(
        (i for i, r in enumerate(rows) if sum(bool(re.fullmatch(r"\d{4}", c.strip())) for c in r) >= 2),
        None,
    )
    if header_at is None:
        raise SystemExit("Could not find a header row with years (like 2019, 2020...).")
    header = [c.strip() for c in rows[header_at]]
    year_cols = [i for i, c in enumerate(header) if re.fullmatch(r"\d{4}", c)]
    label_cols = list(range(0, year_cols[0]))
    if len(label_cols) < 2:
        raise SystemExit("Expected two label columns: destination and origin.")

    records, last_dest = [], ""
    for r in rows[header_at + 1:]:
        r = [c.strip() for c in r] + [""] * (len(header) - len(r))
        dest = r[label_cols[0]] or last_dest   # pivot exports blank repeated labels
        origin = r[label_cols[1]]
        if not r[label_cols[0]] and not origin and not any(r[i] for i in year_cols):
            continue
        if dest.lower().startswith(("grand total", "total of")):
            continue
        last_dest = dest
        for i in year_cols:
            records.append((dest, origin, int(header[i]), parse_number(r[i])))
    return pd.DataFrame(records, columns=["destination", "origin", "year", "arrivals"])


# %% Clean and check
def check_and_clean(df):
    """Cleaning report plus data-quality notes for the write-up."""
    report = {"rows_in": int(len(df))}
    df = df.copy()
    df["destination"] = df["destination"].str.replace(r"\s+", " ", regex=True).str.strip()
    report["duplicate_rows_removed"] = int(df.duplicated(["destination", "origin", "year"]).sum())
    df = df.drop_duplicates(["destination", "origin", "year"])
    report["negative_values"] = int((df["arrivals"] < 0).sum())
    df.loc[df["arrivals"] < 0, "arrivals"] = float("nan")

    missing = df[df["arrivals"].isna()]
    report["missing_cells"] = [f"{r.destination} {r.year}" for r in missing.itertuples()]
    report["rows_out"] = int(len(df))
    return df, report


def quality_notes(world, members, baseline, asean_row):
    """Things a reader should know before trusting the numbers."""
    notes = []
    wide = world.pivot_table(index="destination", columns="year", values="arrivals", dropna=False)
    years = list(wide.columns)

    for y in years:
        absent = [m for m in members if pd.isna(wide.loc[m, y])]
        if absent:
            notes.append(
                f"{', '.join(absent)} has no value for {y}, so the {y} ASEAN total "
                f"does not include it."
            )
        if asean_row in wide.index:
            gap = wide.loc[members, y].sum() - wide.loc[asean_row, y]
            if abs(gap) > 0.005 * wide.loc[asean_row, y]:
                notes.append(f"In {y} the member rows differ from the ASEAN row by {gap:,.0f}.")

    for m in members:
        base = wide.loc[m, baseline] if baseline in wide.columns else float("nan")
        prev = None
        for y in years:
            v = wide.loc[m, y]
            if pd.notna(v) and pd.notna(base) and base > 0 and v < 0.005 * base:
                notes.append(
                    f"{m} {y} is {v:,.0f}, under 0.5% of its {baseline} value. "
                    f"Check it against the source."
                )
            # The first year after the baseline is the pandemic drop, not a data problem.
            if pd.notna(v) and prev is not None and pd.notna(base) and base > 0 and y > baseline + 1:
                if prev >= 0.5 * base and v < 0.5 * prev:
                    notes.append(
                        f"{m} fell by more than half from {y - 1} to {y} "
                        f"({prev:,.0f} to {v:,.0f}) after recovering. Check the source."
                    )
            prev = v if pd.notna(v) else prev
    return notes


# %% Analysis
def analyze(world):
    base, home, asean_row = CONFIG["baseline_year"], CONFIG["home"], CONFIG["asean_row"]
    wide = world.pivot_table(index="destination", columns="year", values="arrivals", dropna=False)
    years = [int(y) for y in wide.columns]
    latest = max(years)
    members = [d for d in wide.index if d != asean_row]
    if home not in wide.index:
        raise SystemExit(f'"{home}" not found. Destinations: {list(wide.index)}')

    pct = wide.div(wide[base], axis=0) * 100          # recovery index, baseline = 100

    ranked = pct.loc[members, latest].dropna().sort_values(ascending=False)
    rank = int(list(ranked.index).index(home)) + 1

    after = [y for y in years if y > base]
    trough_year = int(pct.loc[home, after].idxmin())
    h = {
        "name": home,
        "arrivals": {int(y): _num(wide.loc[home, y]) for y in years},
        "percent_of_2019": {int(y): _round(pct.loc[home, y]) for y in years},
        "drop_first_year_percent": _round(100 - pct.loc[home, base + 1]),
        "trough_year": trough_year,
        "trough_percent_of_2019": _round(pct.loc[home, trough_year]),
        "latest_percent_of_2019": _round(pct.loc[home, latest]),
        "visitors_below_baseline": _num(wide.loc[home, base] - wide.loc[home, latest]),
        "rank_by_recovery": rank,
        "rank_of": int(len(ranked)),
        "share_of_asean_percent": _round(100 * wide.loc[home, latest] / wide.loc[asean_row, latest]),
    }
    a = {
        "arrivals": {int(y): _num(wide.loc[asean_row, y]) for y in years},
        "percent_of_2019": {int(y): _round(pct.loc[asean_row, y]) for y in years},
    }
    countries = [{"name": c, "latest_percent_of_2019": _round(v)} for c, v in ranked.items()]
    return wide, pct, years, members, h, a, countries


def _num(x):
    return None if pd.isna(x) else int(round(float(x)))


def _round(x):
    return None if pd.isna(x) else round(float(x), 1)


def top_markets(origin_df):
    """Philippines' top source markets in the latest year, from the second file."""
    home, base = CONFIG["home"], CONFIG["baseline_year"]
    d = origin_df[origin_df["destination"] == home]
    d = d[~d["origin"].str.lower().str.match(CONFIG["origin_total_pattern"])]
    wide = d.pivot_table(index="origin", columns="year", values="arrivals", dropna=False)
    latest = int(max(wide.columns))
    total = wide[latest].sum()
    top = wide[latest].dropna().sort_values(ascending=False).head(10)
    items = []
    for origin, value in top.items():
        b = wide.loc[origin, base] if base in wide.columns else float("nan")
        items.append({
            "country": origin,
            "arrivals": _num(value),
            "share_percent": _round(100 * value / total),
            "percent_of_2019": _round(100 * value / b) if pd.notna(b) and b > 0 else None,
        })
    return {"year": latest, "items": items}


# %% Charts
def frame(ax, title, ylabel=None, grid_axis="y"):
    ax.set_title(title, loc="left", fontsize=12, fontweight="bold", color=INK)
    if ylabel:
        ax.set_ylabel(ylabel, color=MUTED)
    ax.spines[["top", "right", "left"]].set_visible(False)
    ax.tick_params(colors=MUTED, length=0)
    ax.grid(axis=grid_axis, color="#e6e6e6", lw=0.8)
    ax.set_axisbelow(True)


def save(fig, name):
    fig.tight_layout()
    fig.savefig(OUT / name, dpi=160)
    plt.close(fig)


def chart_asean_total(a, years, notes):
    vals = [a["arrivals"][y] / 1e6 for y in years]
    fig, ax = plt.subplots(figsize=(8, 4.5))
    bars = ax.bar([str(y) for y in years], vals, color=BLUE, width=0.62)
    for b, v in zip(bars, vals):
        ax.annotate(f"{v:,.1f}", (b.get_x() + b.get_width() / 2, v), ha="center",
                    va="bottom", fontsize=9, color=INK, xytext=(0, 2), textcoords="offset points")
    frame(ax, "ASEAN visitor arrivals by year", "Millions of visitors")
    caveat = next((n for n in notes if "ASEAN total" in n), None)
    if caveat:
        ax.text(0, -0.16, caveat, transform=ax.transAxes, fontsize=8, color=MUTED)
    save(fig, "asean_arrivals_by_year.png")


def chart_recovery_by_country(countries, latest):
    names = [c["name"] for c in countries][::-1]
    vals = [c["latest_percent_of_2019"] for c in countries][::-1]
    colors = [BLUE if n == CONFIG["home"] else GRAY for n in names]
    fig, ax = plt.subplots(figsize=(8, 4.8))
    bars = ax.barh(names, vals, color=colors, height=0.62)
    for b, v in zip(bars, vals):
        ax.annotate(f"{v:.0f}%", (v, b.get_y() + b.get_height() / 2), va="center",
                    fontsize=9, color=INK, xytext=(4, 0), textcoords="offset points",
                    bbox=dict(facecolor="white", edgecolor="none", pad=1.2), zorder=5)
    ax.axvline(100, color="#444", lw=1, ls="--")
    ax.set_xlim(0, max(vals) * 1.12)
    frame(ax, f"Visitor arrivals in {latest} as a share of {CONFIG['baseline_year']}",
          grid_axis="x")
    ax.set_xlabel(f"% of {CONFIG['baseline_year']} arrivals (dashed line = back to {CONFIG['baseline_year']} level)",
                  color=MUTED)
    save(fig, "recovery_by_country.png")


def chart_home_vs_asean(h, a, years):
    base = CONFIG["baseline_year"]
    fig, ax = plt.subplots(figsize=(8, 4.5))
    hv = [h["percent_of_2019"][y] for y in years]
    av = [a["percent_of_2019"][y] for y in years]
    ax.plot(years, hv, color=BLUE, lw=2.2, marker="o", ms=6, label=CONFIG["home"])
    ax.plot(years, av, color=ORANGE, lw=2.2, marker="o", ms=6, label="ASEAN total")
    ax.annotate(f"{hv[-1]:.0f}%", (years[-1], hv[-1]), xytext=(6, -2), textcoords="offset points",
                color=INK, fontsize=9)
    ax.annotate(f"{av[-1]:.0f}%", (years[-1], av[-1]), xytext=(6, 2), textcoords="offset points",
                color=INK, fontsize=9)
    ax.axhline(100, color="#444", lw=1, ls="--")
    ax.set_xticks(years)
    ax.set_xlim(years[0] - 0.3, years[-1] + 0.7)
    frame(ax, f"Recovery of visitor arrivals ({base} = 100)", "Index")
    ax.legend(frameon=False, loc="lower right", fontsize=9)
    save(fig, "home_vs_asean_recovery.png")


def chart_home_arrivals(h, years):
    vals = [h["arrivals"][y] / 1e6 for y in years]
    fig, ax = plt.subplots(figsize=(8, 4.5))
    bars = ax.bar([str(y) for y in years], vals, color=BLUE, width=0.62)
    for b, v in zip(bars, vals):
        ax.annotate(f"{v:.2f}", (b.get_x() + b.get_width() / 2, v), ha="center", va="bottom",
                    fontsize=9, color=INK, xytext=(0, 2), textcoords="offset points")
    ax.axhline(vals[0], color="#444", lw=1, ls="--")
    frame(ax, f"Visitor arrivals to {CONFIG['home']} by year", "Millions of visitors")
    save(fig, "home_arrivals_by_year.png")


def chart_top_markets(tm):
    items = tm["items"][::-1]
    fig, ax = plt.subplots(figsize=(8, 4.8))
    bars = ax.barh([i["country"] for i in items], [i["share_percent"] for i in items],
                   color=BLUE, height=0.62)
    for b, i in zip(bars, items):
        ax.annotate(f"{i['share_percent']:.1f}%", (i["share_percent"], b.get_y() + b.get_height() / 2),
                    va="center", fontsize=9, color=INK, xytext=(4, 0), textcoords="offset points")
    frame(ax, f"Top source markets for {CONFIG['home']}, {tm['year']}", grid_axis="x")
    ax.set_xlabel("Share of arrivals (%)", color=MUTED)
    save(fig, "top_source_markets.png")


# %% Run
def main(world_path, origin_path=None):
    OUT.mkdir(exist_ok=True)
    raw = read_pivot(world_path)
    world, report = check_and_clean(raw)

    base, asean_row = CONFIG["baseline_year"], CONFIG["asean_row"]
    members = sorted(d for d in world["destination"].unique() if d != asean_row)
    notes = quality_notes(world, members, base, asean_row)
    report["data_quality_notes"] = notes
    print("Cleaning report:", json.dumps(report, indent=2, ensure_ascii=False))
    world.to_csv(OUT / "cleaned_arrivals.csv", index=False)

    wide, pct, years, members, h, a, countries = analyze(world)
    latest = max(years)
    pct.round(1).to_csv(OUT / "recovery_index.csv")

    chart_asean_total(a, years, notes)
    chart_recovery_by_country(countries, latest)
    chart_home_vs_asean(h, a, years)
    chart_home_arrivals(h, years)

    insights = {
        "title": "Tourism recovery in ASEAN (SDG 8)",
        "country": CONFIG["home"],
        "source": CONFIG["source_note"],
        "baseline_year": base,
        "latest_year": latest,
        "years": years,
        "home": h,
        "asean": a,
        "countries": countries,
        "notes": notes,
    }
    if origin_path:
        origin, origin_report = check_and_clean(read_pivot(origin_path))
        tm = top_markets(origin)
        insights["top_markets"] = tm
        chart_top_markets(tm)
        print("Origin file:", json.dumps(origin_report, indent=2, ensure_ascii=False))

    (OUT / "insights.json").write_text(
        json.dumps(insights, indent=2, ensure_ascii=False), encoding="utf-8"
    )
    print("\nKey results")
    print(f"  {h['name']}: {h['arrivals'][base]:,} visitors in {base}, "
          f"{h['percent_of_2019'][base + 1]:.1f}% of that in {base + 1}, "
          f"low of {h['trough_percent_of_2019']:.1f}% in {h['trough_year']}, "
          f"{h['latest_percent_of_2019']:.1f}% in {latest}.")
    print(f"  Recovery rank: {h['rank_by_recovery']} of {h['rank_of']}. "
          f"ASEAN total in {latest}: {a['percent_of_2019'][latest]:.1f}% of {base}.")
    print(f"  Wrote {OUT / 'insights.json'} and the charts in {OUT}/")


if __name__ == "__main__":
    if len(sys.argv) < 2:
        raise SystemExit("Usage: python outly_eda.py world.csv [by_origin.csv]")
    main(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else None)
