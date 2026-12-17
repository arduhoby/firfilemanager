import '../file_operations/sync_job_models.dart';

/// A schedule read from the model's arguments, or what was wrong with it.
sealed class ParsedSchedule {
  const ParsedSchedule();
}

class ValidSchedule extends ParsedSchedule {
  const ValidSchedule(this.schedule);

  final SyncSchedule schedule;
}

class InvalidSchedule extends ParsedSchedule {
  const InvalidSchedule(this.detail);

  /// The argument that could not be used, as the model wrote it.
  final String detail;
}

/// Reads `schedule`, `time`, `weekdays` and `date` the way a small model
/// writes them: "02:00", "2", "21.30"; 1–7 or day names in Turkish or
/// English; "2027-03-14".
ParsedSchedule parseAssistantSchedule(
  Map<String, Object?> arguments,
  DateTime now,
) {
  final typeText = _text(arguments['schedule']) ?? 'manual';
  final type = _types[_fold(typeText)];
  if (type == null) return InvalidSchedule(typeText);
  if (type == SyncScheduleType.manual) {
    return const ValidSchedule(SyncSchedule());
  }

  final timeText = _text(arguments['time']);
  if (timeText == null) return const InvalidSchedule('time');
  final time = _parseTime(timeText);
  if (time == null) return InvalidSchedule(timeText);
  final (hour, minute) = time;

  switch (type) {
    case SyncScheduleType.manual:
      return const ValidSchedule(SyncSchedule());
    case SyncScheduleType.daily:
      return ValidSchedule(
        SyncSchedule(type: type, hour: hour, minute: minute),
      );
    case SyncScheduleType.weekly:
      final raw = arguments['weekdays'];
      final values = [
        if (raw is List) ...raw,
        if (raw is String) ...raw.split(RegExp(r'[,\s]+')),
        if (raw is num) raw,
      ];
      final days = <int>{};
      for (final value in values) {
        final day = _weekday(value);
        if (day == null) {
          if (value is String && value.trim().isEmpty) continue;
          return InvalidSchedule('$value');
        }
        days.add(day);
      }
      if (days.isEmpty) return const InvalidSchedule('weekdays');
      return ValidSchedule(
        SyncSchedule(type: type, hour: hour, minute: minute, weekdays: days),
      );
    case SyncScheduleType.once:
      final dateText = _text(arguments['date']);
      DateTime at;
      if (dateText == null) {
        // "at 18:00" without a date: the next 18:00.
        at = DateTime(now.year, now.month, now.day, hour, minute);
        if (!at.isAfter(now)) {
          at = DateTime(now.year, now.month, now.day + 1, hour, minute);
        }
      } else {
        final date = DateTime.tryParse(dateText);
        if (date == null) return InvalidSchedule(dateText);
        at = DateTime(date.year, date.month, date.day, hour, minute);
      }
      if (!at.isAfter(now)) return InvalidSchedule(dateText ?? timeText);
      return ValidSchedule(
        SyncSchedule(type: type, hour: hour, minute: minute, onceAt: at),
      );
  }
}

String? _text(Object? value) {
  if (value == null) return null;
  final text = '$value'.trim();
  return text.isEmpty ? null : text;
}

/// Lower case without Turkish letters, so "Salı" and "sali" match.
String _fold(String text) => text
    .replaceAll('İ', 'i')
    .replaceAll('I', 'ı')
    .toLowerCase()
    .replaceAll('ı', 'i')
    .replaceAll('ş', 's')
    .replaceAll('ç', 'c')
    .replaceAll('ğ', 'g')
    .replaceAll('ü', 'u')
    .replaceAll('ö', 'o')
    .trim();

const _types = {
  'manual': SyncScheduleType.manual,
  'elle': SyncScheduleType.manual,
  'none': SyncScheduleType.manual,
  'once': SyncScheduleType.once,
  'bir kez': SyncScheduleType.once,
  'daily': SyncScheduleType.daily,
  'gunluk': SyncScheduleType.daily,
  'her gun': SyncScheduleType.daily,
  'weekly': SyncScheduleType.weekly,
  'haftalik': SyncScheduleType.weekly,
};

(int, int)? _parseTime(String text) {
  final match = RegExp(r'^(\d{1,2})(?:[:.](\d{2}))?$').firstMatch(text);
  if (match == null) return null;
  final hour = int.parse(match[1]!);
  final minute = int.parse(match[2] ?? '0');
  if (hour > 23 || minute > 59) return null;
  return (hour, minute);
}

int? _weekday(Object? value) {
  if (value is num) {
    final day = value.toInt();
    return day >= 1 && day <= 7 ? day : null;
  }
  if (value is! String) return null;
  final number = int.tryParse(value.trim());
  if (number != null) return _weekday(number);
  return _dayNames[_fold(value)];
}

const _dayNames = {
  'pazartesi': DateTime.monday,
  'monday': DateTime.monday,
  'sali': DateTime.tuesday,
  'tuesday': DateTime.tuesday,
  'carsamba': DateTime.wednesday,
  'wednesday': DateTime.wednesday,
  'persembe': DateTime.thursday,
  'thursday': DateTime.thursday,
  'cuma': DateTime.friday,
  'friday': DateTime.friday,
  'cumartesi': DateTime.saturday,
  'saturday': DateTime.saturday,
  'pazar': DateTime.sunday,
  'sunday': DateTime.sunday,
};
