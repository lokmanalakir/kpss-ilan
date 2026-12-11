import 'dart:convert';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/ilan.dart';

class IlanSonucu {
  final List<Ilan> ilanlar;

  /// 'internet' = güncel, 'onbellek' = son indirilen kopya, 'yedek' = uygulamayla gelen
  final String kaynak;

  /// Listenin cihaza indirildiği an
  final DateTime? guncelleme;

  /// Tarayıcının (scraper) siteyi en son kontrol ettiği an
  final DateTime? veriZamani;

  const IlanSonucu(this.ilanlar, this.kaynak, this.guncelleme,
      [this.veriZamani]);
}

class IlanServisi {
  static const _kok =
      'https://raw.githubusercontent.com/lokmanalakir/kpss-ilan/main/assets/';
  static const adres = '${_kok}ilanlar.json';
  static const metaAdres = '${_kok}meta.json';

  static const _onbellekAnahtari = 'ilanlar_onbellek_v1';
  static const _zamanAnahtari = 'ilanlar_zaman_v1';
  static const _veriAnahtari = 'ilanlar_veri_zamani_v1';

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
        final veri = await _metaOku();
        await sp.setString(_onbellekAnahtari, govde);
        await sp.setString(_zamanAnahtari, simdi.toIso8601String());
        if (veri != null) {
          await sp.setString(_veriAnahtari, veri.toIso8601String());
        } else {
          await sp.remove(_veriAnahtari);
        }
        return IlanSonucu(liste, 'internet', simdi, veri);
      }
      debugPrint('Ilan indirme: sunucu ${r.statusCode} döndü ($adres)');
    } catch (e) {
      debugPrint('Ilan indirme hatasi: $e');
    }

    // 2) Son indirilen kopya
    final onbellek = sp.getString(_onbellekAnahtari);
    if (onbellek != null) {
      try {
        return IlanSonucu(
          _coz(onbellek),
          'onbellek',
          DateTime.tryParse(sp.getString(_zamanAnahtari) ?? ''),
          DateTime.tryParse(sp.getString(_veriAnahtari) ?? ''),
        );
      } catch (e) {
        debugPrint('Onbellek okunamadi: $e');
      }
    }

    // 3) Uygulamayla gelen yedek
    final yedek = await rootBundle.loadString('assets/ilanlar.json');
    return IlanSonucu(_coz(yedek), 'yedek', null);
  }

  Future<DateTime?> _metaOku() async {
    try {
      final r = await http
          .get(Uri.parse(metaAdres))
          .timeout(const Duration(seconds: 8));
      if (r.statusCode != 200) return null;
      final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      return DateTime.tryParse((j['guncelleme'] as String?) ?? '');
    } catch (e) {
      debugPrint('meta.json okunamadi: $e');
      return null;
    }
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