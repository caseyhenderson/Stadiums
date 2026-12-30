#!/usr/bin/env python3
"""Makes Stadiums/Resources/results.csv.zlib, the results behind "Was it this one?" in the visit form.

    git clone --depth 1 https://github.com/openfootball/england <folder>
    python3 scripts/make-results.py <folder>

The results are in the public domain (CC0). Only matches at a ground in stadiumData.json are kept. Each line is:
ground, date, kick-off in minutes, competition, league, home team, away team, home score, away score

Don't use openfootball's football.json files instead: in December 2026 they had about 190 wrong scores for 2025-26, and
July 2020 dates a year early. Before using newer results, compare a sample with another source.
"""
import datetime, json, re, sys, zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FILES = {
    "1-premierleague": ("league", "Premier League"), "2-championship": ("league", "EFL Championship"),
    "3-league1": ("league", "EFL League One"), "4-league2": ("league", "EFL League Two"),
    "facup": ("faCup", ""), "eflcup": ("leagueCup", ""),
}
MONTHS = "Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec".split()
DAYS = "Mon Tue Wed Thu Fri Sat Sun".split()

# Where clubs played while their current ground wasn't their home: club, first day, last day, ground (None if it isn't in the app).
AWAY_FROM_HOME = [
    ("AFC Wimbledon", "2010-01-01", "2020-08-31", None),       # Kingsmeadow
    ("AFC Wimbledon", "2020-09-01", "2020-11-02", 1067),       # Loftus Road
    ("Barnet", "2010-01-01", "2013-06-30", None),              # Underhill
    ("Brentford", "2010-01-01", "2020-08-31", None),           # Griffin Park
    ("Brighton & Hove Albion", "2010-01-01", "2011-06-30", None),  # Withdean Stadium
    ("Coventry City", "2013-07-01", "2014-09-04", 1099),       # Sixfields
    ("Coventry City", "2019-07-01", "2021-07-31", 1052),       # St Andrew's
    ("Coventry City", "2022-08-10", "2022-08-10", 1034),       # Pirelli Stadium
    ("Everton", "2010-01-01", "2025-07-31", None),             # Goodison Park
    ("Rotherham United", "2010-01-01", "2012-06-30", None),    # Don Valley Stadium
    ("Tottenham Hotspur", "2010-01-01", "2017-07-31", None),   # White Hart Lane
    ("Tottenham Hotspur", "2018-09-26", "2018-09-26", 1040),   # Stadium MK
    ("Tottenham Hotspur", "2017-08-01", "2019-04-02", 1002),   # Wembley
    ("West Ham United", "2010-01-01", "2016-07-31", None),     # Boleyn Ground
    ("York City", "2010-01-01", "2021-01-31", None),           # Bootham Crescent
]
WEMBLEY = 1002


def short(name):
    name = re.sub(r"\s+\(?(A\.?F\.?C\.?|F\.?C\.?)\)?$", "", name.strip())
    return {"Bournemouth": "AFC Bournemouth", "Wimbledon": "AFC Wimbledon"}.get(name, name)


def final_score(text):
    """After extra time, but without penalties. `text` is like "2-4 pen. 3-3 a.e.t. (3-3, 0-2)"."""
    if "pen" in text.split("(")[0]:
        text = text.split("pen", 1)[1]
    found = re.search(r"(\d+)-(\d+)", text)
    return found and (int(found[1]), int(found[2]))


def matches(file, season):
    day = kick_off = None
    part = ""
    for number, line in enumerate(file.read_text(encoding="utf-8").splitlines(), 1):
        line = line.strip()
        # Awarded and cancelled matches weren't played. Goalscorers have a minute, such as 88'.
        if not line or line[0] in "=#" or "[" in line or re.search(r"\d'", line):
            continue
        if line.startswith("▪"):
            part = line.strip("▪ ")
            continue
        found = re.match(r"(\w{3}) (\w{3})[ /](\d+)(?: (\d{4}))?$", line)
        if found and found[1] in DAYS:
            month = MONTHS.index(found[2]) + 1
            years = [int(found[4])] if found[4] else [season, season + 1]  # The weekday shows which.
            days = [datetime.date(year, month, int(found[3])) for year in years if (month, found[3]) != (2, "29") or year % 4 == 0]
            day = next((day for day in days if DAYS[day.weekday()] == found[1]), None)
            assert day, f"{file}:{number} isn't a {found[1]}"
            kick_off = None
            continue
        found = re.match(r"(\d{1,2}):(\d{2})\s+(.*)$", line)
        if found:
            kick_off, line = int(found[1]) * 60 + int(found[2]), found[3]
        found = re.match(r"(?P<home>.+?)\s+v\s+(?P<away>.+?)\s{2,}(?P<score>\d.*)$", line) or \
            re.match(r"(?P<home>.+?)\s{2,}(?P<score>\d+-\d+.*?)\s{2,}(?P<away>.+)$", line)
        if not found:
            assert " v " in line, f"{file}:{number} can't be read: {line}"
            continue
        yield part, day, kick_off, short(found["home"]), short(found["away"]), final_score(found["score"])


def main(source):
    stadiums = json.loads((ROOT / "Stadiums/Resources/stadiumData.json").read_text(encoding="utf-8"))["stadiums"]
    grounds = {short(s["club"]): s["id"] for s in stadiums if s["category"] != "International"}
    lines = {}
    for folder in sorted(Path(source).glob("20[1-9][0-9]-[0-9][0-9]")):
        season = int(folder.name[:4])
        for name, (competition, league) in FILES.items():
            file = folder / f"{name}.txt"
            if not file.exists():
                continue
            for part, day, kick_off, home, away, score in matches(file, season):
                kind, ground = competition, grounds.get(home)
                for club, first, last, other in AWAY_FROM_HOME:
                    if club == home and first <= day.isoformat() <= last:
                        ground = other
                        break
                stage = part.lower()
                if competition == "league" and ("final" in stage or "play" in stage):
                    kind = "playOff"
                if "final" in stage and "quarter" not in stage and ("semi" not in stage or kind == "faCup"):
                    ground = WEMBLEY
                if ground is None:
                    continue
                # Some of 2025-26 is an hour early: the lower leagues all season, and three clubs during summer time.
                is_summer = not datetime.date(2025, 10, 26) <= day < datetime.date(2026, 3, 29)
                if season == 2025 and kick_off is not None and (name in ("3-league1", "4-league2") or (
                        name == "1-premierleague" and is_summer and home in ("Everton", "Liverpool", "Sunderland"))):
                    kick_off += 60
                key = (ground, day.isoformat())
                assert key not in lines, f"Two matches at {key}"
                lines[key] = [ground, day, "" if kick_off is None else kick_off, kind, league, home, away, *score]
    text = "".join(",".join(map(str, lines[key])) + "\n" for key in sorted(lines))
    packer = zlib.compressobj(9, wbits=-15)  # The kind Foundation calls "zlib".
    data = packer.compress(text.encode()) + packer.flush()
    (ROOT / "Stadiums/Resources/results.csv.zlib").write_bytes(data)
    print(f"{len(lines)} matches at {len({key[0] for key in lines})} grounds, up to {max(key[1] for key in lines)}. {len(data) // 1000} KB.")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(sys.argv[1])
