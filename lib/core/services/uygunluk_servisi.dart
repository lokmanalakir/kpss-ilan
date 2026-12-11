import '../models/ilan.dart';
import '../models/profil.dart';

enum Uygunluk { uygun, kontrolEt, uygunDegil }

class UygunlukSonucu {
  final Uygunluk durum;
  final List<String> nedenler;
  const UygunlukSonucu(this.durum, this.nedenler);
}

/// Kural: bilgi eksikse ilan gizlenmez ("Kontrol et"). "Uygun değil" sadece
/// ilanın bildirdiği bir şart profille kesin olarak çelişiyorsa verilir.
class UygunlukServisi {
  static const Map<Ogrenim, String> _standartTur = {
    Ogrenim.lise: 'P94',
    Ogrenim.onlisans: 'P93',
    Ogrenim.lisans: 'P3',
  };

  /// İlanın her kadrosunu ayrı ayrı değerlendirir (kadro bazlı ilanlarda).
  List<({Kadro kadro, UygunlukSonucu sonuc})> kadroSonuclari(
          Ilan ilan, Profil p) =>
      [
        for (final k in ilan.kadrolar)
          (kadro: k, sonuc: _tek(ilan.kadroIlani(k), p)),
      ];

  static String _adlar(List<String> adlar, [int enFazla = 4]) {
    final ilk = adlar.take(enFazla).join(', ');
    return adlar.length > enFazla ? '$ilk (+${adlar.length - enFazla})' : ilk;
  }

  /// [seviye] verilirse (öğrenim düğmesi seçiliyken), kadro bazlı ilanlarda
  /// yalnızca o düzeydeki kadrolar değerlendirilir.
  UygunlukSonucu kontrol(Ilan ilan, Profil p, {Ogrenim? seviye}) {
    if (ilan.kpssDisi || ilan.kadrolar.isEmpty) return _tek(ilan, p);

    var sonuclar = kadroSonuclari(ilan, p);
    if (seviye != null) {
      final kapsam = sonuclar
          .where((s) => s.kadro.ogrenimler.contains(seviye))
          .toList();
      if (kapsam.isNotEmpty) sonuclar = kapsam;
    }
    final uygun = [
      for (final s in sonuclar)
        if (s.sonuc.durum == Uygunluk.uygun) s.kadro.unvan
    ];
    if (uygun.isNotEmpty) {
      return UygunlukSonucu(
          Uygunluk.uygun, ['Sana uygun kadro: ${_adlar(uygun)}']);
    }
    final kontrol = [
      for (final s in sonuclar)
        if (s.sonuc.durum == Uygunluk.kontrolEt) s.kadro.unvan
    ];
    if (kontrol.isNotEmpty) {
      return UygunlukSonucu(Uygunluk.kontrolEt,
          ['Şartları belirsiz kadrolar: ${_adlar(kontrol)}']);
    }
    // Hepsi uygun değil: öğrenimi tutmayan kadrolar kullanıcıyla ilgisiz
    final ilgili = [
      for (final s in sonuclar)
        if (s.sonuc.nedenler.isNotEmpty &&
            s.sonuc.nedenler.first != 'Öğrenim durumu uygun değil')
          s.sonuc.nedenler.first
    ];
    if (ilgili.isEmpty) {
      return const UygunlukSonucu(
          Uygunluk.uygunDegil, ['Öğrenim durumu uygun değil']);
    }
    if (ilgili.toSet().length == 1) {
      return UygunlukSonucu(Uygunluk.uygunDegil, [ilgili.first]);
    }
    return const UygunlukSonucu(
        Uygunluk.kontrolEt, ['Hiçbir kadro tam eşleşmedi, ilanı kontrol et']);
  }

  UygunlukSonucu _tek(Ilan ilan, Profil p) {
    // KPSS ile alım yapılmayan ilanlar (kura, kurumun kendi sınavı vb.)
    // KPSS ile alım yapılmayan ilanları (işçi alımı, uzman erbaş, kurum sınavı)
    // gizleme: şartlarını biz okuyamıyoruz, kullanıcı ilandan kontrol etsin.
    if (ilan.kpssDisi) {
      return const UygunlukSonucu(Uygunluk.kontrolEt, [
        'KPSS ile alım yapılmıyor: başvuru şartlarını ilandan kontrol et'
      ]);
    }

    final belirsiz = <String>[];

    // Öğrenim
    if (ilan.ogrenimler.isEmpty) {
      belirsiz.add('Öğrenim şartı ilanda net değil');
    } else if (!ilan.ogrenimler.contains(p.ogrenim)) {
      return const UygunlukSonucu(
          Uygunluk.uygunDegil, ['Öğrenim durumu uygun değil']);
    }

    // Bölüm / program şartı: biz kontrol edemiyoruz
    if (ilan.bolumSarti &&
        !ilan.bolumAlternatifiBelge.any(p.sertifikalar.contains)) {
      belirsiz.add('Bölüm/alan şartı olabilir, şart metnini oku');
    }

    // Profilde karşılığı olmayan ek şartlar (belge süresi, deneyim, boy/kilo)
    if (ilan.ekSartlar.isNotEmpty) {
      belirsiz.add('Ek şart: ${ilan.ekSartlar.join(', ')}');
    }

    // KPSS türü ve puanı
    final turler = ilan.aranan;
    if (turler.isEmpty) {
      belirsiz.add('KPSS puan türü belirsiz');
    } else {
      // İlan birden fazla tür listeliyorsa ve öğrenim düzeyinin standart
      // türü listede varsa o türü ara (lise: P94, önlisans: P93, lisans: P3).
      var aranacak = turler;
      final beklenen = _standartTur[p.ogrenim];
      if (turler.length > 1 && beklenen != null && turler.contains(beklenen)) {
        aranacak = [beklenen];
      }
      final sahip = aranacak.where(p.kpssPuanlari.containsKey).toList();
      if (sahip.isEmpty) {
        return UygunlukSonucu(
            Uygunluk.uygunDegil, ['${aranacak.join(' / ')} puanın yok']);
      }
      final taban = ilan.tabanPuan;
      if (taban == null) {
        belirsiz.add('Taban puan belirsiz');
      } else {
        var enIyi = p.kpssPuanlari[sahip.first]!;
        for (final t in sahip) {
          final v = p.kpssPuanlari[t]!;
          if (v > enIyi) enIyi = v;
        }
        if (enIyi < taban) {
          final fark = (taban - enIyi).toStringAsFixed(2);
          return UygunlukSonucu(Uygunluk.uygunDegil, ['Puanın $fark eksik']);
        }
      }
    }

    // Cinsiyet
    final cs = ilan.cinsiyetSarti;
    if (cs == null) {
      belirsiz.add('Cinsiyet şartı belirsiz');
    } else if (cs != CinsiyetSarti.farketmez && cs.name != p.cinsiyet.name) {
      return const UygunlukSonucu(
          Uygunluk.uygunDegil, ['Cinsiyet şartı uymuyor']);
    }

    // Yaş (doğum yılı)
    final sinir = ilan.enErkenDogumYili;
    if (sinir != null) {
      if (p.dogumYili == null) {
        belirsiz.add('Yaş sınırı var ($sinir ve sonrası doğumlu), '
            'doğum yılını profile ekle');
      } else if (p.dogumYili! < sinir) {
        return UygunlukSonucu(Uygunluk.uygunDegil,
            ['Yaş sınırı: $sinir ve sonrası doğumlular başvurabilir']);
      }
    }

    // Boy
    final boyEsigi = p.cinsiyet == Cinsiyet.erkek
        ? ilan.boyMinErkek
        : ilan.boyMinKadin;
    if (boyEsigi != null) {
      if (p.boy == null) {
        belirsiz.add('Boy şartı var (en az $boyEsigi cm), boyunu profile ekle');
      } else if (p.boy! < boyEsigi) {
        if (!ilan.kadroCesitli) {
          return UygunlukSonucu(
              Uygunluk.uygunDegil, ['Boy şartı: en az $boyEsigi cm']);
        }
        belirsiz.add('Bazı kadrolar için boy şartı: en az $boyEsigi cm');
      }
    }

    // Belge süresi (örn. ehliyeti en az 3 yıldır taşımak)
    final sure = ilan.ehliyetSuresiYil;
    if (sure != null) {
      final t = p.ehliyetTarihi;
      if (t == null) {
        belirsiz.add('Belgeyi en az $sure yıldır taşımalısın, '
            'ehliyet tarihini profile ekle');
      } else {
        final ref = ilan.sonBasvuru ?? DateTime.now();
        final yil = ref.difference(t).inDays / 365.25;
        if (yil < sure) {
          if (!ilan.kadroCesitli) {
            return UygunlukSonucu(Uygunluk.uygunDegil,
                ['Belgeyi en az $sure yıldır taşımalısın']);
          }
          belirsiz.add('Bazı kadrolar için belgeyi en az $sure yıldır taşımak');
        }
      }
    }

    // Sertifika / belge (zorunlu olanlar)
    final eksik = ilan.sertifikaSartlari
        .where((s) => !p.sertifikalar.contains(s))
        .toList();
    if (eksik.isNotEmpty) {
      return UygunlukSonucu(
          Uygunluk.uygunDegil, ['Eksik belge: ${eksik.join(', ')}']);
    }

    // Kadrolara göre değişen şartlar: kesin "uygun" denemez
    if (ilan.kadroCesitli) {
      belirsiz.add('Şartlar kadroya göre değişiyor, resmî ilanı kontrol et');
      final yok = ilan.sertifikaIpucu
          .where((s) => !p.sertifikalar.contains(s))
          .toList();
      if (yok.isNotEmpty) {
        belirsiz.add('Bazı kadrolar için: ${yok.join(', ')}');
      }
    }

    if (ilan.durum == 'duzeltme') {
      belirsiz.add('Düzeltme ilanı: güncel şartları resmî ilandan kontrol et');
    }

    if (belirsiz.isNotEmpty) {
      return UygunlukSonucu(Uygunluk.kontrolEt, belirsiz);
    }
    return const UygunlukSonucu(Uygunluk.uygun, []);
  }
}