"""Gerçek ilanlar.json'u bir profile göre değerlendirir ve doğrulaması gereken
ilanları listeler. Kurallar uygulamadaki uygunluk_servisi.dart ile aynıdır.

Kullanım (örnek):
  python scraper/denetim.py --ogrenim lise --cinsiyet erkek --dogum 2000 \
      --puan P94=72 --belge "Sürücü belgesi (B)"
"""
import argparse
import json
import sys
from datetime import date
from pathlib import Path

STANDART_TUR = {"lise": "P94", "onlisans": "P93", "lisans": "P3"}
YUKSEK = {"onlisans", "lisans", "yuksekLisans"}
OGRENIM_AD = {"ilkogretim": "İlköğretim", "lise": "Lise", "onlisans": "Önlisans",
              "lisans": "Lisans", "yuksekLisans": "Yüksek lisans"}


def _tek(i: dict, p: dict):
    """-> (durum, [nedenler]); durum: 'uygun' | 'kontrol' | 'degil'"""
    if i.get("kpss_disi"):
        return "kontrol", ["KPSS ile alım yapılmıyor: başvuru şartlarını ilandan kontrol et"]

    belirsiz = []
    ogr = i.get("ogrenimler") or []
    if not ogr:
        belirsiz.append("Öğrenim şartı ilanda net değil")
    elif p["ogrenim"] not in ogr:
        return "degil", ["Öğrenim durumu uygun değil"]

    if i.get("bolum_sarti"):
        if not any(b in p["belgeler"] for b in (i.get("bolum_alternatifi_belge") or [])):
            belirsiz.append("Bölüm/alan şartı olabilir, şart metnini oku")

    if i.get("ek_sartlar"):
        belirsiz.append("Ek şart: " + ", ".join(i["ek_sartlar"]))

    turler = i.get("kpss_turleri") or ([i["kpss_turu"]] if i.get("kpss_turu") else [])
    if not turler:
        belirsiz.append("KPSS puan türü belirsiz")
    else:
        aranacak = turler
        bekl = STANDART_TUR.get(p["ogrenim"])
        if len(turler) > 1 and bekl in turler:
            aranacak = [bekl]
        sahip = [t for t in aranacak if t in p["puanlar"]]
        if not sahip:
            return "degil", [f"{' / '.join(aranacak)} puanın yok"]
        taban = i.get("taban_puan")
        if taban is None:
            belirsiz.append("Taban puan belirsiz")
        else:
            en_iyi = max(p["puanlar"][t] for t in sahip)
            if en_iyi < taban:
                return "degil", [f"Puanın {taban - en_iyi:.2f} eksik"]

    cs = i.get("cinsiyet_sarti")
    if cs is None:
        belirsiz.append("Cinsiyet şartı belirsiz")
    elif cs != "farketmez" and cs != p["cinsiyet"]:
        return "degil", ["Cinsiyet şartı uymuyor"]

    sinir = i.get("en_erken_dogum_yili")
    if sinir:
        if p["dogum"] is None:
            belirsiz.append(f"Yaş sınırı var ({sinir} ve sonrası), doğum yılını ekle")
        elif p["dogum"] < sinir:
            return "degil", [f"Yaş sınırı: {sinir} ve sonrası doğumlular"]

    esik = i.get("boy_min_erkek") if p["cinsiyet"] == "erkek" else i.get("boy_min_kadin")
    if esik:
        if p.get("boy") is None:
            belirsiz.append(f"Boy şartı var (en az {esik} cm), boyunu ekle")
        elif p["boy"] < esik:
            if not i.get("kadro_cesitli"):
                return "degil", [f"Boy şartı: en az {esik} cm"]
            belirsiz.append(f"Bazı kadrolar için boy şartı: en az {esik} cm")

    sure = i.get("ehliyet_suresi_yil")
    if sure:
        if p.get("ehliyet") is None:
            belirsiz.append(f"Belgeyi en az {sure} yıldır taşımalısın, ehliyet tarihini ekle")
        else:
            ref = date.fromisoformat(i["son_basvuru"]) if i.get("son_basvuru") else date.today()
            if (ref - p["ehliyet"]).days / 365.25 < sure:
                if not i.get("kadro_cesitli"):
                    return "degil", [f"Belgeyi en az {sure} yıldır taşımalısın"]
                belirsiz.append(f"Bazı kadrolar için belgeyi en az {sure} yıldır taşımak")

    eksik = [s for s in (i.get("sertifika_sartlari") or []) if s not in p["belgeler"]]
    if eksik:
        return "degil", [f"Eksik belge: {', '.join(eksik)}"]

    if i.get("kadro_cesitli"):
        belirsiz.append("Şartlar kadroya göre değişiyor, resmî ilanı kontrol et")
        yok = [s for s in (i.get("sertifika_ipucu") or []) if s not in p["belgeler"]]
        if yok:
            belirsiz.append("Bazı kadrolar için: " + ", ".join(yok))
    if i.get("durum") == "duzeltme":
        belirsiz.append("Düzeltme ilanı: güncel şartları resmî ilandan kontrol et")

    return ("kontrol", belirsiz) if belirsiz else ("uygun", [])


def _kadro_ilani(i: dict, k: dict) -> dict:
    """İlanın ortak bilgilerini kadronun kendi şartlarıyla birleştirir."""
    e = {a: i.get(a) for a in ("kpss_disi", "durum", "son_basvuru", "kpss_turu",
                               "kpss_turleri", "taban_puan", "ogrenimler", "en_erken_dogum_yili")}
    e.update(sertifika_sartlari=k["sertifika_sartlari"], sertifika_ipucu=[],
             ek_sartlar=k["ek_sartlar"], bolum_sarti=k["bolum_sarti"],
             bolum_alternatifi_belge=k["bolum_alternatifi_belge"],
             cinsiyet_sarti=k["cinsiyet_sarti"], boy_min_erkek=k["boy_min_erkek"],
             boy_min_kadin=k["boy_min_kadin"], ehliyet_suresi_yil=k["ehliyet_suresi_yil"],
             kadro_cesitli=False)
    if k["ogrenimler"]:
        e["ogrenimler"] = k["ogrenimler"]
    if k["kpss_turleri"]:
        e["kpss_turleri"], e["kpss_turu"] = k["kpss_turleri"], None
    if k["taban_puan"] is not None:
        e["taban_puan"] = k["taban_puan"]
    if k["en_erken_dogum_yili"]:
        e["en_erken_dogum_yili"] = k["en_erken_dogum_yili"]
    return e


def _adlar(adlar: list, en_fazla: int = 4) -> str:
    return ", ".join(adlar[:en_fazla]) + (f" (+{len(adlar) - en_fazla})" if len(adlar) > en_fazla else "")


def degerlendir(i: dict, p: dict):
    """Birden fazla kadrosu olan ilanlarda her kadro ayrı değerlendirilir."""
    kadrolar = i.get("kadrolar") or []
    if i.get("kpss_disi") or not kadrolar:
        return _tek(i, p)
    sonuc = [(k["unvan"], *_tek(_kadro_ilani(i, k), p)) for k in kadrolar]
    uygun = [u for u, d, n in sonuc if d == "uygun"]
    if uygun:
        return "uygun", ["Sana uygun kadro: " + _adlar(uygun)]
    kontrol = [u for u, d, n in sonuc if d == "kontrol"]
    if kontrol:
        return "kontrol", ["Şartları belirsiz kadrolar: " + _adlar(kontrol)]
    # Hepsi uygun değil: öğrenimi tutmayan kadrolar kullanıcıyla ilgisiz, onları say
    ilgili = [(u, n) for u, d, n in sonuc if n and n[0] != "Öğrenim durumu uygun değil"]
    if not ilgili:
        return "degil", ["Öğrenim durumu uygun değil"]
    nedenler = {n[0] for _, n in ilgili}
    if len(nedenler) == 1:
        return "degil", [next(iter(nedenler))]
    return "kontrol", ["Hiçbir kadro tam eşleşmedi, ilanı kontrol et"]


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    a = argparse.ArgumentParser()
    a.add_argument("--ogrenim", required=True, choices=list(OGRENIM_AD))
    a.add_argument("--cinsiyet", required=True, choices=["erkek", "kadin"])
    a.add_argument("--dogum", type=int)
    a.add_argument("--boy", type=int, help="cm")
    a.add_argument("--ehliyet", help="B ehliyet alış tarihi, YYYY-AA-GG")
    a.add_argument("--puan", action="append", default=[], help="örn. P94=72")
    a.add_argument("--belge", action="append", default=[])
    a.add_argument("--dosya", default=str(Path(__file__).parent.parent / "assets" / "ilanlar.json"))
    args = a.parse_args()

    profil = {
        "ogrenim": args.ogrenim, "cinsiyet": args.cinsiyet, "dogum": args.dogum,
        "boy": args.boy, "ehliyet": date.fromisoformat(args.ehliyet) if args.ehliyet else None,
        "puanlar": {k.upper(): float(v.replace(",", ".")) for k, v in (x.split("=") for x in args.puan)},
        "belgeler": set(args.belge),
    }
    veri = json.loads(Path(args.dosya).read_text(encoding="utf-8"))
    sonuc = [(i, *degerlendir(i, profil)) for i in veri]

    sayim = {d: sum(1 for _, x, _ in sonuc if x == d) for d in ("uygun", "kontrol", "degil")}
    print(f"Profil: {OGRENIM_AD[args.ogrenim]}, {args.cinsiyet}, doğum {args.dogum}, puanlar {profil['puanlar']}")
    print(f"Toplam {len(veri)} ilan -> Uygun {sayim['uygun']}, Kontrol et {sayim['kontrol']}, Uygun değil {sayim['degil']}\n")

    def yaz(baslik, filtre):
        satirlar = [(i, n) for i, d, n in sonuc if filtre(i, d, n)]
        print(f"=== {baslik} ({len(satirlar)}) ===")
        for i, n in satirlar:
            print(f"- {i['kurum'][:34]} | {i['baslik'][:40]} | {'; '.join(n) or '-'}")
        print()

    yaz("1) UYGUN: bunları PDF ile tek tek doğrula", lambda i, d, n: d == "uygun")
    yaz("2) UYGUN DEĞİL, öğrenim/KPSS dışı bir nedenle: gizlenen ilanlar, doğrula",
        lambda i, d, n: d == "degil" and n and not n[0].startswith(("Öğrenim durumu", "KPSS ile alım")))
    yaz("3) Kontrol et (bilgi için)", lambda i, d, n: d == "kontrol")
    ogr_degil = sum(1 for _, d, n in sonuc if d == "degil" and n and n[0].startswith("Öğrenim durumu"))
    kdisi = sum(1 for _, d, n in sonuc if d == "kontrol" and n and n[0].startswith("KPSS ile alım"))
    print(f"(Ayrıca öğrenim uymadığı için {ogr_degil} ilan gizli. Kontrol et grubundaki {kdisi} ilan KPSS dışı.)")


if __name__ == "__main__":
    main()