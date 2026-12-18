import '../../../core/storage/models/transfer_progress.dart';

/// The file line of an operation's progress display. While a stage runs
/// after the bytes were sent (server publishing, verification) it names the
/// stage, so a long wait at 100 % is visibly work and not a hang.
String progressFileLine(
  TransferProgress progress, {
  required String fileName,
  String filePrefix = '',
  String fallback = 'İşleniyor...',
}) {
  final stage = progress.stage;
  if (stage != null && stage.isNotEmpty) {
    return fileName.isEmpty ? '$stage…' : '$stage… • $fileName';
  }
  return fileName.isEmpty ? fallback : '$filePrefix$fileName';
}
