import 'package:flutter/material.dart';
import 'core/models/ilan.dart';
import 'core/models/profil.dart';
import 'core/services/ilan_servisi.dart';
import 'core/services/profil_servisi.dart';
import 'core/services/uygunluk_servisi.dart';
import 'features/ilanlar/ilan_listesi.dart';
import 'features/profil/profil_ekrani.dart';

void main() {
  runApp(const KpssIlanApp());
}

class KpssIlanApp extends StatelessWidget {
  const KpssIlanApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'KPSS İlan',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
        useMaterial3: true,
      ),
      home: const AnaEkran(),
    );
  }
}

class AnaEkran extends StatefulWidget {
  const AnaEkran({super.key});

  @override
  State<AnaEkran> createState() => _AnaEkranState();
}

class _AnaEkranState extends State<AnaEkran> with WidgetsBindingObserver {
  /// Uygulama arka plandan dönünce, liste bu süreden eskiyse yenilenir.
  static const yenilemeAraligi = Duration(minutes: 30);

  final profilServisi = ProfilServisi();
  final ilanServisi = IlanServisi();
  final uygunlukServisi = UygunlukServisi();

  int sekme = 0;
  bool yukleniyor = true;
  Profil? profil;
  List<Ilan> ilanlar = [];
  DateTime? veriZamani; // tarayıcının siteyi son kontrol ettiği an
  DateTime? sonYukleme; // listenin bu cihaza son indirildiği an

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _baslat();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState durum) {
    final son = sonYukleme;
    if (durum == AppLifecycleState.resumed &&
        son != null &&
        DateTime.now().difference(son) >= yenilemeAraligi) {
      _yenile(sessiz: true);
    }
  }

  Future<void> _baslat() async {
    final sonuc = await ilanServisi.yukle();
    final kayitli = await profilServisi.yukle();
    if (!mounted) return;
    setState(() {
      ilanlar = sonuc.ilanlar;
      veriZamani = sonuc.veriZamani;
      sonYukleme = DateTime.now();
      profil = kayitli;
      yukleniyor = false;
      if (kayitli == null) sekme = 1; // profil yoksa Profil sekmesini aç
    });
    if (sonuc.kaynak != 'internet') _cevrimdisiUyarisi(sonuc);
  }

  /// Listeyi yeniden indirir. [sessiz] true ise başarılıyken mesaj göstermez.
  Future<void> _yenile({bool sessiz = false}) async {
    final sonuc = await ilanServisi.yukle();
    if (!mounted) return;
    setState(() {
      ilanlar = sonuc.ilanlar;
      veriZamani = sonuc.veriZamani;
      sonYukleme = DateTime.now();
    });
    if (sonuc.kaynak != 'internet') {
      _cevrimdisiUyarisi(sonuc);
    } else if (!sessiz) {
      final z = sonuc.veriZamani?.toLocal();
      final mesaj = z == null
          ? 'Liste yenilendi'
          : 'Liste yenilendi. Verinin son kontrolü: ${z.day}.${z.month} '
              '${z.hour.toString().padLeft(2, '0')}:'
              '${z.minute.toString().padLeft(2, '0')}';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(mesaj)),
      );
    }
  }

  void _cevrimdisiUyarisi(IlanSonucu sonuc) {
    final g = sonuc.guncelleme;
    final mesaj = sonuc.kaynak == 'onbellek' && g != null
        ? 'Güncel liste alınamadı. ${g.day}.${g.month}.${g.year} '
            'tarihli kayıtlı liste gösteriliyor.'
        : 'Güncel liste alınamadı. Uygulamayla gelen eski liste gösteriliyor.';
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(mesaj),
        duration: const Duration(seconds: 8),
      ));
    });
  }

  Future<void> _profilKaydet(Profil p) async {
    await profilServisi.kaydet(p);
    setState(() => profil = p);
  }

  @override
  Widget build(BuildContext context) {
    if (yukleniyor) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final sayfalar = [
      IlanListesi(
        ilanlar: ilanlar,
        profil: profil,
        servis: uygunlukServisi,
        veriZamani: veriZamani,
        onYenile: () => _yenile(),
      ),
      ProfilEkrani(mevcut: profil, onKaydet: _profilKaydet),
    ];

    return Scaffold(
      body: sayfalar[sekme],
      bottomNavigationBar: NavigationBar(
        selectedIndex: sekme,
        onDestinationSelected: (i) => setState(() => sekme = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.list_alt), label: 'İlanlar'),
          NavigationDestination(
              icon: Icon(Icons.person_outline), label: 'Profil'),
        ],
      ),
    );
  }
}