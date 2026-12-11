import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/ilan.dart';
import '../models/profil.dart';

class ProfilServisi {
  static const _anahtar = 'profil_v1';

  Future<Profil?> yukle() async {
    final sp = await SharedPreferences.getInstance();
    final metin = sp.getString(_anahtar);
    if (metin == null) return null;
    try {
      final j = jsonDecode(metin) as Map<String, dynamic>;
      return Profil(
        ogrenim: Ogrenim.values.byName(j['ogrenim'] as String),
        cinsiyet: Cinsiyet.values.byName(j['cinsiyet'] as String),
        kpssPuanlari: (j['kpss'] as Map<String, dynamic>? ?? {})
            .map((k, v) => MapEntry(k, (v as num).toDouble())),
        sertifikalar: Set<String>.from(j['sertifikalar'] ?? const []),
        dogumYili: (j['dogum_yili'] as num?)?.toInt(),
        boy: (j['boy'] as num?)?.toInt(),
        ehliyetTarihi: DateTime.tryParse((j['ehliyet_tarihi'] as String?) ?? ''),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> kaydet(Profil p) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(
      _anahtar,
      jsonEncode({
        'ogrenim': p.ogrenim.name,
        'cinsiyet': p.cinsiyet.name,
        'kpss': p.kpssPuanlari,
        'sertifikalar': p.sertifikalar.toList(),
        'dogum_yili': p.dogumYili,
        'boy': p.boy,
        'ehliyet_tarihi': p.ehliyetTarihi?.toIso8601String(),
      }),
    );
  }
}