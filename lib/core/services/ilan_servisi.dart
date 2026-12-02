import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/ilan.dart';

class IlanSonucu {
  final List<Ilan> ilanlar;

  /// 'internet' = güncel, 'onbellek' = son indirilen kopya, 'yedek' = uygulamayla gelen
  final String kaynak;
  final DateTime? guncelleme;
  const IlanSonucu(this.ilanlar, this.kaynak, this.guncelleme);
}

class IlanServisi {
  // KULLANICI ve REPO'yu kendi GitHub bilgilerinle değiştir.
  static const adres =
      'https://raw.githubusercontent.com/KULLANICI/REPO/main/assets/ilanlar.json';

  static const _onbellekAnahtari = 'ilanlar_onbellek_v1';
  static const _zamanAnahtari = 'ilanlar_zaman_v1';

  Future<IlanSonucu> yukle() async {
    final sp = await SharedPreferences.getInstance();

    // 1) İnternetten
    try {
      final r = await http
          .get(Uri.parse(adres))
          .timeout(const Duration(seconds: 15));
      if (r.statusCode == 200) {
        final govde = utf8.decode(r.bodyBytes);
        final liste = _coz(govde); // geçersiz ya da boşsa hata fırlatır
        final simdi = DateTime.now();
        await sp.setString(_onbellekAnahtari, govde);
        await sp.setString(_zamanAnahtari, simdi.toIso8601String());
        return IlanSonucu(liste, 'internet', simdi);
      }
    } catch (_) {
      // internet yok ya da dosya bozuk: sıradaki kaynağa geç
    }

    // 2) Son indirilen kopya
    final onbellek = sp.getString(_onbellekAnahtari);
    if (onbellek != null) {
      try {
        return IlanSonucu(_coz(onbellek), 'onbellek',
            DateTime.tryParse(sp.getString(_zamanAnahtari) ?? ''));
      } catch (_) {}
    }

    // 3) Uygulamayla gelen yedek
    final yedek = await rootBundle.loadString('assets/ilanlar.json');
    return IlanSonucu(_coz(yedek), 'yedek', null);
  }

  /// Boş liste "veri yok" demektir (scraper bozulmuş olabilir), kabul etmiyoruz.
  List<Ilan> _coz(String metin) {
    final liste = (jsonDecode(metin) as List)
        .map((e) => Ilan.fromJson(e as Map<String, dynamic>))
        .toList();
    if (liste.isEmpty) throw const FormatException('boş liste');
    return liste;
  }
}