import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../domain/person.dart';
import '../session.dart';
import 'face_capture_screen.dart';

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
                const Expanded(child: Text('Not treated as intruders: a person at a wall who is recognised here is marked in the alert, and a guard confirms it.')),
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
  List<Uint8List> _faces = const []; // the captured face pictures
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

  Future<void> _capture() async {
    final property = Session.property!;
    final faces = await Navigator.push<List<Uint8List>>(
        context, MaterialPageRoute(builder: (_) => FaceCaptureScreen(check: (jpeg) => Session.container.people.checkFace(jpeg, property))));
    if (faces != null && mounted) setState(() { _faces = faces; _error = null; });
  }

  Future<void> _save() async {
    setState(() { _busy = true; _error = null; });
    final form = PersonForm(name: _name.text, phone: _phone.text, category: _category, validUntil: _until.text, note: _note.text);
    final service = Session.container.people;
    try {
      if (_isEditing) {
        await service.edit(widget.editing!, form, Session.property!);
      } else {
        await service.enroll(form, _faces, Session.property!);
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
              const SectionHeader('Face capture'),
              FormCard(children: [
                if (_faces.isNotEmpty)
                  ListTile(
                    leading: Icon(Icons.check_circle, color: context.colors.success),
                    title: const Text('Face captured'),
                    trailing: TextButton(onPressed: _capture, child: const Text('Retake')),
                  )
                else
                  ListTile(
                    key: const Key('capture-face'),
                    leading: Icon(Icons.photo_camera, color: context.accent),
                    title: Text('Capture face', style: TextStyle(color: context.accent)),
                    trailing: Icon(Icons.chevron_right, color: context.colors.secondaryText),
                    onTap: _capture,
                  ),
              ]),
              const FootnoteText('One person only. Follow the instructions on the screen and move your head slowly. This does not check that a live person is in front of the camera, so enroll only people who are present and agree. The face pictures are deleted when the person is removed.'),
            ],
            ErrorText(_error),
            if (_busy && !_isEditing) const FootnoteText('Saving the face. This takes a few seconds...'),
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

  Future<void> _editDetails() async {
    await Navigator.push<void>(context, MaterialPageRoute(builder: (_) => EnrollPersonScreen(editing: _person)));
    // read this person again (the list screen reloads when we go back)
    try {
      final all = await Session.container.people.people(Session.property!);
      final fresh = all.where((x) => x.id == _person.id).firstOrNull;
      if (fresh != null && mounted) setState(() => _person = fresh);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final p = _person;
    return Scaffold(
      appBar: AppBar(title: const Text('Profile'), actions: [TextButton(onPressed: _editDetails, child: const Text('Edit'))]),
      body: SafeArea(
        child: ScreenBody(children: [
          Column(children: [
            CircleAvatar(radius: 42, backgroundColor: context.accent.withValues(alpha: 0.15), child: Text(p.initials, style: TextStyle(fontSize: 28, color: context.accent, fontWeight: FontWeight.bold))),
            const SizedBox(height: 8),
            Text(p.name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            Text(p.category.title.toUpperCase(), style: TextStyle(fontSize: 13, color: context.colors.secondaryText)),
          ]),
          const SectionHeader('Access'),
          FormCard(children: [
            ValueRow(title: 'Status', value: !p.isEnabled ? 'Disabled' : (p.isExpired ? 'Expired' : 'Authorized'), valueColor: p.isAuthorized ? context.colors.success : context.colors.warning, showDot: true, chevron: false),
            ValueRow(title: 'Valid until', value: p.validUntil == null ? 'No expiry' : _EnrollPersonScreenState._dateText(p.validUntil), chevron: false),
            ValueRow(title: 'Enrolled', value: dateTime(p.enrolledAt), chevron: false),
          ]),
          const FootnoteText('Recognised by face on every camera at this property.'),
          const SectionHeader('Contact'),
          FormCard(children: [
            ValueRow(title: 'Phone', value: p.phone.isEmpty ? '—' : p.phone, chevron: false),
            TwoLineRow(title: 'Note', subtitle: p.note.isEmpty ? '—' : p.note),
          ]),
          FormCard(children: [
            InkWell(
              key: const Key('access-switch'),
              onTap: () => _toggle(!p.isEnabled),
              child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14), child: Text(p.isEnabled ? 'Disable access' : 'Enable access', style: TextStyle(fontSize: 16, color: context.accent))),
            ),
            InkWell(
              onTap: _remove,
              child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14), child: Text('Remove person', style: TextStyle(fontSize: 16, color: context.colors.danger))),
            ),
          ]),
          ErrorText(_error),
        ]),
      ),
    );
  }
}
