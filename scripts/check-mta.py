#!/usr/bin/env python3
"""Compare the bundled stations with the MTA's current subway timetable.

    scripts/check-mta.py              download the timetable and compare
    scripts/check-mta.py feed.zip     use a copy that's already downloaded

Prints a Markdown list of differences, or nothing if there are none. Each one
needs a person to decide: the app or the timetable could be the odd one out.
"""
import csv
import io
import math
import re
import subprocess
import sys
import zipfile
from collections import Counter, defaultdict
from pathlib import Path

FEED = "https://rrgtfsfeeds.s3.amazonaws.com/gtfs_subway.zip"
STATIONS = Path(__file__).parent.parent / "MetroLogNYC/Data/StationData.swift"

# A line's stop is missing if at least this share of its weekday daytime trips
# go there. Below that are the few trips that start or end somewhere unusual.
USUAL_SHARE = 0.25
DAYTIME = range(6, 20)
MAX_METERS = 150

# Stations the MTA splits by platform level and the app lists once.
SAME_STATION = {"A32": "D20", "D13": "A12", "718": "R09"}

# SubwayLine cases whose name isn't the MTA's route ID in lowercase.
ROUTES = {"one": "1", "two": "2", "three": "3", "four": "4", "five": "5",
          "six": "6", "seven": "7", "rs": "H", "sir": "SI"}


def read_app():
    source = STATIONS.read_text()
    pattern = (r'StationInfo\(id: "([^"]+)", name: "([^"]+)", lines: \[([^\]]*)\], '
               r'latitude: ([-\d.]+), longitude: ([-\d.]+)')
    stations = {}
    for id, name, lines, latitude, longitude in re.findall(pattern, source):
        cases = [line.strip(" .") for line in lines.split(",")]
        routes = {ROUTES.get(case, case.upper()) for case in cases}
        stations[id] = (name, routes, float(latitude), float(longitude))
    if not stations or len(stations) != source.count("StationInfo(id: "):
        sys.exit(f"Could not read every station in {STATIONS}")
    return stations


def read_feed(file):
    with zipfile.ZipFile(file) as archive:
        def rows(name):
            return csv.DictReader(io.TextIOWrapper(archive.open(name), "utf-8-sig"))

        weekday = {row["service_id"] for row in rows("calendar.txt") if row["wednesday"] == "1"}
        stops = {row["stop_id"]: row for row in rows("stops.txt")}
        # "6X" is the express version of the 6
        trips = {row["trip_id"]: (row["route_id"].removesuffix("X"), row["service_id"] in weekday)
                 for row in rows("trips.txt")}
        start, served = {}, defaultdict(set)
        for row in rows("stop_times.txt"):
            trip, stop = row["trip_id"], row["stop_id"]
            parent = stops[stop]["parent_station"] or stop
            served[trip].add(SAME_STATION.get(parent, parent))
            start[trip] = min(start.get(trip, "99"), row["departure_time"])

    ever, total, usual = defaultdict(set), Counter(), defaultdict(Counter)
    for trip, stations in served.items():
        route, on_weekday = trips[trip]
        ever[route] |= stations
        if on_weekday and int(start[trip][:2]) in DAYTIME:
            total[route] += 1
            usual[route].update(stations)
    if not total:
        sys.exit("The timetable has no weekday trips")
    share = {route: {id: n / total[route] for id, n in counts.items()} for route, counts in usual.items()}
    return stops, ever, share


def compare(app, stops, ever, share):
    differences = []
    in_service = set().union(*ever.values())
    for id in sorted(in_service - app.keys()):
        routes = ", ".join(sorted(route for route in ever if id in ever[route]))
        differences.append(f"**{stops[id]['stop_name']}** (`{id}`) is served by the {routes} but isn't in the app.")

    for id, (name, routes, latitude, longitude) in app.items():
        if id not in stops:
            differences.append(f"**{name}** (`{id}`) is no longer in the MTA's list of stations.")
            continue
        if id not in in_service:
            differences.append(f"**{name}** (`{id}`) has no trains in the timetable.")
            continue
        north = (latitude - float(stops[id]["stop_lat"])) * 111_000
        east = (longitude - float(stops[id]["stop_lon"])) * 84_000
        if math.hypot(north, east) > MAX_METERS:
            differences.append(f"**{name}** (`{id}`) is {math.hypot(north, east):.0f} m from where the MTA has it.")
        for route in sorted(routes):
            if id not in ever.get(route, ()):
                differences.append(f"**{name}** (`{id}`) is on the {route} in the app, but the {route} never stops there.")
        for route in sorted(share):
            if route not in routes and share[route].get(id, 0) >= USUAL_SHARE:
                differences.append(f"**{name}** (`{id}`) isn't on the {route} in the app, but "
                                   f"{share[route][id]:.0%} of weekday daytime {route} trains stop there.")
    return differences


def main():
    if len(sys.argv) > 1:
        feed = sys.argv[1]
    else:
        # curl, because not every Python on a Mac is built with HTTPS support
        download = subprocess.run(["curl", "-fsSL", "--max-time", "90", FEED], check=True, stdout=subprocess.PIPE)
        feed = io.BytesIO(download.stdout)
    for difference in compare(read_app(), *read_feed(feed)):
        print(f"- {difference}")


main()
