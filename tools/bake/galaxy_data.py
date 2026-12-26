"""Builds the galaxy pack's stars.json and kepler.json from downloaded star catalogues."""
import csv
import html
import json
import math
import re
import sys
from pathlib import Path

USAGE = "usage: galaxy_data.py <folder of downloaded catalogues> <output folder>"
LY_PER_PARSEC = 3.2615637769
MAGNITUDE_LIMIT = 3.5
HIPPARCOS_EPOCH_TO_J2000_YEARS = 8.75
MILLIARCSECONDS_PER_DEGREE = 3.6e6
# A parallax under this many times its standard error gives no usable distance.
PARALLAX_SIGMAS = 3.0
NEAREST_SYSTEMS = 30
# A nearby star this close on the sky and in brightness to a bright one is the same star.
SAME_STAR_DEGREES = 0.05
SAME_STAR_MAGNITUDES = 0.6
ARCHIVE_NAMES = {"KOI-351": "Kepler-90"}
SYSTEM_ORDER = [
    "Kepler-10", "Kepler-11", "Kepler-16", "Kepler-20", "Kepler-22", "Kepler-36", "Kepler-37",
    "Kepler-47", "Kepler-62", "Kepler-69", "Kepler-90", "Kepler-138", "Kepler-186",
    "Kepler-296", "Kepler-438", "Kepler-442", "Kepler-444", "Kepler-452", "Kepler-1229",
    "Kepler-1649",
]
STAR_CLASSES = {
    "O": {"min_teff_k": 30000, "color": "#9bb0ff"},
    "B": {"min_teff_k": 10000, "color": "#aabfff"},
    "A": {"min_teff_k": 7500, "color": "#cad7ff"},
    "F": {"min_teff_k": 6000, "color": "#f8f7ff"},
    "G": {"min_teff_k": 5200, "color": "#fff4ea"},
    "K": {"min_teff_k": 3700, "color": "#ffd2a1"},
    "M": {"min_teff_k": 2400, "color": "#ffcc6f"},
    "L": {"min_teff_k": 1300, "color": "#ff9a52"},
    "T": {"min_teff_k": 600, "color": "#d4587a"},
    "D": {"min_teff_k": 0, "color": "#dfe6ff"},
}
IAU_ROW = re.compile(
    r"\s(-?\d+\.\d+)\s+\S+\s+(\d+|_)\s+(\d+|_)\s+(-?\d+\.\d+)\s+(-?\d+\.\d+)"
    r"\s+\d{4}-\d\d-\d\d")
RECONS_ROW = re.compile(
    r"^\s*(?:(\d+)\.)?\s+((?:GJ|SCR|SO|DEN|LHS|LP|G)\s+[\d.+-]+)\s+([AB])?\s+\S+\s+(?:\d+\s+)?"
    r"(\d\d) (\d\d) ([\d.]+) ([+-]\d\d) (\d\d) (\d\d)\s+\S*\s+[\d.]+\s+[\d.]+\s+\S*\s+"
    r"(0\.\d+)\s+0\.\d+\s+\S*\s+([A-Z]+[\d.]*\s*[IV]*)J?\s+\S\s+(-?\d+\.\d+)J?\s+[\d.]+\s+[\d.]+"
    r"(?:\s+\*)?(.*)$")

GREEK = {
    "Alp": "Alpha", "Bet": "Beta", "Gam": "Gamma", "Del": "Delta", "Eps": "Epsilon",
    "Zet": "Zeta", "Eta": "Eta", "The": "Theta", "Iot": "Iota", "Kap": "Kappa",
    "Lam": "Lambda", "Mu": "Mu", "Nu": "Nu", "Xi": "Xi", "Omi": "Omicron", "Pi": "Pi",
    "Rho": "Rho", "Sig": "Sigma", "Tau": "Tau", "Ups": "Upsilon", "Phi": "Phi",
    "Chi": "Chi", "Psi": "Psi", "Ome": "Omega",
}
GENITIVE = {
    "And": "Andromedae", "Ant": "Antliae", "Aps": "Apodis", "Aqr": "Aquarii",
    "Aql": "Aquilae", "Ara": "Arae", "Ari": "Arietis", "Aur": "Aurigae", "Boo": "Bootis",
    "Cae": "Caeli", "Cam": "Camelopardalis", "Cnc": "Cancri", "CVn": "Canum Venaticorum",
    "CMa": "Canis Majoris", "CMi": "Canis Minoris", "Cap": "Capricorni", "Car": "Carinae",
    "Cas": "Cassiopeiae", "Cen": "Centauri", "Cep": "Cephei", "Cet": "Ceti",
    "Cha": "Chamaeleontis", "Cir": "Circini", "Col": "Columbae", "Com": "Comae Berenices",
    "CrA": "Coronae Australis", "CrB": "Coronae Borealis", "Crv": "Corvi", "Crt": "Crateris",
    "Cru": "Crucis", "Cyg": "Cygni", "Del": "Delphini", "Dor": "Doradus", "Dra": "Draconis",
    "Equ": "Equulei", "Eri": "Eridani", "For": "Fornacis", "Gem": "Geminorum", "Gru": "Gruis",
    "Her": "Herculis", "Hor": "Horologii", "Hya": "Hydrae", "Hyi": "Hydri", "Ind": "Indi",
    "Lac": "Lacertae", "Leo": "Leonis", "LMi": "Leonis Minoris", "Lep": "Leporis",
    "Lib": "Librae", "Lup": "Lupi", "Lyn": "Lyncis", "Lyr": "Lyrae", "Men": "Mensae",
    "Mic": "Microscopii", "Mon": "Monocerotis", "Mus": "Muscae", "Nor": "Normae",
    "Oct": "Octantis", "Oph": "Ophiuchi", "Ori": "Orionis", "Pav": "Pavonis", "Peg": "Pegasi",
    "Per": "Persei", "Phe": "Phoenicis", "Pic": "Pictoris", "Psc": "Piscium",
    "PsA": "Piscis Austrini", "Pup": "Puppis", "Pyx": "Pyxidis", "Ret": "Reticuli",
    "Sge": "Sagittae", "Sgr": "Sagittarii", "Sco": "Scorpii", "Scl": "Sculptoris",
    "Sct": "Scuti", "Ser": "Serpentis", "Sex": "Sextantis", "Tau": "Tauri",
    "Tel": "Telescopii", "Tri": "Trianguli", "TrA": "Trianguli Australis", "Tuc": "Tucanae",
    "UMa": "Ursae Majoris", "UMi": "Ursae Minoris", "Vel": "Velorum", "Vir": "Virginis",
    "Vol": "Volantis", "Vul": "Vulpeculae",
}
LATIN_BAYER = {46701: "N Velorum", 51576: "p Carinae", 50371: "q Carinae", 45080: "a Carinae"}
# Close binaries whose Hipparcos parallaxes are skewed by their orbit: RECONS is used.
ORBIT_BLURRED = ("GJ 559 A", "GJ 559 B")
NEARBY_NAMES = {
    "GJ 559 A": "Rigil Kentaurus", "GJ 559 B": "Toliman", "GJ 725 A": "Struve 2398 A",
    "GJ 1061": "GJ 1061", "SCR 1845-6357 A": "SCR 1845-6357 A",
    "SO 0253+1652": "Teegarden's Star", "DEN 1048-3956": "DENIS 1048-3956",
    "GJ 144": "Epsilon Eridani", "GJ 280 A": "Procyon", "GJ 244 A": "Sirius",
}


def pipe_rows(path):
    with open(path, encoding="utf-8") as f:
        lines = [line for line in f if "|" in line]
    header = [h.strip() for h in lines[0].split("|")]
    for line in lines[1:]:
        yield dict(zip(header, [c.strip() for c in line.split("|")], strict=False))


def iau_names(downloads):
    """Proper names by Hipparcos number and by HD number, from the IAU list."""
    by_hip, by_hd = {}, {}
    with open(downloads / "iau_csn.txt", encoding="utf-8") as f:
        matches = [(line, IAU_ROW.search(line)) for line in f if line[0] not in "#$"]
    for line, m in matches:
        if not m:
            continue
        name = line[:18].strip()
        if m.group(2) != "_":
            by_hip[int(m.group(2))] = name
        if m.group(3) != "_":
            by_hd[int(m.group(3))] = name
    return by_hip, by_hd


def yale_rows(downloads):
    """HD number -> (Bayer or Flamsteed name, spectral type) from the Yale BSC5."""
    with open(downloads / "bsc5.dat", encoding="latin-1") as f:
        lines = [line for line in f if line[25:31].strip()]
    return {int(line[25:31]): (bayer_name(line[4:14]), line[127:147].strip()) for line in lines}


def bayer_name(field):
    flamsteed, letter, index = field[0:3].strip(), field[3:6].strip(), field[6:7].strip()
    constellation = field[7:10].strip()
    if constellation not in GENITIVE:
        return ""
    if letter in GREEK:
        return f"{GREEK[letter]}{index} {GENITIVE[constellation]}"
    if flamsteed:
        return f"{flamsteed} {GENITIVE[constellation]}"
    return ""


def position_at_j2000(row):
    """Right ascension and declination in degrees, moved from the Hipparcos epoch to J2000."""
    dec = float(row["dec_deg"])
    ra = float(row["ra_deg"])
    years = HIPPARCOS_EPOCH_TO_J2000_YEARS
    ra += float(row["pm_ra"]) * years / MILLIARCSECONDS_PER_DEGREE / math.cos(math.radians(dec))
    dec += float(row["pm_dec"]) * years / MILLIARCSECONDS_PER_DEGREE
    return ra, dec


def distance_ly(row):
    """Light-years from a row's parallax in milliarcseconds, or None if it is too uncertain."""
    parallax, error = float(row["parallax"]), float(row["parallax_error"])
    if parallax <= 0 or parallax < PARALLAX_SIGMAS * error:
        return None
    return round(1000.0 / parallax * LY_PER_PARSEC, 4 if parallax > 100 else 1)


def bright_star(row, names, yale, reduced):
    by_hip, by_hd = names
    hip = int(row["hip_number"])
    hd = int(row["hd_id"]) if row["hd_id"] not in ("", "null") else None
    ra, dec = position_at_j2000(row)
    bayer, yale_type = yale.get(hd, ("", ""))
    bayer = bayer or LATIN_BAYER.get(hip, "")
    name = by_hip.get(hip) or by_hd.get(hd) or bayer or f"HIP {hip}"
    return {
        "name": name,
        "designation": bayer if bayer != name else "",
        "id": f"HIP {hip}",
        "ra_deg": round(ra % 360.0, 5),
        "dec_deg": round(dec, 5),
        "distance_ly": distance_ly(reduced.get(hip) or row),
        "magnitude": float(row["vmag"]),
        "spectral_type": yale_type or row["spect_type"],
    }


def bright_stars(downloads):
    names = iau_names(downloads)
    yale = yale_rows(downloads)
    reduced = {int(r["hip_number"]): r for r in pipe_rows(downloads / "hipnew_bright.txt")}
    rows = pipe_rows(downloads / "hip_bright.txt")
    return [bright_star(r, names, yale, reduced) for r in rows
            if float(r["vmag"]) <= MAGNITUDE_LIMIT]


def sexagesimal(h, m, s, hours):
    sign = -1.0 if h.startswith("-") else 1.0
    value = abs(float(h)) + float(m) / 60.0 + float(s) / 3600.0
    return sign * value * (15.0 if hours else 1.0)


def recons_key(m):
    """The catalogue name of a RECONS row, with its component letter if it has one."""
    catalog = re.sub(r"\s+", " ", m.group(2))
    return f"{catalog} {m.group(3)}" if m.group(3) else catalog


def recons_name(key, tail):
    """A star's name: ours, else the list's common name, else its catalogue name."""
    common = re.split(r"\s{2,}", tail)[-1].strip() if tail else ""
    if "et al" in common or "orbit" in common or "separation" in common:
        common = ""
    name = NEARBY_NAMES.get(key) or common or key
    return name[0].upper() + name[1:]


def nearby_star(m):
    key = recons_key(m)
    return {
        "name": recons_name(key, m.group(13).strip()),
        "designation": "",
        "id": key,
        "ra_deg": round(sexagesimal(m.group(4), m.group(5), m.group(6), True), 5),
        "dec_deg": round(sexagesimal(m.group(7), m.group(8), m.group(9), False), 5),
        "distance_ly": round(1.0 / float(m.group(10)) * LY_PER_PARSEC, 4),
        "magnitude": float(m.group(12)),
        "spectral_type": re.sub(r"\s+", " ", m.group(11)).strip(),
    }


def nearby_stars(downloads):
    """The first star of each of the nearest systems, and both of Alpha Centauri's."""
    with open(downloads / "recons.html", encoding="latin-1") as f:
        text = html.unescape(re.sub(r"</?(font|b|a|i|td)[^>]*>", "", f.read(), flags=re.I))
    stars, system = [], 0
    for m in filter(None, map(RECONS_ROW.match, text.split("\n"))):
        if m.group(1):
            system = int(m.group(1))
        if system > NEAREST_SYSTEMS:
            break
        if m.group(1) or recons_key(m) in ORBIT_BLURRED:
            stars.append(nearby_star(m))
    return stars


def separation_deg(a, b):
    ra1, de1, ra2, de2 = map(math.radians, (a["ra_deg"], a["dec_deg"], b["ra_deg"], b["dec_deg"]))
    c = math.sin(de1) * math.sin(de2) + math.cos(de1) * math.cos(de2) * math.cos(ra1 - ra2)
    return math.degrees(math.acos(max(-1.0, min(1.0, c))))


def number(text, digits):
    return round(float(text), digits) if text not in ("", None) else None


def kepler_host(row, name):
    return {
        "name": name,
        "archive_name": row["hostname"],
        "ra_deg": number(row["ra"], 5),
        "dec_deg": number(row["dec"], 5),
        "distance_ly": round(float(row["sy_dist"]) * LY_PER_PARSEC, 1),
        "magnitude": number(row["sy_vmag"], 2),
        "spectral_type": row["st_spectype"] or None,
        "teff_k": number(row["st_teff"], 0),
        "radius_suns": number(row["st_rad"], 3),
        "mass_suns": number(row["st_mass"], 3),
        "star_count": int(row["sy_snum"]),
        "circumbinary": row["cb_flag"] == "1",
        "planets": [],
    }


def kepler_planet(row):
    measured = row["pl_orbeccenlim"] == "0"
    return {
        "letter": row["pl_letter"],
        "period_days": number(row["pl_orbper"], 6),
        "semi_major_axis_au": number(row["pl_orbsmax"], 5),
        "radius_earths": number(row["pl_rade"], 3),
        "eccentricity": number(row["pl_orbeccen"], 4) if measured else None,
        "inclination_deg": number(row["pl_orbincl"], 3),
        "transit_epoch_bjd": number(row["pl_tranmid"], 5),
        "equilibrium_temp_k": number(row["pl_eqt"], 0),
        "discovered": int(row["disc_year"]),
    }


def kepler_systems(downloads):
    systems = {}
    with open(downloads / "kepler_all.csv", encoding="utf-8") as f:
        rows = list(csv.DictReader(f))
    for row in rows:
        name = ARCHIVE_NAMES.get(row["hostname"], row["hostname"])
        if name not in systems:
            systems[name] = kepler_host(row, name)
        systems[name]["planets"].append(kepler_planet(row))
    return [systems[name] for name in SYSTEM_ORDER]


def trappist(downloads):
    with open(downloads / "trappist.csv", encoding="utf-8") as f:
        rows = [row for row in csv.DictReader(f) if row["hostname"] == "TRAPPIST-1"]
    if not rows:
        raise SystemExit("TRAPPIST-1 row missing")
    return {
        "name": "TRAPPIST-1",
        "designation": "",
        "id": "TRAPPIST-1",
        "ra_deg": number(rows[0]["ra"], 5),
        "dec_deg": number(rows[0]["dec"], 5),
        "distance_ly": round(float(rows[0]["sy_dist"]) * LY_PER_PARSEC, 2),
        "magnitude": number(rows[0]["sy_vmag"], 2),
        "spectral_type": rows[0]["st_spectype"],
    }


def is_same_star(bright, near):
    return (separation_deg(bright, near) < SAME_STAR_DEGREES
            and abs(bright["magnitude"] - near["magnitude"]) < SAME_STAR_MAGNITUDES)


def merge_star(stars, near):
    """Adds a nearby star unless a bright one is the same star, which may take its distance."""
    twin = next((star for star in stars if is_same_star(star, near)), None)
    if twin is None:
        stars.append(near)
        return
    if near["id"] in ORBIT_BLURRED:
        twin["distance_ly"] = near["distance_ly"]


def merged_stars(downloads):
    """The bright stars plus the nearby ones they do not already include, brightest first."""
    stars = bright_stars(downloads)
    for near in nearby_stars(downloads) + [trappist(downloads)]:
        merge_star(stars, near)
    stars.sort(key=lambda star: star["magnitude"])
    return stars


def dump_rows(rows):
    return ",\n".join(json.dumps(row, ensure_ascii=False) for row in rows)


def write_stars(downloads, output):
    stars = merged_stars(downloads)
    body = (
        "{\n"
        '\t"frame": "ICRS equatorial, equinox J2000.0, epoch J2000.0",\n'
        '\t"units": {"ra_deg": "degrees", "dec_deg": "degrees", "distance_ly": "light-years",'
        ' "magnitude": "apparent V"},\n'
        f'\t"bright_limit_magnitude": {MAGNITUDE_LIMIT},\n'
        f'\t"classes": {json.dumps(STAR_CLASSES)},\n'
        '\t"galactic_center": {"name": "Galactic centre (Sagittarius A*)", "ra_deg": 266.41684,'
        ' "dec_deg": -29.00781, "distance_ly": 26670.0},\n'
        '\t"stars": [\n' + dump_rows(stars).replace("\n", "\n\t\t").join(["\t\t", "\n"]) +
        "\t]\n}\n")
    (output / "stars.json").write_text(body, encoding="utf-8")
    return stars


def system_block(system):
    """One system as text: its own fields on a line, then a planet to a line."""
    host = {key: value for key, value in system.items() if key != "planets"}
    planets = dump_rows(system["planets"]).replace("\n", "\n\t\t\t\t").join(["\t\t\t\t", "\n"])
    return ("\t\t{\n\t\t\t" + json.dumps(host, ensure_ascii=False)[1:-1]
            + ',\n\t\t\t"planets": [\n' + planets + "\t\t\t]\n\t\t}")


def write_kepler(downloads, output):
    doc = {
        "frame": "ICRS equatorial, equinox J2000.0",
        "units": {"distance_ly": "light-years", "period_days": "days",
                  "semi_major_axis_au": "astronomical units", "radius_earths": "Earth radii",
                  "radius_suns": "solar radii", "mass_suns": "solar masses",
                  "transit_epoch_bjd": "Barycentric Julian Date of a mid-transit"},
        "field": {"name": "Kepler field", "ra_deg": 290.66667, "dec_deg": 44.5,
                  "area_sq_deg": 115.0},
    }
    systems = kepler_systems(downloads)
    head = json.dumps(doc, indent="\t", ensure_ascii=False)[:-2]
    blocks = ",\n".join(system_block(system) for system in systems)
    (output / "kepler.json").write_text(
        head + ',\n\t"systems": [\n' + blocks + "\n\t]\n}\n", encoding="utf-8")
    return systems


def main():
    if len(sys.argv) != 3:
        raise SystemExit(USAGE)
    downloads, output = Path(sys.argv[1]), Path(sys.argv[2])
    stars = write_stars(downloads, output)
    systems = write_kepler(downloads, output)
    planets = sum(len(system["planets"]) for system in systems)
    print(len(stars), "stars;", len(systems), "systems;", planets, "planets")
    print("no distance:", [star["name"] for star in stars if star["distance_ly"] is None])
    print("unnamed:", [star["name"] for star in stars if star["name"].startswith("HIP")])


if __name__ == "__main__":
    main()
