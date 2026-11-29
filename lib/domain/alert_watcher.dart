import 'incident.dart';

// DOMAIN - which incidents are NEW, so the alarm sounds once for each of them (the same rule as web and iOS).
// What is already there when the app first reads the list is not new (the badge shows it), so signing in is quiet.
class AlertWatcher {
  Set<String>? _known; // null = the list has not been read yet

  List<Incident> newActive(List<Incident> incidents) {
    final known = _known;
    final fresh = known == null ? <Incident>[] : [for (final i in incidents) if (i.isActive && !known.contains(i.id)) i];
    _known = {...?known, for (final i in incidents) i.id};
    return fresh;
  }
}
