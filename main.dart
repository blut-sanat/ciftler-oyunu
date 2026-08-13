import 'dart:io';
import 'dart:convert';
import 'dart:async';
import 'package:flutter/material.dart';
import 'dart:math';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  runApp(const CiftlerOyunuApp());
}

enum MedyaTuru { yok, fotograf, video }

class Soru {
  String metin;
  String? medyaYolu;
  MedyaTuru medyaTuru;
  int? sureSaniyesi;

  Soru({
    required this.metin,
    this.medyaYolu,
    this.medyaTuru = MedyaTuru.yok,
    this.sureSaniyesi,
  });

  Map<String, dynamic> toJson() => {
        'metin': metin,
        'medyaYolu': medyaYolu,
        'medyaTuru': medyaTuru.index,
        'sureSaniyesi': sureSaniyesi,
      };

  factory Soru.fromJson(Map<String, dynamic> json) => Soru(
        metin: json['metin'],
        medyaYolu: json['medyaYolu'],
        medyaTuru: MedyaTuru.values[json['medyaTuru'] ?? 0],
        sureSaniyesi: json['sureSaniyesi'],
      );
}

class VeriYonetimi {
  static const String _havuzAnahtari = 'soruHavuzu';

  static Future<void> kaydet(Map<int, Map<String, List<Soru>>> havuz) async {
    final prefs = await SharedPreferences.getInstance();
    Map<String, dynamic> jsonMap = {};
    
    havuz.forEach((seviye, cinsiyetMap) {
      jsonMap[seviye.toString()] = {
        "Kadin": cinsiyetMap["Kadin"]!.map((s) => s.toJson()).toList(),
        "Erkek": cinsiyetMap["Erkek"]!.map((s) => s.toJson()).toList(),
      };
    });
    
    await prefs.setString(_havuzAnahtari, jsonEncode(jsonMap));
  }

  static Future<Map<int, Map<String, List<Soru>>>?> yukle() async {
    final prefs = await SharedPreferences.getInstance();
    String? jsonString = prefs.getString(_havuzAnahtari);
    
    if (jsonString == null) return null; 

    Map<String, dynamic> decoded = jsonDecode(jsonString);
    Map<int, Map<String, List<Soru>>> yuklenenHavuz = {};

    decoded.forEach((seviyeStr, cinsiyetMap) {
      int seviye = int.parse(seviyeStr);
      yuklenenHavuz[seviye] = {
        "Kadin": (cinsiyetMap["Kadin"] as List).map((i) => Soru.fromJson(i)).toList(),
        "Erkek": (cinsiyetMap["Erkek"] as List).map((i) => Soru.fromJson(i)).toList(),
      };
    });
    
    return yuklenenHavuz;
  }
}

class CiftlerOyunuApp extends StatelessWidget {
  const CiftlerOyunuApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Çiftler İçin Soru Oyunu',
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF1E1E2C),
      ),
      home: const OyunEkrani(),
    );
  }
}

class OyunEkrani extends StatefulWidget {
  const OyunEkrani({super.key});

  @override
  State<OyunEkrani> createState() => _OyunEkraniState();
}

class _OyunEkraniState extends State<OyunEkrani> {
  bool siraKadinda = true;
  int guncelSeviye = 1;
  int turSayaci = 1;
  bool verilerYukleniyor = true;

  late Soru aktifSoru;
  final Random rastgele = Random();
  late Map<int, Map<String, List<Soru>>> soruHavuzu;

  Timer? _zamanlayici;
  int _kalanSure = 0;
  bool _sureBasladi = false;

  @override
  void initState() {
    super.initState();
    _baslangicVerileriniYukle();
  }

  @override
  void dispose() {
    _zamanlayici?.cancel();
    super.dispose();
  }

  Future<void> _baslangicVerileriniYukle() async {
    final yuklenenHavuz = await VeriYonetimi.yukle();
    
    if (yuklenenHavuz != null) {
      soruHavuzu = yuklenenHavuz;
    } else {
      soruHavuzu = _varsayilanHavuzOlustur(); 
      await VeriYonetimi.kaydet(soruHavuzu); 
    }

    setState(() {
      aktifSoru = soruHavuzu[1]!["Kadin"]!.isNotEmpty 
          ? soruHavuzu[1]!["Kadin"]![0] 
          : Soru(metin: "Lütfen ayarlardan soru ekleyin!");
      verilerYukleniyor = false;
      _soruDegistigindeTetikle();
    });
  }

  Map<int, Map<String, List<Soru>>> _varsayilanHavuzOlustur() {
    return {
      1: {
        "Kadin": [
          Soru(metin: "60 saniye boyunca duraksamadan partnerinin en sevdiğin 3 özelliğini anlat.", sureSaniyesi: 60),
          Soru(metin: "Onun en sevdiğin fiziksel özelliği nedir?"),
        ],
        "Erkek": [
          Soru(metin: "30 saniye boyunca partnerinin gözlerinin içine hiç konuşmadan bak.", sureSaniyesi: 30),
          Soru(metin: "Onda seni en çok huzurlu hissettiren şey nedir?"),
        ]
      },
      2: {
        "Kadin": [Soru(metin: "Benim en sinir bozucu huyum sence nedir?")],
        "Erkek": [Soru(metin: "Benim ailemle/arkadaşlarımla ilgili en zorlandığın şey nedir?")]
      },
      3: {
        "Kadin": [Soru(metin: "Şu ana kadar denemediğimiz ama merak ettiğin bir şey var mı?")],
        "Erkek": [Soru(metin: "Dokunulmaktan en çok hoşlandığın yer neresi?")]
      },
      4: {
        "Kadin": [Soru(metin: "Eğer hiçbir sınır olmasaydı bu gece benden ne yapmamı isterdin?")],
        "Erkek": [Soru(metin: "En vahşi ve gizli fantezini benimle paylaş.")]
      },
    };
  }

  void _soruDegistigindeTetikle() {
    _zamanlayici?.cancel();
    _sureBasladi = false;
    _kalanSure = aktifSoru.sureSaniyesi ?? 0;
  }

  void _sureyiBaslat() {
    if (_kalanSure > 0) {
      setState(() {
        _sureBasladi = true;
      });
      _zamanlayici = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (_kalanSure > 0) {
          setState(() {
            _kalanSure--;
          });
        } else {
          _zamanlayici?.cancel();
        }
      });
    }
  }

  void ilerle() {
    setState(() {
      if (guncelSeviye == 4 && turSayaci == 12) {
        aktifSoru = Soru(metin: "Oyun Bitti! Artık konuşmayı bırakıp harekete geçme zamanı 😉");
        _soruDegistigindeTetikle();
        return;
      }

      if (turSayaci >= 12) {
        guncelSeviye++;
        turSayaci = 1;
      } else {
        turSayaci++;
      }

      siraKadinda = !siraKadinda;
      String cinsiyet = siraKadinda ? "Kadin" : "Erkek";
      List<Soru> sorular = soruHavuzu[guncelSeviye]![cinsiyet]!;

      if (sorular.isEmpty) {
        aktifSoru = Soru(metin: "Bu kategori için hiç soru kalmadı! Lütfen ayarlardan yeni soru ekleyin.");
      } else {
        aktifSoru = sorular[rastgele.nextInt(sorular.length)];
      }
      
      _soruDegistigindeTetikle();
    });
  }

  void ayarlarEkraninaGit() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => SoruYonetimiEkrani(soruHavuzu: soruHavuzu),
      ),
    ).then((_) {
      setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    if (verilerYukleniyor) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    Color siraRengi = siraKadinda ? Colors.pinkAccent : Colors.blueAccent;
    String siraMetni = siraKadinda ? "KADIN" : "ERKEK";

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const Text('Çiftler İçin Soru Oyunu', style: TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.settings, color: Colors.white),
            onPressed: ayarlarEkraninaGit,
          )
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.local_fire_department, color: Colors.orangeAccent, size: 28),
                  const SizedBox(width: 10),
                  Text("SEVİYE $guncelSeviye", style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white)),
                  const SizedBox(width: 20),
                  Text("($turSayaci/12)", style: TextStyle(fontSize: 16, color: Colors.white.withOpacity(0.6))),
                ],
              ),
            ),
            
            Text(siraMetni, style: TextStyle(fontSize: 32, fontWeight: FontWeight.w900, color: siraRengi, letterSpacing: 3)),
            const SizedBox(height: 10),

            Expanded(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: siraRengi.withOpacity(0.5), width: 2),
                  boxShadow: [BoxShadow(color: siraRengi.withOpacity(0.1), blurRadius: 20, spreadRadius: 5)]
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (aktifSoru.medyaTuru == MedyaTuru.fotograf && aktifSoru.medyaYolu != null)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 15),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(15),
                            child: Image.file(File(aktifSoru.medyaYolu!), fit: BoxFit.cover),
                          ),
                        ),
                      ),
                    
                    if (aktifSoru.medyaTuru == MedyaTuru.video && aktifSoru.medyaYolu != null)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 15),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(15),
                            child: VideoOynaticiWidget(videoYolu: aktifSoru.medyaYolu!),
                          ),
                        ),
                      ),

                    Text(
                      aktifSoru.metin,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 22, height: 1.4, fontWeight: FontWeight.w500),
                    ),

                    if (aktifSoru.sureSaniyesi != null && aktifSoru.sureSaniyesi! > 0) ...[
                      const SizedBox(height: 30),
                      if (!_sureBasladi)
                        ElevatedButton.icon(
                          onPressed: _sureyiBaslat,
                          icon: const Icon(Icons.timer),
                          label: const Text("Süreyi Başlat"),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.orangeAccent,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                          ),
                        )
                      else
                        Column(
                          children: [
                            Text(
                              "00:${_kalanSure.toString().padLeft(2, '0')}",
                              style: TextStyle(
                                fontSize: 48,
                                fontWeight: FontWeight.bold,
                                color: _kalanSure <= 5 ? Colors.redAccent : Colors.white,
                              ),
                            ),
                            if (_kalanSure == 0)
                              const Text("SÜRE DOLDU!", style: TextStyle(fontSize: 20, color: Colors.redAccent, fontWeight: FontWeight.bold))
                          ],
                        )
                    ]
                  ],
                ),
              ),
            ),

            Padding(
              padding: const EdgeInsets.only(bottom: 30, top: 10),
              child: (guncelSeviye == 4 && turSayaci == 12) 
              ? const SizedBox.shrink() 
              : ElevatedButton(
                  onPressed: ilerle,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: siraRengi,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 60, vertical: 18),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
                  ),
                  child: const Text("İLERLE", style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                ),
            ),
          ],
        ),
      ),
    );
  }
}

class SoruYonetimiEkrani extends StatefulWidget {
  final Map<int, Map<String, List<Soru>>> soruHavuzu;
  const SoruYonetimiEkrani({super.key, required this.soruHavuzu});

  @override
  State<SoruYonetimiEkrani> createState() => _SoruYonetimiEkraniState();
}

class _SoruYonetimiEkraniState extends State<SoruYonetimiEkrani> {
  int filtreSeviye = 1;
  String filtreCinsiyet = "Kadin";
  
  final TextEditingController _soruKontrolcu = TextEditingController();
  final TextEditingController _sureKontrolcu = TextEditingController(); 
  
  String? seciliMedyaYolu;
  MedyaTuru seciliMedyaTuru = MedyaTuru.yok;
  final ImagePicker _picker = ImagePicker();

  Future<void> medyaSec({required bool isVideo}) async {
    final XFile? secilenDosya = isVideo 
        ? await _picker.pickVideo(source: ImageSource.gallery)
        : await _picker.pickImage(source: ImageSource.gallery);

    if (secilenDosya != null) {
      setState(() {
        seciliMedyaYolu = secilenDosya.path;
        seciliMedyaTuru = isVideo ? MedyaTuru.video : MedyaTuru.fotograf;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isVideo ? "Video seçildi!" : "Fotoğraf seçildi!"), backgroundColor: Colors.blue),
      );
    }
  }

  void soruEkle() async {
    if (_soruKontrolcu.text.trim().isNotEmpty) {
      
      int? sureInt = int.tryParse(_sureKontrolcu.text.trim());

      setState(() {
        widget.soruHavuzu[filtreSeviye]![filtreCinsiyet]!.add(
          Soru(
            metin: _soruKontrolcu.text.trim(),
            medyaYolu: seciliMedyaYolu,
            medyaTuru: seciliMedyaTuru,
            sureSaniyesi: sureInt, 
          )
        );
        _soruKontrolcu.clear();
        _sureKontrolcu.clear();
        seciliMedyaYolu = null;
        seciliMedyaTuru = MedyaTuru.yok;
      });
      
      await VeriYonetimi.kaydet(widget.soruHavuzu);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Soru kaydedildi!"), backgroundColor: Colors.green),
      );
    }
  }

  void soruSil(int index) async {
    setState(() {
      widget.soruHavuzu[filtreSeviye]![filtreCinsiyet]!.removeAt(index);
    });
    await VeriYonetimi.kaydet(widget.soruHavuzu);
  }

  void ayarlariSifirla() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('soruHavuzu');
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("Lütfen oyunu kapatıp yeniden açın."), backgroundColor: Colors.orange),
    );
  }

  @override
  Widget build(BuildContext context) {
    List<Soru> listelenenSorular = widget.soruHavuzu[filtreSeviye]![filtreCinsiyet]!;

    return Scaffold(
      appBar: AppBar(
        title: const Text("Soru Yönetimi"), 
        backgroundColor: Colors.transparent, 
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.restore, color: Colors.redAccent),
            tooltip: 'Fabrika Ayarlarına Dön',
            onPressed: ayarlariSifirla,
          )
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                DropdownButton<int>(
                  value: filtreSeviye,
                  dropdownColor: const Color(0xFF1E1E2C),
                  items: [1, 2, 3, 4].map((int v) => DropdownMenuItem<int>(value: v, child: Text("Seviye $v"))).toList(),
                  onChanged: (yeni) => setState(() { filtreSeviye = yeni!; }),
                ),
                DropdownButton<String>(
                  value: filtreCinsiyet,
                  dropdownColor: const Color(0xFF1E1E2C),
                  items: ["Kadin", "Erkek"].map((String v) => DropdownMenuItem<String>(value: v, child: Text(v == "Kadin" ? "Kadın Soruları" : "Erkek Soruları"))).toList(),
                  onChanged: (yeni) => setState(() { filtreCinsiyet = yeni!; }),
                ),
              ],
            ),
          ),
          
          Expanded(
            child: listelenenSorular.isEmpty
                ? const Center(child: Text("Bu kategoride hiç soru yok."))
                : ListView.builder(
                    itemCount: listelenenSorular.length,
                    itemBuilder: (context, index) {
                      Soru s = listelenenSorular[index];
                      return Card(
                        color: Colors.white.withOpacity(0.05),
                        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        child: ListTile(
                          leading: Icon(
                            s.sureSaniyesi != null ? Icons.timer :
                            s.medyaTuru == MedyaTuru.fotograf ? Icons.image : 
                            s.medyaTuru == MedyaTuru.video ? Icons.videocam : Icons.text_fields,
                            color: Colors.grey,
                          ),
                          title: Text(s.metin),
                          subtitle: s.sureSaniyesi != null 
                              ? Text("Süre: ${s.sureSaniyesi} Saniye", style: const TextStyle(color: Colors.orangeAccent))
                              : null,
                          trailing: IconButton(
                            icon: const Icon(Icons.delete, color: Colors.redAccent),
                            onPressed: () => soruSil(index),
                          ),
                        ),
                      );
                    },
                  ),
          ),

          Container(
            padding: const EdgeInsets.all(16.0),
            color: Colors.black12,
            child: Column(
              children: [
                if (seciliMedyaYolu != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8.0),
                    child: Text(
                      seciliMedyaTuru == MedyaTuru.fotograf ? "📷 Fotoğraf eklendi" : "🎥 Video eklendi",
                      style: const TextStyle(color: Colors.greenAccent),
                    ),
                  ),
                Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.image, color: Colors.blueAccent),
                      onPressed: () => medyaSec(isVideo: false),
                      tooltip: "Fotoğraf Ekle",
                    ),
                    IconButton(
                      icon: const Icon(Icons.videocam, color: Colors.purpleAccent),
                      onPressed: () => medyaSec(isVideo: true),
                      tooltip: "Video Ekle",
                    ),
                    
                    SizedBox(
                      width: 80,
                      child: TextField(
                        controller: _sureKontrolcu,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          hintText: "Süre(sn)",
                          hintStyle: const TextStyle(fontSize: 12),
                          filled: true,
                          fillColor: Colors.white.withOpacity(0.1),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                        ),
             
