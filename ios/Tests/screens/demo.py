"""Writes the invented songs, covers, lyrics and library used for the README's screenshots.
Usage: demo.py <out dir>. Nothing here is a real song, artist or cover."""
import base64, datetime, json, os, random, sys
from urllib.parse import quote
out = os.path.abspath(sys.argv[1]); here = os.path.dirname(os.path.abspath(__file__))
os.makedirs(out, exist_ok=True)
SONGS = [("Midnight Drive", "Neon Harbor", 214), ("Slow Burn", "The Quiet Hours", 243), ("Paper Planes at Dusk", "Lila Moreno", 198),
         ("Golden Hour Radio", "Sunday Static", 221), ("Wildflower Lane", "Mira & the Tides", 205), ("City Lights Hum", "Neon Harbor", 232),
         ("Saltwater", "Mira & the Tides", 187), ("Glass Garden", "Lila Moreno", 226), ("Northbound", "Sunday Static", 240), ("Velvet Static", "The Quiet Hours", 209)]
cover = lambda i: "file://" + quote(os.path.join(here, "covers", f"{i % 10}.jpg"))
raw = lambda i: dict(videoId=f"demo000000{i}", title=SONGS[i][0], artists=[SONGS[i][1]], duration=f"{SONGS[i][2]//60}:{SONGS[i][2]%60:02d}", thumbnail=cover(i), album="Demo", video=False)
track = lambda i: dict(id=f"demo000000{i}", title=SONGS[i][0], artist=SONGS[i][1], seconds=SONGS[i][2], thumbnail=cover(i))
coll = lambda kind, n, title, sub, i: dict(kind=kind, id=f"{kind}{n}", title=title, subtitle=sub, thumbnail=cover(i))
turn = lambda k: [raw((i + k) % 10) for i in range(10)]
def save(name, x): json.dump(x, open(os.path.join(out, name + ".json"), "w"))

save("home", [dict(title="Quick picks", items=turn(0))])
save("radio", turn(3)); save("trending", turn(4)); save("mix", turn(5))
save("explore", dict(newReleases=[coll("album", 1, "Afterglow", "Neon Harbor", 0), coll("album", 2, "Tidelines", "Mira & the Tides", 4), coll("album", 3, "Small Hours", "The Quiet Hours", 1)],
     moods=[dict(section="Moods & moments", items=[dict(title=t, params=t) for t in ("Chill", "Commute", "Energize", "Focus")])]))
save("charts", dict(playlists=[coll("playlist", i, t, "Chart", i + 5) for i, t in enumerate(("Top 100", "Rising", "Indie 50"))],
     artists=[coll("artist", i, a, "", i) for i, a in enumerate(("Neon Harbor", "The Quiet Hours", "Lila Moreno", "Sunday Static"))]))
for k, g in enumerate(("lofi", "synthwave", "indiefolk", "deepfocus")): save("genre_" + g, dict(songs=turn(k * 2), playlists=[]))
save("genre", dict(songs=turn(1), playlists=[]))
LINES = ["Engine low and the radio on", "Every window a little gold", "We left the map on the kitchen floor", "And took the road that we were told", "Goes nowhere, goes nowhere",
         "Midnight drive, don't slow down", "Chasing the hum of a sleeping town", "Hold my hand on the longest mile", "Morning can wait for a while", "", "Streetlights counting out the time"]
save("lyrics", dict(lyrics="\n".join(LINES), hasTimestamps=True, source="Demo lyrics", lines=[dict(text=t, start=50 + 4.5 * i, end=54.5 + 4.5 * i) for i, t in enumerate(LINES)]))

random.seed(7)
now = datetime.datetime.now(); epoch = datetime.datetime(2001, 1, 1)
plays = []
for day in range(9):
    for _ in range(random.randint(8, 17)):
        i = random.choice([0, 0, 0, 1, 2, 3, 4, 5, 5, 6, 7, 8, 9]); h = random.choice([8, 9, 13, 17, 18, 19, 20, 20, 21, 21, 22])
        at = (now - datetime.timedelta(days=day)).replace(hour=h, minute=random.randint(0, 59))
        if at > now: at = now - datetime.timedelta(minutes=random.randint(5, 200))
        t = track(i); plays.append(dict(id=t["id"], title=t["title"], artist=t["artist"], at=(at - epoch).total_seconds(), secs=t["seconds"]))
plays.sort(key=lambda p: p["at"])
save("library", dict(likes=[track(i) for i in (0, 2, 4, 5, 7, 8)], history=[track(i) for i in (3, 0, 6, 1, 4, 9, 2)], plays=plays, dislikes=[],
     playlists=[dict(id=f"00000000-0000-0000-0000-00000000000{n}", name=t, tracks=[track((i + n) % 10) for i in range(c)]) for n, (t, c) in enumerate((("Road trip", 9), ("Focus", 7), ("Late night", 5)))],
     saved=[coll("album", 1, "Afterglow", "Neon Harbor", 0), coll("artist", 2, "Lila Moreno", "", 2)]))
save("lastPlayback", dict(queue=[track(i) for i in range(10)], index=0, elapsed=78))
save("recentPages", [coll("album", 1, "Afterglow", "Neon Harbor", 5), coll("playlist", 2, "Rainy windows", "Demo", 8), coll("album", 3, "Tidelines", "Mira & the Tides", 4), coll("album", 4, "Small Hours", "The Quiet Hours", 1)])
