import json, subprocess, sys, time
F = [("Dune", "Dune", 2021), ("Ayla", "Ayla: The Daughter of War", 2017), ("Kış Uykusu", "Kış Uykusu", 2014), ("Piyano", "The Piano", 1993),
     ("Alacakaranlık Efsanesi: Tutulma", "The Twilight Saga: Eclipse", 2010), ("Moana", "Moana", 2016), ("Mulan", "Mulan", 2020), ("Biz", "Us", 2019),
     ("O", "It", 2017), ("Yukarı Bak", "Up", 2009), ("Aşk", "Her", 2013), ("Joker", "Joker", 2019), ("Parazit", "기생충", 2019), ("Arabalar", "Cars", 2006),
     ("Karlar Ülkesi", "Frozen", 2013), ("Yedi", "Se7en", 1995), ("Saatler", "The Hours", 2002), ("Avatar", "Avatar", 2009), ("Gladyatör", "Gladiator", 2000),
     ("Ters Yüz", "Inside Out", 2015), ("Oyuncak Hikayesi 3", "Toy Story 3", 2010), ("Çığlık", "Scream", 2022), ("Recep İvedik", "Recep İvedik", 2008),
     ("Organize İşler", "Organize İşler", 2005), ("Kelebeğin Rüyası", "Kelebeğin Rüyası", 2013), ("G.O.R.A.", "G.O.R.A.", 2004), ("Batı Cephesinde Yeni Bir Şey Yok", "Im Westen nichts Neues", 2022),
     ("Her Şey Her Yerde Aynı Anda", "Everything Everywhere All at Once", 2022), ("1917", "1917", 2019), ("Dune: Çöl Gezegeni Bölüm İki", "Dune: Part Two", 2024)]
S = [("Dark", "Dark", 2017), ("You", "You", 2018), ("From", "From", 2022), ("Breaking Bad", "Breaking Bad", 2008), ("The Last of Us", "The Last of Us", 2023),
     ("The Crown", "The Crown", 2016), ("Kurtlar Vadisi", "Kurtlar Vadisi", 2003), ("Leyla ile Mecnun", "Leyla ile Mecnun", 2011), ("Behzat Ç.", "Behzat Ç.", 2010),
     ("Severance", "Severance", 2022), ("The Office", "The Office", 2005), ("Lost", "Lost", 2004), ("Çernobil", "Chernobyl", 2019), ("1899", "1899", 2022), ("Gibi", "Gibi", 2021), ("Şahsiyet", "Şahsiyet", 2018)]
out = []
def ara(q):
    for _ in range(2):
        r = subprocess.run(["yt-dlp", "--dump-json", "--flat-playlist", "--no-warnings", "--skip-download", "--", f"ytsearch6:{q}"], capture_output=True, text=True)
        if r.stdout.strip(): break
        print("BOŞ", q, r.stderr[-200:]); time.sleep(5)
    l = [json.loads(x) for x in r.stdout.splitlines() if x.strip()]
    return [{"id": x.get("id"), "title": x.get("title"), "duration": x.get("duration"), "views": x.get("view_count"), "channel": x.get("channel")} for x in l]
for tv, L in ((False, F), (True, S)):
    for name, orig, year in L:
        n0 = orig if orig != name else name
        for q in (f"{n0} {year} official trailer", f"{name} {'dizi' if tv else 'film'} fragman"):
            out.append({"kind": "trailer", "tv": tv, "name": name, "orig": orig, "year": year, "q": q, "r": ara(q)})
        suf = ("opening theme", "main title theme", "jenerik müziği") if tv else ("main theme", "soundtrack main title")
        for s in suf:
            q = f"{n0} {'' if tv else year} {s}".replace("  ", " ")
            out.append({"kind": "theme", "tv": tv, "name": name, "orig": orig, "year": year, "q": q, "r": ara(q)})
        print(name, len(out), flush=True)
json.dump(out, open("sonuc.json", "w"), ensure_ascii=False, indent=1)
print("sorgu:", len(out), "sonuç:", sum(len(x["r"]) for x in out))
