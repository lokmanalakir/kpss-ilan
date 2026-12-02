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
  UygunlukSonucu kontrol(Ilan ilan, Profil p) {
    // KPSS ile alım yapılmayan ilanlar (kura, kurumun kendi sınavı vb.)
    if (ilan.kpssDisi) {
      return const UygunlukSonucu(Uygunluk.uygunDegil,
          ['KPSS ile alım yapılmıyor (özel şart ya da kura usulü)']);
    }

    final belirsiz = <String>[];

    // Öğrenim
    if (ilan.ogrenimler.isEmpty) {
      belirsiz.add('Öğrenim şartı ilanda net değil');
    } else if (!ilan.ogrenimler.contains(p.ogrenim)) {
      return const UygunlukSonucu(
          Uygunluk.uygunDegil, ['Öğrenim durumu uygun değil']);
    }

    // KPSS türü ve puanı
    final turler = ilan.aranan;
    if (turler.isEmpty) {
      belirsiz.add('KPSS puan türü belirsiz');
    } else {
      final sahip = turler.where(p.kpssPuanlari.containsKey).toList();
      if (sahip.isEmpty) {
        return UygunlukSonucu(
            Uygunluk.uygunDegil, ['${turler.join(' / ')} puanın yok']);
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