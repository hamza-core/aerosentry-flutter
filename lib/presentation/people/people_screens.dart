import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../domain/person.dart';
import '../session.dart';
import 'liveness_screen.dart';

// Authorized people: faces that are NOT treated as intruders. Admin only (faces are biometric data).
class PeopleScreen extends StatefulWidget {
  const PeopleScreen({super.key});

  @override
  State<PeopleScreen> createState() => _PeopleScreenState();
}

class _PeopleScreenState extends State<PeopleScreen> {
  List<AuthorizedPerson> _people = [];
  bool _loaded = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await Session.container.people.people(Session.property!);
      if (mounted) setState(() { _people = list; _error = null; });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
    if (mounted) setState(() => _loaded = true);
  }

  Future<void> _open(Widget screen) async {
    await Navigator.push<void>(context, MaterialPageRoute(builder: (_) => screen));
    await _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Authorized People')),
        body: SafeArea(
          child: ScreenBody(onRefresh: _load, children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: context.colors.card, borderRadius: BorderRadius.circular(AppTheme.radius)),
              child: Row(children: [
                Icon(Icons.verified_user_outlined, color: context.accent),
                const SizedBox(width: 12),
                const Expanded(child: Text('Not treated as intruders: a person at a wall who is recognised here is marked in the alert, and a guard confirms it. Faces are private: only you can see this list.')),
              ]),
            ),
            ErrorText(_error),
            if (_loaded && _people.isEmpty && _error == null) const EmptyCard(title: 'No authorized people yet', message: 'Enroll the people who are allowed at the wall.'),
            for (final category in PersonCategory.values)
              if (_people.any((p) => p.category == category)) ...[
                SectionHeader(category.groupTitle),
                FormCard(children: [
                  for (final p in _people.where((p) => p.category == category))
                    ListTile(
                      key: Key('person-${p.name}'),
                      leading: CircleAvatar(backgroundColor: context.accent.withValues(alpha: 0.15), child: Text(p.initials, style: TextStyle(color: context.accent, fontWeight: FontWeight.bold))),
                      title: Text(p.name),
                      subtitle: Text(_status(p)),
                      trailing: Icon(Icons.chevron_right, color: context.colors.secondaryText),
                      onTap: () => _open(PersonProfileScreen(person: p)),
                    ),
                ]),
              ],
            PrimaryButton(title: 'Enroll Person', onPressed: () => _open(const EnrollPersonScreen())),
          ]),
        ),
      );

  static String _status(AuthorizedPerson p) {
    if (!p.isEnabled) return 'Access disabled';
    if (p.isExpired) return 'Expired';
    return p.validUntil == null ? 'Authorized' : 'Authorized until ${dateTime(p.validUntil!.subtract(const Duration(days: 1))).split(',').first}';
  }
}

// Enroll a new person, or edit the details of one (editing does not change the face).
class EnrollPersonScreen extends StatefulWidget {
  const EnrollPersonScreen({super.key, this.editing});
  final AuthorizedPerson? editing;

  @override
  State<EnrollPersonScreen> createState() => _EnrollPersonScreenState();
}

class _EnrollPersonScreenState extends State<EnrollPersonScreen> {
  late final _name = TextEditingController(text: widget.editing?.name ?? '');
  late final _phone = TextEditingController(text: widget.editing?.phone ?? '');
  late final _until = TextEditingController(text: _dateText(widget.editing?.validUntil));
  late final _note = TextEditingController(text: widget.editing?.note ?? '');
  late PersonCategory _category = widget.editing?.category ?? PersonCategory.resident;
  Uint8List? _video;
  bool _busy = false;
  String? _error;

  bool get _isEditing => widget.editing != null;

  static String _dateText(DateTime? endOfDay) {
    if (endOfDay == null) return '';
    final last = endOfDay.subtract(const Duration(days: 1));
    return '${two(last.day)}/${two(last.month)}/${last.year}';
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _until, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _liveness() async {
    final video = await Navigator.push<Uint8List>(context, MaterialPageRoute(builder: (_) => const LivenessScreen()));
    if (video != null && mounted) setState(() { _video = video; _error = null; });
  }

  Future<void> _save() async {
    setState(() { _busy = true; _error = null; });
    final form = PersonForm(name: _name.text, phone: _phone.text, category: _category, validUntil: _until.text, note: _note.text);
    final service = Session.container.people;
    try {
      if (_isEditing) {
        await service.edit(widget.editing!, form, Session.property!);
      } else {
        await service.enroll(form, _video, Session.property!);
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(_isEditing ? 'Edit Person' : 'Enroll Person')),
        body: SafeArea(
          child: ScreenBody(children: [
            const SectionHeader('Details'),
            FormCard(children: [
              LabeledFieldRow(label: 'Name', controller: _name, hint: 'Full name', fieldKey: const Key('person-name')),
              LabeledFieldRow(label: 'Phone', controller: _phone, hint: 'optional', keyboard: TextInputType.phone, fieldKey: const Key('person-phone')),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(children: [
                  const SizedBox(width: 110, child: Text('Category', style: TextStyle(fontSize: 16))),
                  Expanded(
                    child: DropdownButton<PersonCategory>(
                      isExpanded: true,
                      underline: const SizedBox.shrink(),
                      value: _category,
                      items: [for (final c in PersonCategory.values) DropdownMenuItem(value: c, child: Text(c.title, textAlign: TextAlign.right))],
                      onChanged: (c) => setState(() => _category = c!),
                    ),
                  ),
                ]),
              ),
              LabeledFieldRow(label: 'Valid until', controller: _until, hint: 'dd/mm/yyyy, empty = no expiry', keyboard: TextInputType.datetime, fieldKey: const Key('person-until')),
              LabeledFieldRow(label: 'Note', controller: _note, hint: 'optional', maxLines: 3, fieldKey: const Key('person-note')),
            ]),
            if (!_isEditing) ...[
              const SectionHeader('Face verification'),
              FormCard(children: [
                if (_video != null)
                  ListTile(
                    leading: Icon(Icons.check_circle, color: context.colors.success),
                    title: Text('Video recorded (${(_video!.length / 1048576).toStringAsFixed(1)} MB)'),
                    trailing: TextButton(onPressed: _liveness, child: const Text('Retake')),
                  )
                else
                  ListTile(
                    key: const Key('record-liveness'),
                    leading: Icon(Icons.videocam, color: context.accent),
                    title: Text('Record liveness video', style: TextStyle(color: context.accent)),
                    trailing: Icon(Icons.chevron_right, color: context.colors.secondaryText),
                    onTap: _liveness,
                  ),
              ]),
              const FootnoteText('You record a short video (about 16 seconds). The phone tells you what to do: look straight, turn your head left, turn right, tilt it up, then down. The server then picks the sharpest picture of each angle and learns the face from them. Use good light, hold the phone at arm\'s length and keep only one face in view.'),
            ],
            ErrorText(_error),
            if (_busy && !_isEditing) const FootnoteText('Sending the video and analysing it. This takes a few seconds...'),
            PrimaryButton(title: _isEditing ? 'Save Changes' : 'Enroll', loading: _busy, onPressed: _save),
          ]),
        ),
      );
}

class PersonProfileScreen extends StatefulWidget {
  const PersonProfileScreen({super.key, required this.person});
  final AuthorizedPerson person;

  @override
  State<PersonProfileScreen> createState() => _PersonProfileScreenState();
}

class _PersonProfileScreenState extends State<PersonProfileScreen> {
  late AuthorizedPerson _person = widget.person;
  String? _error;

  Future<void> _toggle(bool enabled) async {
    setState(() => _error = null);
    try {
      final updated = await Session.container.people.setEnabled(enabled, _person, Session.property!);
      if (mounted) setState(() => _person = updated);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _remove() async {
    final ok = await confirm(context, title: 'Remove ${_person.name}?', message: 'Their photos and face data are deleted for good. They will be treated as an unknown person.', action: 'Remove', destructive: true);
    if (!ok) return;
    try {
      await Session.container.people.delete(_person, Session.property!);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _person;
    return Scaffold(
      appBar: AppBar(title: Text(p.name)),
      body: SafeArea(
        child: ScreenBody(children: [
          Center(child: CircleAvatar(radius: 42, backgroundColor: context.accent.withValues(alpha: 0.15), child: Text(p.initials, style: TextStyle(fontSize: 28, color: context.accent, fontWeight: FontWeight.bold)))),
          FormCard(children: [
            ValueRow(title: 'Status', value: !p.isEnabled ? 'Access disabled' : (p.isExpired ? 'Expired' : 'Authorized'), valueColor: p.isAuthorized ? context.colors.success : context.colors.warning, showDot: true, chevron: false),
            ValueRow(title: 'Category', value: p.category.title, chevron: false),
            if (p.phone.isNotEmpty) ValueRow(title: 'Phone', value: p.phone, chevron: false),
            ValueRow(title: 'Valid until', value: p.validUntil == null ? 'No expiry' : _EnrollPersonScreenState._dateText(p.validUntil), chevron: false),
            ValueRow(title: 'Enrolled', value: dateTime(p.enrolledAt), chevron: false),
            if (p.note.isNotEmpty) ValueRow(title: 'Note', value: p.note, chevron: false),
          ]),
          FormCard(children: [
            SwitchListTile(key: const Key('access-switch'), title: const Text('Access allowed'), value: p.isEnabled, onChanged: _toggle),
          ]),
          ErrorText(_error),
          SecondaryButton(
            title: 'Edit Details',
            onPressed: () async {
              await Navigator.push<void>(context, MaterialPageRoute(builder: (_) => EnrollPersonScreen(editing: p)));
              // reload this person (the list screen reloads when we go back)
              try {
                final all = await Session.container.people.people(Session.property!);
                final fresh = all.where((x) => x.id == p.id).firstOrNull;
                if (fresh != null && mounted) setState(() => _person = fresh);
              } catch (_) {}
            },
          ),
          SecondaryButton(title: 'Remove Person', destructive: true, onPressed: _remove),
        ]),
      ),
    );
  }
}
