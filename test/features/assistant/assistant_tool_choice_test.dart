import 'package:fir_file_manager/features/assistant/assistant_planner.dart';
import 'package:fir_file_manager/features/assistant/assistant_tools.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Set<String> tools(String question) => {
    for (final tool in AssistantTools.forQuestion(question)) tool.name,
  };

  const fileTools = {
    AssistantTools.copy,
    AssistantTools.move,
    AssistantTools.rename,
    AssistantTools.createFolder,
  };

  test('each kind of request gets its own tools and the file tools', () {
    for (final (question, expected) in [
      (
        'Resimler klasörünü her gece 2de Belgeler klasörüne yedekle',
        AssistantTools.saveJob,
      ),
      ('NAS cihazıma bağlan', AssistantTools.prepareConnection),
      ('Google Drive hesabımı bağla', AssistantTools.prepareConnection),
      ('Koyu temaya geç', AssistantTools.changeSetting),
      ('Belgelerdeki PDF dosyalarını bul', AssistantTools.findFiles),
      ('Diskimde yer kalmadı', AssistantTools.analyzeDisk),
      ('İNDİRİLENLER de büyük dosyalar', AssistantTools.analyzeDisk),
      ('Projeler klasörünü zip le', AssistantTools.compress),
      ('Bu klasörü sıkıştır', AssistantTools.compress),
      ('paket.zip arşivini aç', AssistantTools.extract),
    ]) {
      final offered = tools(question);
      expect(offered, contains(expected), reason: question);
      expect(offered, containsAll(fileTools), reason: question);
    }
  });

  test('a backup request is not offered the disk tools', () {
    final offered = tools(
      'Resimler klasörünü her gece saat 2de Belgeler klasörüne yedekle',
    );
    expect(offered, isNot(contains(AssistantTools.analyzeDisk)));
    expect(offered, isNot(contains(AssistantTools.changeSetting)));
  });

  test('deleting files and password archives are turned down at once', () {
    for (final (question, expected) in [
      (
        'Masaüstündeki eski fotoğrafları sil',
        AssistantRefusalReason.cannotDelete,
      ),
      (
        'rapor.pdf dosyasını silmek istiyorum',
        AssistantRefusalReason.cannotDelete,
      ),
      (
        'bu klasördeki dosyaların hepsini şifreli zip yap',
        AssistantRefusalReason.needsPassword,
      ),
      ('Projeleri parolalı arşivle', AssistantRefusalReason.needsPassword),
      ('VLC uygulamasını sil', null),
      ('gereksiz önbellekleri temizle', null),
      ('Projeler klasörünü zip le', null),
      ('Belgeleri silmeden yedekle', null),
    ]) {
      expect(AssistantTools.knownLimit(question), expected, reason: question);
    }
  });

  test('a question no group fits gets every tool', () {
    expect(
      tools('rapor.pdf dosyasını masaüstüne kopyala').length,
      lessThan(AssistantTools.all.length),
    );
    expect(tools('merhaba').length, AssistantTools.all.length);
  });
}
