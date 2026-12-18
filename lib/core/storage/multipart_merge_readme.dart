const multipartMergeReadme = '''
Fir File Manager - parcali aktarim birlestirme

Bu klasorde buyuk dosya parcalari varsa Fir File Manager bunlari su sekilde
adlandirir:

  dosya-adi.part0001
  dosya-adi.part0002
  dosya-adi.part0003

macOS / Linux:
  sh birlestir.sh "dosya-adi"

Dosyaya calistirma izni vermek isterseniz:
  chmod +x birlestir.sh
  ./birlestir.sh "dosya-adi"

Windows PowerShell:
  .\\birlestir.ps1 -DosyaAdi "dosya-adi"

Notlar:
- Komutta part uzantisiz ana dosya adini yazin.
- Scriptler parcalari silmez; sonucu kontrol ettikten sonra elle silebilirsiniz.
- Eksik veya sirasi bozuk parca varsa birlestirme durur.
''';
