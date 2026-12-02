import json
from collections import Counter
from pathlib import Path

KOK = Path(__file__).parent.parent / "assets"
veri = json.loads((KOK / "ilanlar.json").read_text(encoding="utf-8"))
dis_yol = KOK / "disarida.json"
dis = json.loads(dis_yol.read_text(encoding="utf-8")) if dis_yol.exists() else []


def sart_var(i):
    return bool(i["ogrenimler"] or i["kpss_turu"])


sartli = [i for i in veri if sart_var(i)]
kdisi = [i for i in veri if not sart_var(i) and i.get("kpss_disi")]
belirsiz = [i for i in veri if not sart_var(i) and not i.get("kpss_disi")]

print("Uygulamadaki ilan:", len(veri))
print("Dışarıdaki ilan:", len(dis), dict(Counter(d["kategori"] for d in dis)))
print("Şartı çıkan:", len(sartli))
print("KPSS dışı:", len(kdisi))
print("Belirsiz (Kontrol et):", len(belirsiz))
print("KPSS türleri:", dict(Counter(i["kpss_turu"] for i in sartli)))

print("\n=== ŞARTI ÇIKAN İLANLAR (doğruluğu kontrol et) ===")
for i in sartli:
    print(
        f"{i['kurum'][:26]:26} | {i['baslik'][:32]:32} | "
        f"{','.join(i['ogrenimler']) or '-':10} | {i['kpss_turu'] or '-':4} | "
        f"{i['taban_puan'] or '-'} | {i['cinsiyet_sarti'] or '-'}"
    )

print("\n=== KPSS DIŞI ===")
for i in kdisi:
    print(" -", i["kurum"], "|", i["baslik"][:50])

print("\n=== BELİRSİZ ===")
for i in belirsiz:
    print(" -", i["kurum"], "|", i["baslik"][:50], "|", i.get("durum"))