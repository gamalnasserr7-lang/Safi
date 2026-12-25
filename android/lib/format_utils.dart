String formatBytes(int? bytes) {
  if (bytes == null || bytes <= 0) return '—';
  const units = ['بايت', 'ك.ب', 'م.ب', 'ج.ب'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  final digits = value >= 100 || unit == 0 ? 0 : 1;
  return '${value.toStringAsFixed(digits)} ${units[unit]}';
}

String formatDuration(int seconds) {
  if (seconds <= 0) return '';
  final h = seconds ~/ 3600;
  final m = (seconds % 3600) ~/ 60;
  final s = seconds % 60;
  final mm = m.toString().padLeft(h > 0 ? 2 : 1, '0');
  final ss = s.toString().padLeft(2, '0');
  return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
}

String formatSpeed(double? bytesPerSecond) {
  if (bytesPerSecond == null || bytesPerSecond <= 0) return '—';
  return '${formatBytes(bytesPerSecond.round())}/ث';
}

String formatEta(int? seconds) {
  if (seconds == null || seconds <= 0) return '—';
  if (seconds < 60) return 'باقي $seconds ث';
  final m = seconds ~/ 60;
  final s = seconds % 60;
  return 'باقي $m د $s ث';
}

String shortenFolder(String path) {
  if (path.length <= 22) return path;
  final parts = path.split('/').where((p) => p.isNotEmpty).toList();
  if (parts.length < 2) return path;
  return '…/${parts[parts.length - 1]}';
}
