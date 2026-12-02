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

class _AnaEkranState extends State<AnaEkran> {
  final profilServisi = ProfilServisi();
  final ilanServisi = IlanServisi();
  final uygunlukServisi = UygunlukServisi();

  int sekme = 0;
  bool yukleniyor = true;
  Profil? profil;
  List<Ilan> ilanlar = [];

  @override
  void initState() {
    super.initState();
    _baslat();
  }

  Future<void> _baslat() async {
    final sonuc = await ilanServisi.yukle();
    final kayitli = await profilServisi.yukle();
    if (!mounted) return;
    setState(() {
      ilanlar = sonuc.ilanlar;
      profil = kayitli;
      yukleniyor = false;
      if (kayitli == null) sekme = 1; // profil yoksa Profil sekmesini aç
    });

    if (sonuc.kaynak != 'internet') {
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