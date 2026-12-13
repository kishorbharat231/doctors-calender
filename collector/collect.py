"""Collects doctor OPD timings published on hospital websites and writes
data/doctors.json for the app.

Rules this collector follows:
  - Only sites whose robots.txt allows our user agent on the page we read.
  - One page per hospital per run where possible, with a delay between requests.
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

def allowed(url: str) -> bool:
    root = re.match(r"https?://[^/]+", url).group(0)
    rp = urllib.robotparser.RobotFileParser()
    try:
        r = requests.get(root + "/robots.txt", headers={"User-Agent": USER_AGENT}, timeout=30)
        if r.status_code >= 400:
            return r.status_code == 404  # no robots.txt = allowed
        rp.parse(r.text.splitlines())
    except requests.RequestException:
        return False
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
    m = re.match(r"\s*(\d{1,2})(?::(\d{2}))?\s*(am|pm)\s*$", t, re.I)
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
    for part in re.split(r"[,&/]| and ", text.lower()):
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
    "sassoon road": "Sangamvadi",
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


SOURCES = {
    "Ruby Hall Clinic": (RUBY_URL, parse_ruby_hall),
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
        try:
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
