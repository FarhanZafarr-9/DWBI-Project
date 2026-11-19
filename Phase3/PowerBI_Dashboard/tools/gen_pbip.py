"""Generate a Power BI Project (PBIP: TMDL model + PBIR report) for aviation_dw.

Usage: python gen_pbip.py <output_dir>
Reads column types from PostgreSQL via psql (PGPASSWORD must be set).
"""
import json, os, shutil, subprocess, sys, uuid, glob

OUT = sys.argv[1]
NAME = "Aviation"
PSQL = r"C:\Program Files\PostgreSQL\18\bin\psql.exe"
HOST, DB = "localhost", "aviation_dw"

# ---------------------------------------------------------------- tables
TABLES = {
    # name: (schema, columns or None for all, hidden cols, row filter M or None, table hidden)
    "fact_flight": ("project_dw", ["date_key", "sched_dep_time_key", "airline_key", "origin_airport_key",
                     "dest_airport_key", "route_key", "aircraft_key", "status_key", "dep_delay_min",
                     "arr_delay_min", "carrier_delay_min", "weather_delay_min", "nas_delay_min",
                     "security_delay_min", "late_aircraft_delay_min", "is_cancelled", "is_diverted"],
                    "keys", None, False),
    "fact_route_demand": ("project_dw", ["date_key", "airline_key", "route_key", "passengers", "seats",
                          "departures_performed"], "keys", None, False),
    "dim_date": ("project_dw", None, ["date_key"], "each [date_key] <> -1", False),
    "dim_time": ("project_dw", None, ["time_key"], None, False),
    "dim_airline": ("project_dw", None, ["airline_key"], None, False),
    "dim_airport": ("project_dw", ["airport_key", "iata_code", "airport_name", "city", "state", "region"],
                    ["airport_key"], None, False),
    "dim_route": ("project_dw", None, ["route_key"], None, False),
    "dim_flight_status": ("project_dw", None, ["status_key"], None, False),
    "dim_aircraft": ("project_dw", ["aircraft_key", "tail_number", "manufacturer", "model", "age_band"],
                     ["aircraft_key"], None, False),
}
VIEWS = ["vw_flight_monthly", "vw_delay_cause_share", "vw_delay_cause_season", "vw_weather_delay",
         "vw_route_demand_ranking", "vw_route_reliability", "vw_airport_delay", "vw_airport_demand",
         "vw_hourly_congestion_scaled"]
for v in VIEWS:
    TABLES[v] = ("project_reporting", None, [], None, False)

RELATIONSHIPS = [  # from (many) -> to (one), active
    ("fact_flight", "date_key", "dim_date", "date_key", True),
    ("fact_flight", "sched_dep_time_key", "dim_time", "time_key", True),
    ("fact_flight", "airline_key", "dim_airline", "airline_key", True),
    ("fact_flight", "origin_airport_key", "dim_airport", "airport_key", True),
    ("fact_flight", "dest_airport_key", "dim_airport", "airport_key", False),
    ("fact_flight", "route_key", "dim_route", "route_key", True),
    ("fact_flight", "aircraft_key", "dim_aircraft", "aircraft_key", True),
    ("fact_flight", "status_key", "dim_flight_status", "status_key", True),
    ("fact_route_demand", "date_key", "dim_date", "date_key", True),
    ("fact_route_demand", "airline_key", "dim_airline", "airline_key", True),
    ("fact_route_demand", "route_key", "dim_route", "route_key", True),
]

CALC_COLUMNS = {
    "dim_date": [("Year-Month", 'FORMAT ( dim_date[full_date], "yyyy-MM" )', "string", None)],
    "dim_route": [
        ("Route Flights", "CALCULATE ( COUNTROWS ( fact_flight ) )", "int64", "#,0"),
        ("Route Avg Dep Delay", "CALCULATE ( AVERAGE ( fact_flight[dep_delay_min] ) )", "double", "0.0"),
        ("Route Passengers", "CALCULATE ( SUM ( fact_route_demand[passengers] ) )", "int64", "#,0"),
        ("Route Passenger Rank",
         'IF ( dim_route[route_name] = "UNK-UNK" || ISBLANK ( dim_route[Route Passengers] ), BLANK (),\n'
         'RANKX ( FILTER ( dim_route, dim_route[route_name] <> "UNK-UNK" && NOT ISBLANK ( dim_route[Route Passengers] ) ),\n'
         'dim_route[Route Passengers], , DESC ) )', "int64", "0"),
        ("Route Delay Rank",
         'IF ( dim_route[Route Flights] < 500, BLANK (),\n'
         'RANKX ( FILTER ( dim_route, dim_route[Route Flights] >= 500 ), dim_route[Route Avg Dep Delay], , DESC ) )',
         "int64", "0"),
    ],
}

PCT, DEC1, INT = "0.0%", "0.0", "#,0"
MEASURES = {
    "fact_flight": [
        ("Total Flights", "COUNTROWS ( fact_flight )", INT),
        ("Est. Flights (x4)", "[Total Flights] * 4", INT),
        ("Cancelled Flights", "CALCULATE ( COUNTROWS ( fact_flight ), fact_flight[is_cancelled] = TRUE () )", INT),
        ("Cancel %", "DIVIDE ( [Cancelled Flights], [Total Flights] )", "0.00%"),
        ("Completed Flights", "CALCULATE ( COUNTROWS ( fact_flight ), fact_flight[is_cancelled] = FALSE (), fact_flight[is_diverted] = FALSE () )", INT),
        ("On-Time %", "DIVIDE ( CALCULATE ( [Completed Flights], fact_flight[arr_delay_min] < 15 ), [Completed Flights] )", PCT),
        ("Avg Departure Delay", "AVERAGE ( fact_flight[dep_delay_min] )", DEC1),
        ("Avg Arrival Delay", "AVERAGE ( fact_flight[arr_delay_min] )", DEC1),
        ("Avg Arrival Delay (by Destination)", "CALCULATE ( [Avg Arrival Delay], USERELATIONSHIP ( fact_flight[dest_airport_key], dim_airport[airport_key] ) )", DEC1),
        ("Carrier", "SUM ( fact_flight[carrier_delay_min] )", INT),
        ("Weather", "SUM ( fact_flight[weather_delay_min] )", INT),
        ("NAS", "SUM ( fact_flight[nas_delay_min] )", INT),
        ("Security", "SUM ( fact_flight[security_delay_min] )", INT),
        ("Late Aircraft", "SUM ( fact_flight[late_aircraft_delay_min] )", INT),
        ("Total Cause Minutes", "[Carrier] + [Weather] + [NAS] + [Security] + [Late Aircraft]", INT),
        ("Late Aircraft %", "DIVIDE ( [Late Aircraft], [Total Cause Minutes] )", PCT),
        ("Routes Served", "DISTINCTCOUNT ( fact_flight[route_key] )", INT),
        ("Airports Served", "DISTINCTCOUNT ( fact_flight[origin_airport_key] )", INT),
        ("Flights 2025 Jan-Aug", "CALCULATE ( [Total Flights], dim_date[year] = 2025, dim_date[month] <= 8 )", INT),
        ("Flights 2026 Jan-Aug", "CALCULATE ( [Total Flights], dim_date[year] = 2026, dim_date[month] <= 8 )", INT),
        ("Flights YoY % (Jan-Aug)", "DIVIDE ( [Flights 2026 Jan-Aug] - [Flights 2025 Jan-Aug], [Flights 2025 Jan-Aug] )", "+0.0%;-0.0%;0.0%"),
        ("Airline Rank", "IF ( ISBLANK ( [On-Time %] ), BLANK (), RANKX ( FILTER ( ALL ( dim_airline[airline_name] ), NOT ISBLANK ( [On-Time %] ) ), [On-Time %], , DESC ) )", "0"),
        ("Reliability Tier", 'VAR p = [On-Time %]\nRETURN\n    SWITCH ( TRUE (), ISBLANK ( p ), BLANK (), p >= 0.80, "High", p >= 0.75, "Medium", "Low" )', None),
        ("Hourly Avg Delay", "IF ( SELECTEDVALUE ( dim_time[hour_of_day], -1 ) = -1, BLANK (), [Avg Departure Delay] )", DEC1),
        ("Hourly Est. Flights", "IF ( SELECTEDVALUE ( dim_time[hour_of_day], -1 ) = -1, BLANK (), [Est. Flights (x4)] )", INT),
        ("Worst 10 Routes Avg Delay", "VAR rk = MAX ( dim_route[Route Delay Rank] )\nRETURN\n    IF ( NOT ISBLANK ( rk ) && rk <= 10, [Avg Departure Delay] )", DEC1),
        ("Top 50 Routes On-Time %", "VAR rk = MAX ( dim_route[Route Passenger Rank] )\nRETURN\n    IF ( NOT ISBLANK ( rk ) && rk <= 50, [On-Time %] )", PCT),
    ],
    "fact_route_demand": [
        ("Total Passengers", "SUM ( fact_route_demand[passengers] )", INT),
        ("Total Seats", "SUM ( fact_route_demand[seats] )", INT),
        ("Load Factor %", "DIVIDE ( [Total Passengers], [Total Seats] )", PCT),
        ("Top 10 Routes Passengers", "VAR rk = MAX ( dim_route[Route Passenger Rank] )\nRETURN\n    IF ( NOT ISBLANK ( rk ) && rk <= 10, [Total Passengers] )", INT),
        ("Top 5 Routes Passengers", "VAR rk = MAX ( dim_route[Route Passenger Rank] )\nRETURN\n    IF ( NOT ISBLANK ( rk ) && rk <= 5, [Total Passengers] )", INT),
        ("Top 50 Routes Passengers", "VAR rk = MAX ( dim_route[Route Passenger Rank] )\nRETURN\n    IF ( NOT ISBLANK ( rk ) && rk <= 50, [Total Passengers] )", INT),
        ("Top 50 Routes Load Factor %", "VAR rk = MAX ( dim_route[Route Passenger Rank] )\nRETURN\n    IF ( NOT ISBLANK ( rk ) && rk <= 50, [Load Factor %] )", PCT),
    ],
    "vw_weather_delay": [
        ("Weather Hours", "COUNTROWS ( vw_weather_delay )", INT),
        ("Weather Avg Dep Delay", "DIVIDE ( SUMX ( vw_weather_delay, vw_weather_delay[avg_dep_delay_min] * vw_weather_delay[flights] ), SUM ( vw_weather_delay[flights] ) )", DEC1),
        ("Avg Visibility (m)", "AVERAGE ( vw_weather_delay[visibility_m] )", INT),
    ],
}

# ---------------------------------------------------------------- helpers
def gid():
    return str(uuid.uuid4())

def q(name):  # TMDL object name quoting
    if all(c.isalnum() or c == "_" for c in name):
        return name
    return "'" + name.replace("'", "''") + "'"

def pg_columns():
    sql = ("select table_name, column_name, data_type from information_schema.columns "
           "where table_schema in ('project_dw','project_reporting') order by table_name, ordinal_position")
    out = subprocess.run([PSQL, "-U", "postgres", "-h", HOST, "-w", "-d", DB, "-tAF", "|", "-c", sql],
                         capture_output=True, text=True, check=True).stdout
    cols = {}
    for line in out.strip().splitlines():
        t, c, d = line.split("|")
        cols.setdefault(t, []).append((c, d))
    return cols

def map_type(pg):
    if pg in ("integer", "smallint", "bigint"):
        return "int64", "Int64.Type"
    if pg in ("numeric", "double precision", "real"):
        return "double", "type number"
    if pg == "boolean":
        return "boolean", "type logical"
    if pg == "date":
        return "dateTime", "type date"
    return "string", "type text"

def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)

def indent_expr(expr, tabs):
    return "\n".join("\t" * tabs + line for line in expr.split("\n"))

# ---------------------------------------------------------------- semantic model
def build_model(sm):
    pgcols = pg_columns()
    write(f"{sm}/definition.pbism", json.dumps({
        "$schema": "https://developer.microsoft.com/json-schemas/fabric/item/semanticModel/definitionProperties/1.0.0/schema.json",
        "version": "4.2", "settings": {}}, indent=2))
    write(f"{sm}/.platform", json.dumps({
        "$schema": "https://developer.microsoft.com/json-schemas/fabric/gitIntegration/platformProperties/2.0.0/schema.json",
        "metadata": {"type": "SemanticModel", "displayName": NAME},
        "config": {"version": "2.0", "logicalId": gid()}}, indent=2))
    write(f"{sm}/definition/database.tmdl", "database\n\tcompatibilityLevel: 1600\n")
    model = ["model Model", "\tculture: en-US", "\tdefaultPowerBIDataSourceVersion: powerBI_V3",
             "\tsourceQueryCulture: en-US", "\tdataAccessOptions", "\t\tlegacyRedirects", "\t\treturnErrorValuesAsNull", "",
             "annotation PBI_QueryOrder = " + json.dumps(list(TABLES)), ""]
    model += [f"ref table {q(t)}" for t in TABLES]
    write(f"{sm}/definition/model.tmdl", "\n".join(model) + "\n")

    for t, (schema, want, hidden, rowfilter, _) in TABLES.items():
        allcols = pgcols[t]
        cols = [(c, d) for c, d in allcols if want is None or c in want]
        hidden_cols = [c for c, _ in cols if c.endswith("_key")] if hidden == "keys" else hidden
        L = [f"table {q(t)}", f"\tlineageTag: {gid()}"]
        if t == "dim_date":
            L.append("\tdataCategory: Time")
        L.append("")
        for name, expr, fmt in MEASURES.get(t, []):
            if "\n" in expr:
                L.append(f"\tmeasure {q(name)} =")
                L.append(indent_expr(expr, 3))
            else:
                L.append(f"\tmeasure {q(name)} = {expr}")
            if fmt:
                L.append(f"\t\tformatString: {fmt}")
            L.append(f"\t\tlineageTag: {gid()}")
            L.append("")
        for c, d in cols:
            dt, _ = map_type(d)
            L.append(f"\tcolumn {q(c)}")
            L.append(f"\t\tdataType: {dt}")
            if c in hidden_cols:
                L.append("\t\tisHidden")
            if t == "dim_date" and c == "full_date":
                L.append("\t\tisKey")
            if dt == "dateTime":
                L.append("\t\tformatString: Short Date")
            elif dt == "int64" and not c.endswith("_key") and c not in ("year", "month", "hour_of_day", "quarter", "week_of_year", "year_built"):
                L.append("\t\tformatString: #,0")
            L.append(f"\t\tlineageTag: {gid()}")
            numeric_measure = dt in ("int64", "double") and not c.endswith("_key") and c not in (
                "year", "month", "hour_of_day", "quarter", "week_of_year", "year_built", "scale_factor")
            L.append(f"\t\tsummarizeBy: {'sum' if numeric_measure else 'none'}")
            L.append(f"\t\tsourceColumn: {c}")
            if t == "dim_date" and c == "month_name":
                L.append("\t\tsortByColumn: month")
            if dt == "dateTime":
                L.append("")
                L.append("\t\tannotation UnderlyingDateTimeDataType = Date")
            L.append("")
        for name, expr, dt, fmt in CALC_COLUMNS.get(t, []):
            if "\n" in expr:
                L.append(f"\tcolumn {q(name)} =")
                L.append(indent_expr(expr, 3))
            else:
                L.append(f"\tcolumn {q(name)} = {expr}")
            L.append(f"\t\tdataType: {dt}")
            if fmt:
                L.append(f"\t\tformatString: {fmt}")
            L.append(f"\t\tlineageTag: {gid()}")
            L.append("\t\tsummarizeBy: none")
            L.append("")
        # partition
        col_list = ", ".join(f'"{c}"' for c, _ in cols)
        types = ", ".join(f'{{"{c}", {map_type(d)[1]}}}' for c, d in cols)
        m = [
            "let",
            f'    Source = PostgreSQL.Database("{HOST}", "{DB}"),',
            f'    Data = Source{{[Schema="{schema}",Item="{t}"]}}[Data],',
            f"    Kept = Table.SelectColumns(Data, {{{col_list}}}),",
            f"    Typed = Table.TransformColumnTypes(Kept, {{{types}}}),",
        ]
        if rowfilter:
            m.append(f"    Filtered = Table.SelectRows(Typed, {rowfilter})")
            m += ["in", "    Filtered"]
        else:
            m[-1] = m[-1].rstrip(",")
            m += ["in", "    Typed"]
        L.append(f"\tpartition {q(t)} = m")
        L.append("\t\tmode: import")
        L.append("\t\tsource =")
        L.append(indent_expr("\n".join(m), 4))
        L.append("")
        L.append("\tannotation PBI_ResultType = Table")
        write(f"{sm}/definition/tables/{t}.tmdl", "\n".join(L) + "\n")

    R = []
    for ft, fc, tt, tc, active in RELATIONSHIPS:
        R.append(f"relationship {gid()}")
        if not active:
            R.append("\tisActive: false")
        R.append(f"\tfromColumn: {q(ft)}.{q(fc)}")
        R.append(f"\ttoColumn: {q(tt)}.{q(tc)}")
        R.append("")
    write(f"{sm}/definition/relationships.tmdl", "\n".join(R))

# ---------------------------------------------------------------- report
def lit(v):
    return {"expr": {"Literal": {"Value": v}}}

def field(entity, prop, measure):
    kind = "Measure" if measure else "Column"
    return {kind: {"Expression": {"SourceRef": {"Entity": entity}}, "Property": prop}}

def proj(spec):
    entity, prop, measure = spec
    return {"field": field(entity, prop, measure), "queryRef": f"{entity}.{prop}", "nativeQueryRef": prop}

def M(e, p):
    return (e, p, True)

def C(e, p):
    return (e, p, False)

class Page:
    def __init__(self, name, display):
        self.name, self.display, self.visuals = name, display, []

    def add(self, vtype, x, y, w, h, roles=None, title=None, sort=None, objects=None):
        v = {"visualType": vtype}
        if roles:
            v["query"] = {"queryState": {r: {"projections": [proj(s) for s in specs]} for r, specs in roles.items()}}
            if sort:
                spec, direction = sort
                v["query"]["sortDefinition"] = {"sort": [{"field": field(*spec), "direction": direction}],
                                                "isDefaultSort": True}
        if vtype == "card" and not objects:
            objects = {"labels": [{"properties": {"labelDisplayUnits": lit("1D"), "fontSize": lit("22D")}}],
                       "categoryLabels": [{"properties": {"show": lit("false")}}]}
        if vtype == "scatterChart" and not objects:
            objects = {"bubbles": [{"properties": {"bubbleSize": lit("-15L")}}]}
        if objects:
            v["objects"] = objects
        if title:
            v["visualContainerObjects"] = {"title": [{"properties": {"show": lit("true"), "text": lit(f"'{title}'")}}]}
        v["drillFilterOtherVisuals"] = True
        self.visuals.append({"x": x, "y": y, "w": w, "h": h, "visual": v})

    def text(self, x, y, w, h, paragraphs):
        """paragraphs: list of (text, size_pt, bold, color or None)"""
        paras = []
        for txt, size, bold, color in paragraphs:
            style = {"fontSize": f"{size}pt"}
            if bold:
                style["fontWeight"] = "bold"
            if color:
                style["color"] = color
            paras.append({"textRuns": [{"value": txt, "textStyle": style}]})
        self.add("textbox", x, y, w, h, objects={"general": [{"properties": {"paragraphs": paras}}]})

    def slicer(self, x, y, w, h, spec, title):
        self.add("slicer", x, y, w, h, roles={"Values": [spec]}, title=title,
                 objects={"data": [{"properties": {"mode": lit("'Dropdown'")}}],
                          "header": [{"properties": {"show": lit("false")}}]})

def build_pages():
    FF, RD, DD, DA, DR, DT, DAP, WX = ("fact_flight", "fact_route_demand", "dim_date", "dim_airline",
                                         "dim_route", "dim_time", "dim_airport", "vw_weather_delay")
    navy = "#1F3A5F"
    sample_note = ("Flights are a deterministic 25% sample (raw_id % 4 = 0) of 11.7 M BTS flights. "
                   "Passengers are the full T-100 fact. 2026 data ends in August, so YoY compares Jan-Aug only.")

    # ---- Page 1
    p1 = Page("p1executive", "1 Executive Overview")
    p1.text(20, 4, 1240, 44, [("Executive Overview - Aviation Reliability & Performance", 20, True, navy)])
    p1.slicer(20, 52, 200, 58, C(DD, "year"), "Year")
    p1.slicer(230, 52, 260, 58, C(DA, "airline_name"), "Airline")
    p1.slicer(500, 52, 200, 58, C(DAP, "state"), "Origin State")
    p1.slicer(710, 52, 200, 58, C(DD, "season"), "Season")
    cards = [M(FF, "Total Flights"), M(RD, "Total Passengers"), M(FF, "On-Time %"), M(FF, "Cancel %"),
             M(FF, "Avg Departure Delay"), M(FF, "Flights YoY % (Jan-Aug)")]
    titles = ["Flights (25% sample)", "Passengers (T-100)", "On-Time % (arr < 15 min)", "Cancel %",
              "Avg Departure Delay (min)", "Flights YoY % (Jan-Aug)"]
    for i, (spec, t) in enumerate(zip(cards, titles)):
        p1.add("card", 20 + i * 210, 116, 200, 96, roles={"Values": [spec]}, title=t)
    p1.add("lineClusteredColumnComboChart", 20, 220, 820, 245,
           roles={"Category": [C(DD, "Year-Month")], "Y": [M(FF, "Total Flights")], "Y2": [M(FF, "On-Time %")]},
           title="Monthly Flights and On-Time %", sort=(C(DD, "Year-Month"), "Ascending"))
    p1.add("clusteredBarChart", 850, 220, 410, 450,
           roles={"Category": [C(DA, "airline_name")], "Y": [M(FF, "On-Time %")]},
           title="On-Time % by Airline", sort=(M(FF, "On-Time %"), "Descending"))
    p1.add("clusteredColumnChart", 20, 472, 405, 198,
           roles={"Category": [C(DD, "Year-Month")], "Y": [M(FF, "Cancelled Flights")]},
           title="Cancelled Flights by Month", sort=(C(DD, "Year-Month"), "Ascending"))
    p1.add("clusteredBarChart", 435, 472, 405, 198,
           roles={"Category": [C(DD, "season")], "Y": [M(FF, "Avg Departure Delay")]},
           title="Avg Departure Delay by Season (min)", sort=(M(FF, "Avg Departure Delay"), "Descending"))
    p1.text(20, 676, 1240, 40, [(sample_note, 9, False, "#555555")])

    # ---- Page 2
    p2 = Page("p2detailed", "2 Detailed Analysis")
    p2.text(20, 4, 1240, 44, [("Detailed Analysis - What drives delay, and where", 20, True, navy)])
    cx = [20, 437, 854]
    p2.add("hundredPercentStackedColumnChart", cx[0], 52, 406, 300,
           roles={"Category": [C(DD, "season")],
                  "Y": [M(FF, "Late Aircraft"), M(FF, "Carrier"), M(FF, "NAS"), M(FF, "Weather"), M(FF, "Security")]},
           title="Delay Cause Mix by Season (share of minutes)")
    p2.add("scatterChart", cx[1], 52, 406, 300,
           roles={"Category": [C(WX, "iata_code")], "Series": [C(WX, "condition")],
                  "X": [M(WX, "Avg Visibility (m)")], "Y": [M(WX, "Weather Avg Dep Delay")]},
           title="Weather: Visibility vs Departure Delay (2025)")
    p2.add("lineClusteredColumnComboChart", cx[2], 52, 406, 300,
           roles={"Category": [C(DT, "hour_of_day")], "Y": [M(FF, "Hourly Est. Flights")],
                  "Y2": [M(FF, "Hourly Avg Delay")]},
           title="Delay by Hour of Day (flights scaled x4)", sort=(C(DT, "hour_of_day"), "Ascending"))
    p2.add("clusteredBarChart", cx[0], 362, 406, 308,
           roles={"Category": [C(DR, "route_name")], "Y": [M(RD, "Top 10 Routes Passengers")],
                  "Tooltips": [M(RD, "Load Factor %")]},
           title="Top 10 Routes by Passengers", sort=(M(RD, "Top 10 Routes Passengers"), "Descending"))
    p2.add("clusteredBarChart", cx[1], 362, 406, 308,
           roles={"Category": [C(DR, "route_name")], "Y": [M(FF, "Worst 10 Routes Avg Delay")]},
           title="10 Least Reliable Routes (avg dep delay, 500+ flights)",
           sort=(M(FF, "Worst 10 Routes Avg Delay"), "Descending"))
    p2.add("tableEx", cx[2], 362, 406, 308,
           roles={"Values": [C(DA, "airline_name"), M(FF, "Total Flights"), M(FF, "On-Time %"), M(FF, "Cancel %"),
                             M(FF, "Airline Rank"), M(FF, "Reliability Tier")]},
           title="Airline Reliability Tiers (High >= 80%, Medium 75-80%, Low < 75%)",
           sort=(M(FF, "Airline Rank"), "Ascending"))
    p2.text(20, 676, 1240, 40, [("Weather is 2025 only (Jan 1 - Aug 27), no YoY. Hourly flights are the 25% sample "
                                 "scaled x4. Route reliability ranks routes with at least 500 sampled flights.",
                                 9, False, "#555555")])

    # ---- Page 3
    p3 = Page("p3decision", "3 Decision Page")
    p3.text(20, 4, 1240, 44, [("Decision Page - Where to act first", 20, True, navy)])
    p3.text(20, 52, 600, 135, [
        ("Recommendation", 11, True, "#C0392B"),
        ("Protect ATL-MCO / MCO-ATL evening rotations", 18, True, navy),
        ("~2.28 M passengers per direction at 84-85% load factor, with summer route-months "
         "falling to 41.5-60.9% on-time.", 10, False, "#333333"),
    ])
    p3.add("card", 630, 52, 200, 135, roles={"Values": [M(FF, "Late Aircraft %")]},
           title="Late aircraft share of delay minutes")
    p3.add("card", 840, 52, 200, 135, roles={"Values": [M(FF, "On-Time %")]}, title="On-Time %")
    p3.add("card", 1050, 52, 210, 135, roles={"Values": [M(RD, "Load Factor %")]}, title="Load Factor %")
    p3.add("scatterChart", 20, 195, 820, 475,
           roles={"Category": [C(DR, "route_name")], "X": [M(RD, "Top 50 Routes Passengers")],
                  "Y": [M(FF, "Top 50 Routes On-Time %")], "Size": [M(RD, "Top 50 Routes Load Factor %")]},
           title="Top 50 Routes: Passengers vs On-Time % (size = load factor)")
    p3.add("clusteredBarChart", 850, 195, 410, 225,
           roles={"Category": [C(DR, "route_name")], "Y": [M(RD, "Top 5 Routes Passengers")],
                  "Tooltips": [M(FF, "On-Time %"), M(RD, "Load Factor %")]},
           title="Top 5 Routes by Passengers", sort=(M(RD, "Top 5 Routes Passengers"), "Descending"))
    p3.text(850, 428, 410, 242, [
        ("Actions", 12, True, navy),
        ("1. Target ATL-MCO / MCO-ATL first: highest passengers, weak summer on-time.", 10, False, None),
        ("2. Protect the evening bank: delay climbs from ~4-6 min at 06-08h to ~23-24 min at 18-20h. "
         "Add turn buffer to cut late-aircraft delay (37-41% of minutes).", 10, False, None),
        ("3. Plan for weather days: precipitation hours average 27.9 min delay vs 13.7 min in clear "
         "conditions. Pre-position staff and gates on forecast rain days.", 10, False, None),
    ])
    p3.text(20, 676, 1240, 40, [("Top-right of the scatter is high demand; low on that chart means low reliability. "
                                 "Act where demand is high and on-time % is low. UNK-UNK route excluded.",
                                 9, False, "#555555")])
    return [p1, p2, p3]

def build_report(rp, bin_dir):
    write(f"{rp}/definition.pbir", json.dumps({
        "$schema": "https://developer.microsoft.com/json-schemas/fabric/item/report/definitionProperties/2.0.0/schema.json",
        "version": "4.0", "datasetReference": {"byPath": {"path": f"../{NAME}.SemanticModel"}}}, indent=2))
    write(f"{rp}/.platform", json.dumps({
        "$schema": "https://developer.microsoft.com/json-schemas/fabric/gitIntegration/platformProperties/2.0.0/schema.json",
        "metadata": {"type": "Report", "displayName": NAME},
        "config": {"version": "2.0", "logicalId": gid()}}, indent=2))
    theme = "CY24SU10"
    src = os.path.join(bin_dir, "WebView2Resources", "minerva", "sharedresources", "BaseThemes", theme + ".json")
    dst = f"{rp}/StaticResources/SharedResources/BaseThemes/{theme}.json"
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    shutil.copyfile(src, dst)
    d = f"{rp}/definition"
    write(f"{d}/version.json", json.dumps({
        "$schema": "https://developer.microsoft.com/json-schemas/fabric/item/report/definition/versionMetadata/1.0.0/schema.json",
        "version": "2.0.0"}, indent=2))
    write(f"{d}/report.json", json.dumps({
        "$schema": "https://developer.microsoft.com/json-schemas/fabric/item/report/definition/report/1.0.0/schema.json",
        "themeCollection": {"baseTheme": {"name": theme, "reportVersionAtImport": "5.59", "type": "SharedResources"}},
        "layoutOptimization": "None",
        "resourcePackages": [{"name": "SharedResources", "type": "SharedResources",
                              "items": [{"name": theme, "path": f"BaseThemes/{theme}.json", "type": "BaseTheme"}]}],
        "settings": {"useStylableVisualContainerHeader": True, "defaultDrillFilterOtherVisuals": True,
                     "allowChangeFilterTypes": True, "useEnhancedTooltips": True}}, indent=2))
    pages = build_pages()
    write(f"{d}/pages/pages.json", json.dumps({
        "$schema": "https://developer.microsoft.com/json-schemas/fabric/item/report/definition/pagesMetadata/1.0.0/schema.json",
        "pageOrder": [p.name for p in pages], "activePageName": pages[0].name}, indent=2))
    for p in pages:
        write(f"{d}/pages/{p.name}/page.json", json.dumps({
            "$schema": "https://developer.microsoft.com/json-schemas/fabric/item/report/definition/page/1.0.0/schema.json",
            "name": p.name, "displayName": p.display, "displayOption": "FitToPage",
            "height": 720, "width": 1280}, indent=2))
        for i, v in enumerate(p.visuals):
            vname = uuid.uuid4().hex[:20]
            write(f"{d}/pages/{p.name}/visuals/{vname}/visual.json", json.dumps({
                "$schema": "https://developer.microsoft.com/json-schemas/fabric/item/report/definition/visualContainer/1.0.0/schema.json",
                "name": vname,
                "position": {"x": v["x"], "y": v["y"], "z": i * 1000, "width": v["w"], "height": v["h"], "tabOrder": i * 1000},
                "visual": v["visual"]}, indent=2))

def main():
    bin_dir = sys.argv[2]
    report_only = "--report-only" in sys.argv
    if report_only:
        shutil.rmtree(f"{OUT}/{NAME}.Report", ignore_errors=True)
    else:
        if os.path.exists(OUT):
            shutil.rmtree(OUT)
        os.makedirs(OUT)
        build_model(f"{OUT}/{NAME}.SemanticModel")
    build_report(f"{OUT}/{NAME}.Report", bin_dir)
    write(f"{OUT}/{NAME}.pbip", json.dumps({
        "$schema": "https://developer.microsoft.com/json-schemas/fabric/pbip/pbipProperties/1.0.0/schema.json",
        "version": "1.0", "artifacts": [{"report": {"path": f"{NAME}.Report"}}],
        "settings": {"enableAutoRecovery": True}}, indent=2))
    write(f"{OUT}/.gitignore", "**/.pbi/localSettings.json\n**/.pbi/cache.abf\n")
    print("Generated", OUT)

if __name__ == "__main__":
    main()
