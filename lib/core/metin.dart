/// Büyük harfle gelen ilan metinlerini okunaklı hâle getirir.
/// Türkçe i/İ ve ı/I kurallarına uyar.

const _kisaltmalar = {
  'TÜBA', 'TCDD', 'TÜRKAK', 'SGK', 'TRT', 'TÜBİTAK', 'ÖSYM', 'KPSS', 'MEB',
  'İŞKUR', 'AB', 'TBMM', 'SBB', 'BOTAŞ', 'EÜAŞ', 'TİGEM', 'PTT', 'TÜİK',
  'TOKİ', 'DSİ', 'AFAD', 'YÖK', 'TSK', 'TMO', 'MKE',
};
const _baglaclar = {'ve', 'ile', 'veya', 'ya', 'da', 'için'};

String _kucuk(String s) {
  final b = StringBuffer();
  for (final r in s.runes) {
    final c = String.fromCharCode(r);
    b.write(switch (c) { 'İ' => 'i', 'I' => 'ı', _ => c.toLowerCase() });
  }
  return b.toString();
}

String _buyukIlk(String s) {
  if (s.isEmpty) return s;
  final c = s[0];
  final b = switch (c) { 'i' => 'İ', 'ı' => 'I', _ => c.toUpperCase() };
  return b + s.substring(1);
}

String _bicimle(String metin, {required bool herKelime}) {
  final kelimeler = metin.trim().split(RegExp(r'\s+'));
  final sonuc = <String>[];
  var ilkHarfliGorulduMu = false;
  final ayrac = RegExp(r'^([(\[“"]*)(.*?)([)\],.:;”"]*)$');
  for (final k in kelimeler) {
    if (k.isEmpty) continue;
    final m = ayrac.firstMatch(k);
    final on = m?.group(1) ?? '';
    final govde = m?.group(2) ?? k;
    final son = m?.group(3) ?? '';
    if (_kisaltmalar.contains(govde)) {
      sonuc.add('$on$govde$son');
      ilkHarfliGorulduMu = true;
      continue;
    }
    var kucuk = _kucuk(govde);
    final harfli = RegExp(r'[a-zçğıöşü]').hasMatch(kucuk);
    if (harfli) {
      final buyut = herKelime
          ? !_baglaclar.contains(kucuk) || sonuc.isEmpty
          : !ilkHarfliGorulduMu;
      if (buyut) {
        kucuk = herKelime
            ? kucuk.split('-').map(_buyukIlk).join('-')
            : _buyukIlk(kucuk);
      }
      ilkHarfliGorulduMu = true;
    }
    sonuc.add('$on$kucuk$son');
  }
  return sonuc.join(' ');
}

/// "GELİR İDARESİ BAŞKANLIĞI" -> "Gelir İdaresi Başkanlığı"
String kurumAdi(String metin) => _bicimle(metin, herKelime: true);

/// "45 SÖZLEŞMELİ DESTEK PERSONELİ (ŞOFÖR) ALACAK" ->
/// "45 Sözleşmeli destek personeli (şoför) alacak"
String baslikAdi(String metin) => _bicimle(metin, herKelime: false);