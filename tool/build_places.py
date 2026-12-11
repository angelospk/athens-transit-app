#!/usr/bin/env python3
"""Builds assets/places_el.json: a small gazetteer of Greek places per city, for the 0 ms place search.

Source: OpenStreetMap through Overpass (areas, squares, hospitals, universities, museums, parks, stadiums,
malls, ports, airports, beaches, landmarks), plus the short names people type (ΚΠΙΣΝ, ΟΑΚΑ, ΑΠΘ) from
CURATED below. Output: {"<city id>": [[name, detail, lat, lon, [aliases...]?], ...]}, most important first.

Run: python3 -I tool/build_places.py [--raw /tmp/places_raw]   (raw Overpass answers are cached there)
  --no-fetch: only the cached answers. OVERPASS=<url>: another Overpass server. OVERPASS_TRIES=0: straight to
  clause-by-clause queries. PHOTON_FALLBACK=1: a city Overpass cannot answer is read from Photon (2026-12-11:
  ptolemaida, chalkida, chania, salamina, skiathos came this way).
Data © OpenStreetMap contributors, ODbL.
"""
import argparse
import json
import math
import os
import re
import sys
import time
import unicodedata
import urllib.parse
import urllib.request

OVERPASS = os.environ.get("OVERPASS", "https://overpass-api.de/api/interpreter")
UA = "transit-gazetteer-build/1.0"

# id: (south, west, north, east) of the gazetteer; Athens and Thessaloniki get the urban area only.
# The citybus.gr boxes are lib/core/city.dart's stop boxes.
CITIES = {
    "athens": (37.70, 23.40, 38.20, 24.10),
    "thessaloniki": (40.45, 22.75, 40.75, 23.10),
    "agrinio": (38.49, 20.87, 38.81, 21.64),
    "alexandroupoli": (40.81, 25.65, 41.05, 26.08),
    "arta": (38.99, 20.83, 39.21, 21.12),
    "veroia": (40.43, 22.12, 40.64, 22.35),
    "volos": (39.27, 22.86, 39.42, 23.09),
    "drama": (41.06, 24.04, 41.22, 24.26),
    "heraklion": (35.21, 25.02, 35.37, 25.24),
    "ioannina": (39.51, 20.69, 39.79, 21.0),
    "kavala": (40.89, 24.35, 40.98, 24.47),
    "kastoria": (40.45, 21.1, 40.6, 21.35),
    "katerini": (40.13, 22.37, 40.37, 22.63),
    "corfu": (39.5, 19.77, 39.74, 19.96),
    "kozani": (40.14, 21.67, 40.38, 21.94),
    "komotini": (40.97, 25.25, 41.21, 25.56),
    "lamia": (38.78, 22.32, 38.97, 22.54),
    "larissa": (39.53, 22.26, 39.8, 22.53),
    "mesologgi": (38.32, 21.2, 38.53, 21.62),
    "mitilini": (38.98, 26.38, 39.21, 26.65),
    "naousa": (40.57, 21.99, 40.75, 22.28),
    "xanthi": (41.03, 24.82, 41.18, 24.98),
    "patras": (38.12, 21.6, 38.34, 21.87),
    "ptolemaida": (40.42, 21.51, 40.63, 21.88),
    "serres": (40.96, 23.42, 41.14, 23.68),
    "chalkida": (38.33, 23.49, 38.55, 23.73),
    "chania": (35.44, 23.92, 35.58, 24.12),
    "chios": (38.27, 26.05, 38.45, 26.19),
    "salamina": (37.85, 23.39, 38.03, 23.57),
    "skiathos": (39.11, 23.37, 39.22, 23.54),
}

# Per city kind: how many places at most (the most important first).
CAP = {"athens": 560, "thessaloniki": 200}
CAP_OTHER = 25

QUERY = """[out:json][timeout:180];
(
 nwr["place"~"^(suburb|neighbourhood|quarter|town|square)$"]["name"]({b});
 nwr["highway"="pedestrian"]["place"="square"]["name"]({b});
 nwr["amenity"="hospital"]["name"]({b});
 nwr["amenity"="university"]["name"]({b});
 nwr["amenity"="ferry_terminal"]["name"]({b});
 nwr["tourism"~"^(museum|attraction|zoo|theme_park)$"]["name"]["wikidata"]({b});
 nwr["historic"~"^(archaeological_site|monument|castle)$"]["name"]["wikidata"]({b});
 nwr["leisure"~"^(park|marina|water_park)$"]["name"]["wikidata"]({b});
 nwr["leisure"="stadium"]["name"]({b});
 nwr["shop"="mall"]["name"]({b});
 nwr["aeroway"="aerodrome"]["iata"]({b});
 nwr["natural"="beach"]["name"]({b});
 nwr["amenity"~"^(theatre|concert_hall|exhibition_centre|conference_centre)$"]["name"]["wikidata"]({b});
);
out center tags;"""

# kind -> (label shown under the name, weight: lower is more important)
KINDS = {
    "airport": ("Αεροδρόμιο", 0),
    "port": ("Λιμάνι", 1),
    "town": ("Περιοχή", 1),
    "suburb": ("Περιοχή", 1),
    "hospital": ("Νοσοκομείο", 2),
    "university": ("Πανεπιστήμιο", 2),
    "square": ("Πλατεία", 2),
    "landmark": ("Αξιοθέατο", 2),
    "stadium": ("Γήπεδο", 2),
    "mall": ("Εμπορικό κέντρο", 2),
    "quarter": ("Γειτονιά", 3),
    "neighbourhood": ("Γειτονιά", 3),
    "museum": ("Μουσείο", 3),
    "park": ("Πάρκο", 3),
    "venue": ("Χώρος εκδηλώσεων", 3),
    "beach": ("Παραλία", 4),
}

# Short names and other names people type, by a regex on the OSM name; or a place OSM lacks ([lat, lon] given).
# (city, name regex, aliases, fallback (name, kind, lat, lon) when OSM has none)
CURATED = [
    ("athens", r"Κέντρο Πολιτισμού.*Νιάρχος", ["ΚΠΙΣΝ", "Νιάρχος", "SNFCC", "Stavros Niarchos"], ("Κέντρο Πολιτισμού Ίδρυμα Σταύρος Νιάρχος", "landmark", 37.9401, 23.6919)),
    ("athens", r"^Ολυμπιακό Αθλητικό Κέντρο", ["ΟΑΚΑ", "OAKA", "Ολυμπιακό Στάδιο"], ("Ολυμπιακό Αθλητικό Κέντρο Αθηνών", "stadium", 38.0363, 23.7875)),
    ("athens", r"^Στάδιο Ειρήνης και Φιλίας", ["ΣΕΦ", "SEF"], ("Στάδιο Ειρήνης και Φιλίας", "stadium", 37.9446, 23.6654)),
    ("athens", r"^Γήπεδο Γεώργιος Καραϊσκάκης|^Στάδιο Γεώργιος Καραϊσκάκης", ["Καραϊσκάκη", "Karaiskakis"], ("Στάδιο Γεώργιος Καραϊσκάκης", "stadium", 37.9464, 23.6641)),
    ("athens", r"^Παναθηναϊκό Στάδιο", ["Καλλιμάρμαρο", "Kallimarmaro"], ("Παναθηναϊκό Στάδιο", "stadium", 37.9683, 23.7411)),
    ("athens", r"^Ακρόπολη|^Ακρόπολη Αθηνών", ["Acropolis", "Παρθενώνας"], ("Ακρόπολη", "landmark", 37.9715, 23.7257)),
    ("athens", r"^Μουσείο Ακρόπολης", ["Acropolis Museum"], ("Μουσείο Ακρόπολης", "museum", 37.9685, 23.7286)),
    ("athens", r"^Εθνικό Αρχαιολογικό Μουσείο", ["Αρχαιολογικό Μουσείο"], ("Εθνικό Αρχαιολογικό Μουσείο", "museum", 37.9890, 23.7323)),
    ("athens", r"^Διεθνής Αερολιμένας Αθηνών", ["Αεροδρόμιο", "Ελευθέριος Βενιζέλος", "Airport", "ATH"], ("Διεθνής Αερολιμένας Αθηνών «Ελευθέριος Βενιζέλος»", "airport", 37.9364, 23.9445)),
    ("athens", r"^Λιμάνι Πειραιά|^Λιμένας Πειραιά|^Κεντρικός Λιμένας Πειραιά", ["Λιμάνι", "Port of Piraeus"], ("Λιμάνι Πειραιά", "port", 37.94195, 23.62523)),
    ("athens", r"^Λιμάνι Ραφήνας|^Λιμένας Ραφήνας", ["Rafina port"], ("Λιμάνι Ραφήνας", "port", 38.02249, 24.00962)),
    ("athens", r"^Εθνικό και Καποδιστριακό Πανεπιστήμιο", ["ΕΚΠΑ", "Πανεπιστημιούπολη", "UoA"], ("Πανεπιστημιούπολη ΕΚΠΑ", "university", 37.9681, 23.7790)),
    ("athens", r"^Εθνικό Μετσόβιο Πολυτεχνείο", ["ΕΜΠ", "Πολυτεχνείο", "NTUA"], ("Εθνικό Μετσόβιο Πολυτεχνείο (Πολυτεχνειούπολη)", "university", 37.9787, 23.7829)),
    ("athens", r"^Οικονομικό Πανεπιστήμιο Αθηνών", ["ΟΠΑ", "ΑΣΟΕΕ", "AUEB"], ("Οικονομικό Πανεπιστήμιο Αθηνών", "university", 37.9942, 23.7322)),
    ("athens", r"^Πανεπιστήμιο Πειραιώς", ["ΠΑΠΕΙ", "UNIPI"], ("Πανεπιστήμιο Πειραιώς", "university", 37.9417, 23.6529)),
    ("athens", r"^Πάντειο Πανεπιστήμιο", ["Πάντειο", "Panteion"], ("Πάντειο Πανεπιστήμιο", "university", 37.9580, 23.7210)),
    ("athens", r"^Χαροκόπειο Πανεπιστήμιο", ["Χαροκόπειο"], ("Χαροκόπειο Πανεπιστήμιο", "university", 37.9618, 23.7076)),
    ("athens", r"^Πανεπιστήμιο Δυτικής Αττικής", ["ΠΑΔΑ", "ΤΕΙ Αθήνας", "UNIWA"], ("Πανεπιστήμιο Δυτικής Αττικής (Άλσος Αιγάλεω)", "university", 38.0030, 23.6760)),
    ("athens", r"^Γεωπονικό Πανεπιστήμιο", ["ΓΠΑ", "Γεωπονικό"], ("Γεωπονικό Πανεπιστήμιο Αθηνών", "university", 37.9837, 23.7051)),
    ("athens", r"^Κέντρο Αποκατάστασης Αναπηρίας Τραυματιών|ΚΑΤ$|^Γενικό Νοσοκομείο Αττικής ΚΑΤ|^Νοσοκομείο ΚΑΤ", ["ΚΑΤ", "KAT"], ("Γενικό Νοσοκομείο Αττικής ΚΑΤ", "hospital", 38.0656, 23.8061)),
    ("athens", r"Ευαγγελισμός", ["Ευαγγελισμός", "Evangelismos"], ("Νοσοκομείο Ευαγγελισμός", "hospital", 37.9763, 23.7478)),
    ("athens", r"Αττικόν", ["Αττικόν", "Attikon"], ("Πανεπιστημιακό Γενικό Νοσοκομείο Αττικόν", "hospital", 38.0185, 23.6640)),
    ("athens", r"Λαϊκό", ["Λαϊκό"], ("Γενικό Νοσοκομείο Λαϊκό", "hospital", 37.9840, 23.7650)),
    ("athens", r"Ιπποκράτειο", ["Ιπποκράτειο"], ("Γενικό Νοσοκομείο Αθηνών Ιπποκράτειο", "hospital", 37.9814, 23.7531)),
    ("athens", r"Σωτηρία", ["Σωτηρία"], ("Γενικό Νοσοκομείο Νοσημάτων Θώρακος Σωτηρία", "hospital", 37.9890, 23.7680)),
    ("athens", r"Τζάνειο", ["Τζάνειο"], ("Γενικό Νοσοκομείο Πειραιά Τζάνειο", "hospital", 37.9466, 23.6556)),
    ("athens", r"^Νοσοκομείο Παίδων$", ["Αγία Σοφία", "Παίδων Αγία Σοφία"], ("Νοσοκομείο Παίδων Η Αγία Σοφία", "hospital", 37.98539, 23.76896)),
    ("athens", r"^Θριάσιο", ["Θριάσιο"], ("Γενικό Νοσοκομείο Ελευσίνας Θριάσιο", "hospital", 38.07173, 23.53261)),
    ("athens", r"Γεννηματά", ["Γεννηματάς"], ("Γενικό Νοσοκομείο Αθηνών Γ. Γεννηματάς", "hospital", 37.9875, 23.7710)),
    ("athens", r"^The Mall Athens", ["Mall"], ("The Mall Athens", "mall", 38.0444, 23.7920)),
    ("athens", r"^Golden Hall", [], ("Golden Hall", "mall", 38.0461, 23.7905)),
    ("athens", r"^Μέγαρο Μουσικής", ["Μέγαρο", "Megaron"], ("Μέγαρο Μουσικής Αθηνών", "venue", 37.9758, 23.7536)),
    ("athens", r"^Πλατεία Συντάγματος", ["Σύνταγμα", "Syntagma"], ("Πλατεία Συντάγματος", "square", 37.9755, 23.7348)),
    ("athens", r"^Πλατεία Ομονοίας", ["Ομόνοια", "Omonia"], ("Πλατεία Ομονοίας", "square", 37.9841, 23.7280)),
    ("athens", r"^Πλατεία Κολωνακίου$", ["Πλατεία Φιλικής Εταιρείας", "Kolonaki Square"], ("Πλατεία Κολωνακίου", "square", 37.97745, 23.74125)),
    ("athens", r"^Εθνικός Κήπος", ["National Garden"], ("Εθνικός Κήπος", "park", 37.9729, 23.7375)),
    ("athens", r"^Λυκαβηττός", ["Lycabettus"], ("Λόφος Λυκαβηττού", "landmark", 37.9819, 23.7433)),
    ("athens", r"^Ζάππειο", ["Ζάππειο", "Zappeion"], ("Ζάππειο Μέγαρο", "landmark", 37.9715, 23.7363)),
    ("athens", r"^Βουλή των Ελλήνων", ["Βουλή", "Parliament"], ("Βουλή των Ελλήνων", "landmark", 37.9755, 23.7372)),
    ("athens", r"^Ναός του Ολυμπίου Διός", ["Στύλοι Ολυμπίου Διός", "Temple of Zeus"], ("Ναός του Ολυμπίου Διός", "landmark", 37.9693, 23.7331)),
    ("athens", r"^Ρουφ$", [], ("Ρουφ", "neighbourhood", 37.9768, 23.7030)),
    ("athens", r"^Ελληνικό$", ["Ellinikon"], ("Ελληνικό", "suburb", 37.8930, 23.7460)),
    # The central quarters people name first; OSM has them, often without a wikidata tag.
    ("athens", r"^Κολωνάκι$", ["Kolonaki"], ("Κολωνάκι", "quarter", 37.9787, 23.7445)),
    ("athens", r"^Εξάρχεια$", ["Exarchia"], ("Εξάρχεια", "quarter", 37.9860, 23.7350)),
    ("athens", r"^Πλάκα$", ["Plaka"], None),
    ("athens", r"^Μοναστηράκι$", ["Monastiraki"], None),
    ("athens", r"^Ψυρρή$", ["Psyrri", "Ψυρή"], None),
    ("athens", r"^Γκάζι$", ["Gazi", "Τεχνόπολη"], None),
    ("athens", r"^Κουκάκι$", ["Koukaki"], None),
    ("athens", r"^Παγκράτι$", ["Pangrati"], None),
    ("athens", r"^Θησείο$", ["Thiseio"], None),
    ("athens", r"^Μεταξουργείο$", ["Metaxourgeio"], None),
    ("athens", r"^Κυψέλη$", ["Kypseli"], None),
    ("athens", r"^Αμπελόκηποι$", ["Ampelokipoi"], None),
    ("thessaloniki", r"^Λευκός Πύργος", ["Lefkos Pyrgos", "White Tower"], ("Λευκός Πύργος", "landmark", 40.6264, 22.9484)),
    ("thessaloniki", r"^Αριστοτέλους$|^Πλατεία Αριστοτέλους", ["Αριστοτέλους", "Aristotelous"], ("Πλατεία Αριστοτέλους", "square", 40.6325, 22.9409)),
    ("thessaloniki", r"^Αριστοτέλειο Πανεπιστήμιο", ["ΑΠΘ", "AUTH", "Πανεπιστήμιο"], ("Αριστοτέλειο Πανεπιστήμιο Θεσσαλονίκης", "university", 40.6301, 22.9592)),
    ("thessaloniki", r"^Πανεπιστήμιο Μακεδονίας", ["ΠΑΜΑΚ", "UOM"], ("Πανεπιστήμιο Μακεδονίας", "university", 40.6253, 22.9601)),
    ("thessaloniki", r"^Διεθνές Πανεπιστήμιο της Ελλάδος|^ΑΤΕΙ Θεσσαλονίκης|^Διεθνές Πανεπιστήμιο Ελλάδος", ["ΔΙΠΑΕ", "ΤΕΙ", "Σίνδος"], ("Διεθνές Πανεπιστήμιο της Ελλάδος (Σίνδος)", "university", 40.6560, 22.8030)),
    ("thessaloniki", r"^Διεθνής Αερολιμένας Θεσσαλονίκης|^Αερολιμένας Θεσσαλονίκης|Μακεδονία", ["Αεροδρόμιο", "Μακεδονία", "Airport", "SKG"], ("Διεθνής Αερολιμένας Θεσσαλονίκης «Μακεδονία»", "airport", 40.5197, 22.9709)),
    ("thessaloniki", r"^Λαδάδικα", ["Ladadika"], ("Λαδάδικα", "neighbourhood", 40.6355, 22.9365)),
    ("thessaloniki", r"^Τούμπα$", ["Toumba"], ("Τούμπα", "suburb", 40.6100, 22.9700)),
    ("thessaloniki", r"^Καλαμαριά$", ["Kalamaria"], ("Καλαμαριά", "town", 40.5825, 22.9500)),
    ("thessaloniki", r"^Άνω Πόλη$", ["Ano Poli", "Κάστρα"], ("Άνω Πόλη", "neighbourhood", 40.6420, 22.9560)),
    ("thessaloniki", r"^Ροτόντα", ["Rotonda"], ("Ροτόντα", "landmark", 40.6334, 22.9529)),
    ("thessaloniki", r"^Καμάρα|Αψίδα του Γαλερίου", ["Καμάρα", "Kamara"], ("Αψίδα του Γαλερίου (Καμάρα)", "landmark", 40.6321, 22.9516)),
    ("thessaloniki", r"^ΑΧΕΠΑ|Αχέπα", ["ΑΧΕΠΑ", "AHEPA"], ("Πανεπιστημιακό Γενικό Νοσοκομείο ΑΧΕΠΑ", "hospital", 40.6236, 22.9560)),
    ("thessaloniki", r"Ιπποκράτειο", ["Ιπποκράτειο"], ("Γενικό Νοσοκομείο Θεσσαλονίκης Ιπποκράτειο", "hospital", 40.6155, 22.9640)),
    ("thessaloniki", r"Παπαγεωργίου", ["Παπαγεωργίου"], ("Γενικό Νοσοκομείο Παπαγεωργίου", "hospital", 40.6683, 22.9700)),
    ("thessaloniki", r"Παπανικολάου", ["Παπανικολάου", "Εξοχή"], ("Γενικό Νοσοκομείο Γ. Παπανικολάου", "hospital", 40.63132, 23.04423)),
    ("thessaloniki", r"^ΔΕΘ|^Helexpo|Διεθνής Έκθεση Θεσσαλονίκης", ["ΔΕΘ", "Helexpo"], ("ΔΕΘ - Helexpo", "venue", 40.6285, 22.9540)),
    ("thessaloniki", r"^Γήπεδο Τούμπας|^Στάδιο Τούμπας", ["Γήπεδο ΠΑΟΚ", "PAOK"], ("Γήπεδο Τούμπας", "stadium", 40.6127, 22.9724)),
    ("thessaloniki", r"^Mediterranean Cosmos", ["Cosmos", "Κόσμος"], ("Mediterranean Cosmos", "mall", 40.55574, 22.99328)),
    ("thessaloniki", r"^Λιμάνι Θεσσαλονίκης|^Λιμένας Θεσσαλονίκης", ["Λιμάνι", "Port"], ("Λιμάνι Θεσσαλονίκης", "port", 40.63522, 22.93279)),
    ("thessaloniki", r"^Νέα Παραλία", ["Nea Paralia"], None),
    ("thessaloniki", r"^Πλατεία Ναυαρίνου", ["Ναυαρίνου"], ("Πλατεία Ναυαρίνου", "square", 40.6315, 22.9465)),
    ("patras", r"^Πανεπιστήμιο Πατρών", ["ΠΑΠΑ", "Πανεπιστήμιο", "UPatras"], ("Πανεπιστήμιο Πατρών", "university", 38.2900, 21.7860)),
    ("patras", r"Πανεπιστημιακό Γενικό Νοσοκομείο Πατρών|Ρίου", ["ΠΓΝΠ", "Νοσοκομείο Ρίου"], ("Πανεπιστημιακό Γενικό Νοσοκομείο Πατρών", "hospital", 38.2950, 21.7950)),
    ("patras", r"^Πλατεία Γεωργίου", ["Πλατεία Γεωργίου"], ("Πλατεία Γεωργίου Α'", "square", 38.2466, 21.7347)),
    ("patras", r"^Νέο Λιμάνι Πάτρας|^Λιμάνι Πάτρας", ["Λιμάνι", "Port"], ("Νέο Λιμάνι Πάτρας", "port", 38.2234, 21.7270)),
    ("heraklion", r"^Διεθνής Αερολιμένας Ηρακλείου|Νίκος Καζαντζάκης", ["Αεροδρόμιο", "Airport", "HER"], ("Κρατικός Αερολιμένας Ηρακλείου «Νίκος Καζαντζάκης»", "airport", 35.3397, 25.1803)),
    ("heraklion", r"^Πανεπιστημιακό Γενικό Νοσοκομείο Ηρακλείου|ΠΑΓΝΗ", ["ΠΑΓΝΗ"], ("Πανεπιστημιακό Γενικό Νοσοκομείο Ηρακλείου", "hospital", 35.3080, 25.0800)),
    ("heraklion", r"^Κνωσός|^Ανάκτορο της Κνωσού", ["Knossos"], ("Κνωσός", "landmark", 35.2980, 25.1631)),
    ("heraklion", r"^Λιμάνι Ηρακλείου|^Λιμένας Ηρακλείου", ["Λιμάνι", "Port"], ("Λιμάνι Ηρακλείου", "port", 35.3420, 25.1400)),
    ("heraklion", r"^Πλατεία Ελευθερίας", [], ("Πλατεία Ελευθερίας", "square", 35.3384, 25.1356)),
    ("heraklion", r"^Πλατεία Ελευθερίου Βενιζέλου$", ["Λιοντάρια", "Λιονταριά", "Κρήνη Μοροζίνι"], ("Πλατεία Ελευθερίου Βενιζέλου", "square", 35.33914, 25.13309)),
    ("larissa", r"^Πανεπιστημιακό Γενικό Νοσοκομείο Λάρισας", ["ΠΓΝΛ"], ("Πανεπιστημιακό Γενικό Νοσοκομείο Λάρισας", "hospital", 39.6110, 22.4010)),
    ("larissa", r"^Κεντρική Πλατεία", ["Κεντρική πλατεία"], ("Κεντρική Πλατεία Λάρισας", "square", 39.6390, 22.4190)),
    ("volos", r"^Πανεπιστήμιο Θεσσαλίας", ["ΠΘ", "Πανεπιστήμιο"], ("Πανεπιστήμιο Θεσσαλίας", "university", 39.3600, 22.9490)),
    ("volos", r"^Λιμάνι Βόλου|^Λιμένας Βόλου", ["Λιμάνι", "Port"], ("Λιμάνι Βόλου", "port", 39.3590, 22.9410)),
    ("volos", r"^Αργοναυτών", ["Παραλία Βόλου", "Αργοναυτών"], ("Παραλία Αργοναυτών", "landmark", 39.3594, 22.9460)),
    ("ioannina", r"^Πανεπιστήμιο Ιωαννίνων", ["Πανεπιστήμιο", "UOI"], ("Πανεπιστήμιο Ιωαννίνων", "university", 39.6170, 20.8390)),
    ("ioannina", r"^Κάστρο Ιωαννίνων|^Κάστρο$", ["Κάστρο"], ("Κάστρο Ιωαννίνων", "landmark", 39.6680, 20.8560)),
    ("chania", r"^Ενετικό Λιμάνι|^Παλιό Λιμάνι", ["Παλιό λιμάνι", "Old Harbour"], ("Ενετικό Λιμάνι Χανίων", "landmark", 35.5175, 24.0180)),
    ("corfu", r"^Σπιανάδα|Σπιανάδα", ["Σπιανάδα", "Spianada"], ("Σπιανάδα", "square", 39.6235, 19.9235)),
    ("corfu", r"^Παλαιό Φρούριο", ["Old Fortress"], ("Παλαιό Φρούριο", "landmark", 39.6240, 19.9280)),
]


def fold(s):
    s = unicodedata.normalize("NFD", s.lower())
    s = "".join(c for c in s if unicodedata.category(c) != "Mn")
    return s.replace("ς", "σ")


# Where a city's places are most looked for: its centre (the app's City.centre).
CENTRE = {"athens": (37.9755, 23.7348), "thessaloniki": (40.6325, 22.9409)}


def centre_of(city):
    s, w, n, e = CITIES[city]
    return CENTRE.get(city, ((s + n) / 2, (w + e) / 2))


def dist_m(a, b):
    la1, lo1, la2, lo2 = map(math.radians, (a[0], a[1], b[0], b[1]))
    x = (lo2 - lo1) * math.cos((la1 + la2) / 2)
    return 6371000 * math.hypot(x, la2 - la1)


def fetch(city, box, raw_dir):
    path = os.path.join(raw_dir, f"{city}.json")
    if os.path.exists(path):
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    q = QUERY.replace("{b}", ",".join(str(x) for x in box))
    for attempt in range(int(os.environ.get("OVERPASS_TRIES", "6"))):
        try:
            req = urllib.request.Request(OVERPASS, data=urllib.parse.urlencode({"data": q}).encode(), headers={"User-Agent": UA})
            with urllib.request.urlopen(req, timeout=240) as r:
                j = json.loads(r.read().decode("utf-8"))
            with open(path, "w", encoding="utf-8") as f:
                json.dump(j, f, ensure_ascii=False)
            time.sleep(5)
            return j
        except Exception as e:  # rate limit or timeout: wait and ask again
            print(f"  {city}: {e}; retry", file=sys.stderr)
            time.sleep(30 * (attempt + 1))
    if os.environ.get("PHOTON_FALLBACK"):
        return photon_fallback(city, box, path)
    # A busy server times out on the whole query: ask clause by clause.
    clauses = [l.strip() for l in QUERY.splitlines() if l.strip().startswith("nwr")]
    elements = []
    for cl in clauses:
        one = "[out:json][timeout:60];(" + cl.replace("{b}", ",".join(str(x) for x in box)) + ");out center tags;"
        for attempt in range(5):
            try:
                req = urllib.request.Request(OVERPASS, data=urllib.parse.urlencode({"data": one}).encode(), headers={"User-Agent": UA})
                with urllib.request.urlopen(req, timeout=90) as r:
                    elements += json.loads(r.read().decode("utf-8")).get("elements", [])
                break
            except Exception as e:
                print(f"  {city} clause: {e}; retry", file=sys.stderr)
                time.sleep(5 * (attempt + 1))
        else:
            raise SystemExit(f"Overpass failed for {city}")
    seen, j = set(), {"elements": []}
    for e in elements:
        if (e["type"], e["id"]) not in seen:
            seen.add((e["type"], e["id"]))
            j["elements"].append(e)
    with open(path, "w", encoding="utf-8") as f:
        json.dump(j, f, ensure_ascii=False)
    return j


# When Overpass is down: the same OSM data through Photon (komoot), asked by the words such places carry.
PHOTON = "https://photon.komoot.io/api/"
PHOTON_TERMS = ["Πλατεία", "Νοσοκομείο", "Πανεπιστήμιο", "Λιμάνι", "Μουσείο", "Πάρκο", "Γήπεδο", "Στάδιο",
                "Αεροδρόμιο", "Κάστρο", "Παραλία", "Συνοικία", "Κέντρο Υγείας", "Θέατρο"]
PHOTON_KEYS = {"place", "amenity", "tourism", "historic", "leisure", "shop", "aeroway", "natural"}


def photon_fallback(city, box, path):
    s, w, n, e = box
    seen, els = set(), []
    for term in PHOTON_TERMS:
        u = PHOTON + "?" + urllib.parse.urlencode({"q": term, "limit": 30, "bbox": f"{w},{s},{e},{n}", "lang": "default"})
        try:
            with urllib.request.urlopen(urllib.request.Request(u, headers={"User-Agent": UA}), timeout=30) as r:
                fs = json.loads(r.read().decode("utf-8")).get("features", [])
        except Exception as ex:
            print(f"  {city} photon {term}: {ex}", file=sys.stderr)
            continue
        for f in fs:
            p = f["properties"]
            if p.get("osm_key") not in PHOTON_KEYS or not p.get("name"):
                continue
            k = (p.get("osm_type"), p.get("osm_id"))
            if k in seen:
                continue
            seen.add(k)
            lon, lat = f["geometry"]["coordinates"]
            els.append({"type": "node", "id": p.get("osm_id"), "lat": lat, "lon": lon,
                        "tags": {"name": p["name"], p["osm_key"]: p["osm_value"]}})
        time.sleep(1)
    # The same kinds the Overpass query keeps.
    keep = {("place", v) for v in ("suburb", "neighbourhood", "quarter", "town", "square")} | {
        ("amenity", v) for v in ("hospital", "university", "ferry_terminal", "theatre")} | {
        ("tourism", v) for v in ("museum", "attraction")} | {("historic", v) for v in ("archaeological_site", "monument", "castle")} | {
        ("leisure", v) for v in ("park", "stadium", "marina")} | {("shop", "mall"), ("aeroway", "aerodrome"), ("natural", "beach")}
    j = {"elements": [x for x in els if any((k, v) in keep for k, v in x["tags"].items())]}
    for x in j["elements"]:
        if x["tags"].get("aeroway") == "aerodrome":
            x["tags"]["iata"] = ""  # kind_of only needs the key
    with open(path, "w", encoding="utf-8") as f:
        json.dump(j, f, ensure_ascii=False)
    return j


def kind_of(t):
    if t.get("aeroway") == "aerodrome":
        return "airport"
    if t.get("amenity") == "ferry_terminal":
        return "port"
    if t.get("amenity") == "hospital":
        return "hospital"
    if t.get("amenity") == "university":
        return "university"
    if t.get("shop") == "mall":
        return "mall"
    if t.get("leisure") == "stadium":
        return "stadium"
    if t.get("place") == "square":
        return "square"
    if t.get("place") in ("suburb", "town"):
        return t["place"]
    if t.get("place") in ("neighbourhood", "quarter"):
        return t["place"]
    if t.get("tourism") == "museum":
        return "museum"
    if t.get("leisure") in ("park", "marina", "water_park"):
        return "park"
    if t.get("natural") == "beach":
        return "beach"
    if t.get("amenity") in ("theatre", "concert_hall", "exhibition_centre", "conference_centre"):
        return "venue"
    return "landmark"


GREEK = re.compile("[Ͱ-Ͽἀ-῿]")
# A building or a ward of a hospital or a university, not the place people look for.
NOISE = re.compile(r"^(Κτίριο|Κτήριο|Τμήμα|Σχολή|Εργαστήριο|Αμφιθέατρο|Αίθουσα|Building|Πτέρυγα|Κλινική|Γραφεί|Βιβλιοθήκη|Φοιτητικ|Εστία)", re.I)


# A name that is only a kind («Πλατεία», «Πάρκο») tells nothing.
GENERIC = {fold(x) for x in ("Πλατεία", "Πάρκο", "Παραλία", "Μουσείο", "Γήπεδο", "Στάδιο", "Νοσοκομείο", "Λιμάνι", "Άλσος", "Square", "Park")}


def gr_name(t):
    n = t.get("name:el") or t.get("name") or ""
    return n.strip()


def entries(city, raw):
    out = []
    for e in raw.get("elements", []):
        t = e.get("tags", {})
        name = gr_name(t)
        if not name or len(name) > 70 or fold(name) in GENERIC:
            continue
        lat = e.get("lat") or (e.get("center") or {}).get("lat")
        lon = e.get("lon") or (e.get("center") or {}).get("lon")
        if lat is None or lon is None:
            continue
        kind = kind_of(t)
        if kind in ("hospital", "university") and NOISE.search(name):
            continue
        # Mostly Greek names: a Latin-only neighbourhood is usually a building or an estate.
        if kind in ("neighbourhood", "quarter", "square", "beach") and not GREEK.search(name):
            continue
        aliases = []
        for k in ("short_name", "alt_name", "old_name", "name:en"):
            for v in (t.get(k) or "").split(";"):
                v = v.strip()
                if v and fold(v) != fold(name) and v not in aliases and len(v) <= 50:
                    aliases.append(v)
        if t.get("iata"):
            aliases.append(t["iata"])
        if t.get("name") and t.get("name") != name and fold(t["name"]) not in (fold(a) for a in aliases):
            aliases.append(t["name"])
        weight = KINDS[kind][1] - (1 if t.get("wikidata") else 0) - (1 if t.get("wikipedia") else 0)
        out.append({"name": name, "kind": kind, "lat": lat, "lon": lon, "aliases": aliases[:4], "w": weight, "curated": False})
    return out


def dedupe(items):
    kept = []
    for it in sorted(items, key=lambda x: (not x["curated"], x["w"])):
        f = fold(it["name"])
        if it["kind"] == "port" and any(k["kind"] == "port" and dist_m((k["lat"], k["lon"]), (it["lat"], it["lon"])) < 1500 for k in kept):
            continue  # one harbour, one row (Rafina has a terminal per quay)
        dup = next((k for k in kept if fold(k["name"]) == f and dist_m((k["lat"], k["lon"]), (it["lat"], it["lon"])) < 1500), None)
        if dup:
            for a in it["aliases"]:
                if a not in dup["aliases"] and fold(a) != fold(dup["name"]):
                    dup["aliases"].append(a)
            continue
        kept.append(it)
    return kept


def apply_curated(city, items):
    for c, rx, aliases, fallback in CURATED:
        if c != city:
            continue
        r = re.compile(rx)
        hits = [it for it in items if r.search(it["name"]) or any(r.search(a) for a in it["aliases"])]
        if fallback:
            # The OSM place of that name near the fallback point; a name far away is another place.
            hits = [h for h in hits if dist_m((h["lat"], h["lon"]), fallback[2:]) < 8000] or hits[:0]
        if hits:
            h = min(hits, key=lambda x: x["w"])
            h["curated"] = True
            h["w"] = -3
            if fallback:
                h["kind"] = fallback[1]  # what people call it (ΚΠΙΣΝ is a «park» in OSM)
            h["aliases"] = aliases + [a for a in h["aliases"] if a not in aliases]
        elif fallback:
            name, kind, lat, lon = fallback
            print(f"  {city}: curated fallback {name}", file=sys.stderr)
            items.append({"name": name, "kind": kind, "lat": lat, "lon": lon, "aliases": list(aliases), "w": -3, "curated": True})


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--raw", default="/tmp/places_raw")
    ap.add_argument("--no-fetch", action="store_true", help="only the raw answers already cached")
    ap.add_argument("--out", default=os.path.join(os.path.dirname(__file__), "..", "assets", "places_el.json"))
    a = ap.parse_args()
    os.makedirs(a.raw, exist_ok=True)
    result = {}
    for city, box in CITIES.items():
        if a.no_fetch and not os.path.exists(os.path.join(a.raw, f"{city}.json")):
            raw = {"elements": []}
        else:
            raw = fetch(city, box, a.raw)
        items = entries(city, raw)
        apply_curated(city, items)
        items = dedupe(items)
        s, w, n, e = box
        items = [it for it in items if s <= it["lat"] <= n and w <= it["lon"] <= e]
        # The most important kinds first; within one, the nearest to the centre (Kolonaki before a far suburb's quarter).
        c = centre_of(city)
        items.sort(key=lambda x: (x["w"], dist_m(c, (x["lat"], x["lon"])) // 2000, fold(x["name"])))
        items = items[: CAP.get(city, CAP_OTHER)]
        rows = []
        for it in items:
            row = [it["name"], KINDS[it["kind"]][0], round(it["lat"], 5), round(it["lon"], 5)]
            aliases = it["aliases"][:5] if it["curated"] else it["aliases"][:2]
            if aliases:
                row.append(aliases)
            rows.append(row)
        result[city] = rows
        print(f"{city}: {len(rows)}", file=sys.stderr)
    with open(a.out, "w", encoding="utf-8") as f:
        json.dump(result, f, ensure_ascii=False, separators=(",", ":"))
    print(f"wrote {a.out}: {os.path.getsize(a.out)} bytes", file=sys.stderr)


if __name__ == "__main__":
    main()
