// Small date helpers (no intl package needed).
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String two(int n) => n.toString().padLeft(2, '0');

String timeOnly(DateTime d) => '${two(d.hour)}:${two(d.minute)}:${two(d.second)}';

// "22 Nov 2026, 21:34"
String dateTime(DateTime d) => '${two(d.day)} ${_months[d.month - 1]} ${d.year}, ${two(d.hour)}:${two(d.minute)}';

// "+0 s", "+23 s", "+4 min": how long after the incident started.
String offsetText(DateTime d, DateTime start) {
  final seconds = d.difference(start).inSeconds.clamp(0, 1 << 30);
  return seconds < 120 ? '+$seconds s' : '+${seconds ~/ 60} min';
}
