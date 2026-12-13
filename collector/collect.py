"""Collects doctor OPD timings published on hospital websites and writes
data/doctors.json for the app.

Hospitals: Ruby Hall Clinic, Jehangir Hospital (one page each) and
Sancheti Hospital (one page per doctor, about 50).

Rules this collector follows:
  - Only sites whose robots.txt allows our user agent on the page we read.
  - As few pages as possible, with a 2-second pause between requests.
  - Every doctor keeps a link to the hospital page it came from.

Run:  python collector/collect.py            (live)
      python collector/collect.py --html FILE (parse a saved Ruby Hall page)
"""
from __future__ import annotations

import argparse
import datetime as dt
import json
import re
import sys
import time
import urllib.robotparser
from pathlib import Path

import requests
from bs4 import BeautifulSoup

USER_AGENT = "Mozilla/5.0 (compatible; DoctorsCalendarBot/0.1; +https://github.com/kishorbharat231/doctors-calender)"
OUT = Path(__file__).resolve().parent.parent / "data" / "doctors.json"

DAY_INDEX = {"mon": 1, "tue": 2, "wed": 3, "thu": 4, "fri": 5, "sat": 6, "sun": 7}


# ---------------------------------------------------------------- helpers

_robots: dict[str, "urllib.robotparser.RobotFileParser | None"] = {}


def allowed(url: str) -> bool:
    root = re.match(r"https?://[^/]+", url).group(0)
    if root in _robots:
        rp = _robots[root]
        return True if rp is None else rp.can_fetch(USER_AGENT, url)
    rp = urllib.robotparser.RobotFileParser()
    try:
        r = requests.get(root + "/robots.txt", headers={"User-Agent": USER_AGENT}, timeout=30)
        if r.status_code == 404:  # no robots.txt = allowed
            _robots[root] = None
            return True
        if r.status_code >= 400:
            return False
        rp.parse(r.text.splitlines())
    except requests.RequestException:
        return False
    _robots[root] = rp
    return rp.can_fetch(USER_AGENT, url)


def fetch(url: str) -> str:
    if not allowed(url):
        raise PermissionError(f"robots.txt does not allow {url}")
    time.sleep(2)
    r = requests.get(url, headers={"User-Agent": USER_AGENT}, timeout=60)
    r.raise_for_status()
    # Servers often omit the charset; decode as UTF-8 so "·" and "–" survive.
    return r.content.decode("utf-8", errors="replace")


def to_24h(t: str) -> str | None:
    """'9 am' / '11:30 am' / '12 pm' -> '09:00' / '11:30' / '12:00'."""
    m = re.match(r"\s*(\d{1,2})(?:[:.](\d{2}))?\s*(am|pm)\s*$", t.replace("a.m.", "am").replace("p.m.", "pm"), re.I)
    if not m:
        return None
    h, mins, ap = int(m.group(1)), int(m.group(2) or 0), m.group(3).lower()
    if h > 12 or mins > 59:
        return None
    if ap == "pm" and h != 12:
        h += 12
    if ap == "am" and h == 12:
        h = 0
    return f"{h:02d}:{mins:02d}"


def parse_days(text: str) -> list[int]:
    """'mon, tue, thu' / 'mon – fri' / 'mon - sat, sun' -> [1,2,4] etc."""
    days: set[int] = set()
    for part in re.split(r"[,&/|]| and ", text.lower()):
        part = part.strip()
        if not part:
            continue
        rng = re.match(r"([a-z]{3})[a-z]*\s*(?:–|-|to)\s*([a-z]{3})[a-z]*$", part)
        if rng and rng.group(1) in DAY_INDEX and rng.group(2) in DAY_INDEX:
            a, b = DAY_INDEX[rng.group(1)], DAY_INDEX[rng.group(2)]
            days.update(range(a, b + 1) if a <= b else list(range(a, 8)) + list(range(1, b + 1)))
            continue
        key = part[:3]
        if key in DAY_INDEX:
            days.add(DAY_INDEX[key])
    return sorted(days)


SESSION_RE = re.compile(
    r"(?P<days>[a-z][a-z ,–\-&/]*?)\s*·\s*"
    r"(?P<start>\d{1,2}(?::\d{2})?\s*(?:am|pm))\s*(?:–|-|to)\s*"
    r"(?P<end>\d{1,2}(?::\d{2})?\s*(?:am|pm))",
    re.I,
)


def parse_schedule(text: str) -> list[tuple[int, str, str]]:
    """'mon, tue · 10 am – 5 pm, wed · 10 am – 1 pm' -> [(1,'10:00','17:00'), ...]"""
    out: list[tuple[int, str, str]] = []
    for m in SESSION_RE.finditer(text):
        start, end = to_24h(m.group("start")), to_24h(m.group("end"))
        if not start or not end:
            continue
        for d in parse_days(m.group("days").strip(" ,")):
            if (d, start, end) not in out:
                out.append((d, start, end))
    return out


def slug(text: str) -> str:
    return re.sub(r"[^a-z0-9]+", "-", text.lower()).strip("-")


# ---------------------------------------------------------------- Ruby Hall

RUBY_URL = "https://www.rubyhall.com/"
RUBY_BRANCHES = {
    # area shown in the app for each Ruby Hall branch name
    "sassoon road": "Sassoon Road",
    "hinjawadi": "Hinjawadi",
    "wanowrie": "Wanowrie",
}


def parse_ruby_hall(html: str, checked_at: str) -> dict:
    soup = BeautifulSoup(html, "lxml")
    doctors, clinics, schedules = {}, {}, []
    for art in soup.select("article.doctor-mini-card[data-slug]"):
        doc_slug = art["data-slug"].strip()
        if not doc_slug or f"ruby-{doc_slug}" in doctors:
            continue
        name_el = art.find("h3")
        name = name_el.get_text(" ", strip=True) if name_el else ""
        if not name:
            continue
        spec_el = art.find("p")
        specialty = spec_el.get_text(" ", strip=True) if spec_el else ""
        specialty = specialty or (art.get("data-speciality-labels") or "").title() or "General"

        meta = [s.get_text(" ", strip=True) for s in art.select(".doctor-mini-card__meta-text")]
        branch_text = (meta[0] if meta else art.get("data-location", "")).strip()
        branches = [b for b in RUBY_BRANCHES if b in branch_text.lower()] or [
            b for b in RUBY_BRANCHES if b in (art.get("data-location") or "").lower()
        ]
        # The card does not say which session belongs to which branch when a
        # doctor sits at more than one, so those doctors are listed under
        # the first branch with a note, until profile pages are parsed.
        branch = branches[0] if branches else "sassoon road"
        clinic_id = f"ruby-{slug(branch)}"
        clinics[clinic_id] = {
            "id": clinic_id,
            "name": f"Ruby Hall Clinic, {branch.title()}" + (" (+ other branches)" if len(set(branches)) > 1 else ""),
            "area": RUBY_BRANCHES[branch],
            "address": f"Ruby Hall Clinic, {branch.title()}, Pune",
            "phone": "",
        }

        raw = (art.get("data-schedule") or " ".join(meta[1:])).strip()
        sessions = parse_schedule(raw)
        if not sessions and raw:
            # Days published without times (e.g. "mon – sat", "by appointment").
            sessions = [(d, "", "") for d in parse_days(re.sub(r"by appointment", ",", raw, flags=re.I).replace(" mon", ", mon"))]
        if not sessions:
            continue  # nothing published for this doctor

        doc_id = f"ruby-{doc_slug}"
        doctors[doc_id] = {
            "id": doc_id,
            "name": name,
            "specialty": specialty,
            "qualifications": "",
            "sourceName": "Ruby Hall Clinic",
            "sourceUrl": f"https://www.rubyhall.com/doctors_listing/{doc_slug}/",
        }
        for day, start, end in sessions:
            schedules.append({
                "doctorId": doc_id, "clinicId": clinic_id, "weekday": day,
                "start": start, "end": end, "lastVerified": checked_at,
            })
    used = {s["clinicId"] for s in schedules}
    return {
        "doctors": list(doctors.values()),
        "clinics": [c for c in clinics.values() if c["id"] in used],
        "schedules": schedules,
    }


# ---------------------------------------------------------------- shared

TIME_RANGE_RE = re.compile(
    r"(\d{1,2}(?:[:.]\d{2})?\s*(?:am|pm))\s*(?:to|–|-)\s*(\d{1,2}(?:[:.]\d{2})?\s*(?:am|pm))", re.I)


def time_ranges(text: str) -> list[tuple[str, str]]:
    """All 'start to end' ranges in text, as 24h strings. '12:00am to 2:00pm'
    is read as noon to 2 pm (a common typo on hospital sites)."""
    out = []
    for a, b in TIME_RANGE_RE.findall(text):
        start, end = to_24h(a), to_24h(b)
        if not start or not end:
            continue
        if start.startswith("00:") and end >= "12:00":
            start = "12:" + start[3:]
        if start < end:
            out.append((start, end))
    return out


def sessions_from_days_times(days_text: str, times_text: str) -> list[tuple[int, str, str]]:
    """Pairs OPD days with OPD times as published:
       'Mon | Wed – Tue | Thu' + '2 pm to 4 pm – 5 pm to 7 pm' -> groups paired;
       'Mon | Wed' + '9am to 11am | 1pm to 3pm' -> per day when counts match;
       one time for several days -> same time each day;
       anything else -> days only, time not published."""
    clean_t = re.sub(r"view more|on call", " ", times_text, flags=re.I)
    day_groups = [g for g in re.split(r"\s–\s|\s—\s", days_text) if g.strip(" -")]
    time_groups = [g for g in re.split(r"\s–\s|\s—\s", clean_t) if g.strip(" -")]
    if len(day_groups) != len(time_groups):
        day_groups, time_groups = [" | ".join(day_groups)], [" | ".join(time_groups)]
    out: list[tuple[int, str, str]] = []
    for dg, tg in zip(day_groups, time_groups):
        days = parse_days(dg)
        ranges = time_ranges(tg)
        if not days:
            continue
        if len(ranges) == 1:
            pairs = [(d, *ranges[0]) for d in days]
        elif len(ranges) > 1 and len(ranges) == len(days):
            pairs = [(d, *r) for d, r in zip(days, ranges)]
        else:
            pairs = [(d, "", "") for d in days]
        for x in pairs:
            if x not in out:
                out.append(x)
    return out


def add_doctor(acc: dict, doc: dict, clinic: dict, sessions, checked_at: str) -> None:
    """Adds or merges one doctor into acc = {'doctors','clinics','schedules'}."""
    if not sessions:
        return
    acc["clinics"][clinic["id"]] = clinic
    if doc["id"] not in acc["doctors"]:
        acc["doctors"][doc["id"]] = doc
    have = {(s["weekday"], s["start"], s["end"]) for s in acc["schedules"] if s["doctorId"] == doc["id"]}
    for day, start, end in sessions:
        if (day, start, end) in have:
            continue
        acc["schedules"].append({"doctorId": doc["id"], "clinicId": clinic["id"], "weekday": day,
                                 "start": start, "end": end, "lastVerified": checked_at})


def finish(acc: dict) -> dict:
    return {"doctors": list(acc["doctors"].values()), "clinics": list(acc["clinics"].values()),
            "schedules": acc["schedules"]}


# ---------------------------------------------------------------- Jehangir

JEHANGIR_URL = "https://www.jehangirhospital.com/find-a-doctor/"


def parse_jehangir(html: str, checked_at: str) -> dict:
    """The page shows each doctor twice (a card and a pop-up) with slightly
    different labels: 'Speciality :' / 'Speciality:', 'OPD Timings:' /
    'OPD Time:'. Both are read and merged."""
    lines = BeautifulSoup(html, "lxml").get_text("\n", strip=True).split("\n")
    acc = {"doctors": {}, "clinics": {}, "schedules": []}
    clinic = {"id": "jehangir-sassoon-road", "name": "Jehangir Hospital, Sassoon Road", "area": "Sassoon Road",
              "address": "32, Sassoon Road, Pune 411001", "phone": ""}
    stop = ("Dr", "Qualification", "Speciality", "Address", "View More", "OPD Days")
    for i, line in enumerate(lines):
        if line != "OPD Days:":
            continue
        name = specialty = ""
        for k in range(i - 1, max(0, i - 6), -1):
            if lines[k].startswith("Speciality") and k + 1 < i:
                specialty = lines[k + 1]
            if lines[k].startswith("Dr"):
                name = lines[k]
                break
        if not name:
            continue
        j, days = i + 1, []
        while j < len(lines) and not lines[j].startswith("OPD Tim") and not lines[j].startswith(stop):
            days.append(lines[j].lstrip("- "))
            j += 1
        times = []
        if j < len(lines) and lines[j].startswith("OPD Tim"):
            j += 1
            while j < len(lines) and not lines[j].startswith(stop):
                times.append(lines[j].lstrip("- "))
                j += 1
        quals = lines[j + 1] if j + 1 < len(lines) and lines[j].startswith("Qualification") else ""
        sessions = sessions_from_days_times(" ".join(days), " ".join(times))
        doc_id = f"jehangir-{slug(name)}"
        doc = {"id": doc_id, "name": name, "specialty": specialty or "General",
               "qualifications": quals, "sourceName": "Jehangir Hospital", "sourceUrl": JEHANGIR_URL}
        add_doctor(acc, doc, clinic, sessions, checked_at)
        known = acc["doctors"].get(doc_id)
        if known:  # fill gaps from the second copy
            if known["specialty"] == "General" and specialty:
                known["specialty"] = specialty
            if not known["qualifications"] and quals:
                known["qualifications"] = quals
    return finish(acc)


# ---------------------------------------------------------------- Sancheti

SANCHETI_LIST = "https://sanchetihospital.org/doctors/"


def parse_sancheti_profile(html: str) -> tuple[str, str, list[tuple[int, str, str]]]:
    soup = BeautifulSoup(html, "lxml")
    h1 = soup.find("h1")
    name = h1.get_text(" ", strip=True) if h1 else ""
    text = soup.get_text("\n", strip=True)
    m = re.search(r"Field of experience\s*:\s*([^\n]+)", text)
    specialty = m.group(1).strip() if m else ""
    if not specialty and soup.title and "–" in (soup.title.string or ""):
        specialty = soup.title.string.split("–", 1)[1].replace(" in Pune", "").strip()
    sessions: list[tuple[int, str, str]] = []
    i = text.find("OPD Timings")
    if i >= 0:
        block = text[i:].split("\n")[1:40]
        k = 0
        while k + 1 < len(block):
            day_line, time_line = block[k], block[k + 1]
            days = parse_days(re.sub(r"\(.*?\)", "", day_line))
            if not days or "casualty" in day_line.lower():
                if not days and k > 0:
                    break  # end of the timings block
                k += 2
                continue
            for start, end in time_ranges(time_line) or []:
                for d in days:
                    if (d, start, end) not in sessions:
                        sessions.append((d, start, end))
            k += 2
    return name, specialty or "Orthopaedics", sessions


def collect_sancheti(checked_at: str) -> dict:
    listing = fetch(SANCHETI_LIST)
    slugs = sorted(set(re.findall(r"sanchetihospital\.org/doctors/([a-z0-9-]+)/", listing)))
    acc = {"doctors": {}, "clinics": {}, "schedules": []}
    clinic = {"id": "sancheti-shivajinagar", "name": "Sancheti Hospital, Shivajinagar", "area": "Shivajinagar",
              "address": "11/12 Thube Park, Shivajinagar, Pune 411005", "phone": ""}
    for sl in slugs:
        url = f"https://sanchetihospital.org/doctors/{sl}/"
        try:
            name, specialty, sessions = parse_sancheti_profile(fetch(url))
        except Exception as e:  # one bad page should not stop the rest
            print(f"WARNING Sancheti {sl}: {e}", file=sys.stderr)
            continue
        if not name:
            continue
        doc = {"id": f"sancheti-{sl}", "name": name, "specialty": specialty, "qualifications": "",
               "sourceName": "Sancheti Hospital", "sourceUrl": url}
        add_doctor(acc, doc, clinic, sessions, checked_at)
    return finish(acc)


# Each source: (url, parser) for one-page hospitals, or (None, collector)
# for hospitals that need several pages.
SOURCES = {
    "Ruby Hall Clinic": (RUBY_URL, parse_ruby_hall),
    "Jehangir Hospital": (JEHANGIR_URL, parse_jehangir),
    "Sancheti Hospital": (None, collect_sancheti),
}


# ---------------------------------------------------------------- main

def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--html", help="parse a saved Ruby Hall homepage instead of fetching")
    args = ap.parse_args()

    now = dt.datetime.now(dt.timezone.utc).replace(microsecond=0).isoformat().replace("+00:00", "Z")
    merged = {"doctors": [], "clinics": [], "schedules": []}
    used_sources, errors = [], []

    sanity: list[str] = []
    for name, (url, parser) in SOURCES.items():
        if args.html and name != "Ruby Hall Clinic":
            continue
        try:
            if url is None:
                part = parser(now)
            else:
                html = Path(args.html).read_text(encoding="utf-8", errors="ignore") if args.html else fetch(url)
                part = parser(html, now)
        except Exception as e:  # keep going with other hospitals
            errors.append(f"{name}: {e}")
            continue
        if part["doctors"]:
            used_sources.append(name)
            for k in merged:
                merged[k].extend(part[k])
        timed = sum(1 for x in part["schedules"] if x["start"])
        print(f"{name}: {len(part['doctors'])} doctors, {len(part['schedules'])} sessions, {timed} with times")
        if part["schedules"] and timed == 0:
            sanity.append(f"{name}: no session has a time; page format may have changed")

    if not merged["doctors"]:
        print("No doctors collected; keeping the previous file.", *errors, sep="\n", file=sys.stderr)
        return 1

    data = {"generatedAt": now, "sources": used_sources, **merged}
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(data, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    for e in errors + sanity:
        print("WARNING", e, file=sys.stderr)
    return 1 if sanity else 0


if __name__ == "__main__":
    sys.exit(main())
