import 'package:flutter/material.dart';

import '../../core/widgets.dart';
import '../../domain/property.dart';
import '../../main.dart' show RootGate;
import '../session.dart';

// One form for adding AND editing a property. When `editing` is given the form is pre-filled and saves changes.
class PropertyFormScreen extends StatefulWidget {
  const PropertyFormScreen({super.key, this.editing, this.title, this.onSaved, this.canDelete = false});
  final bool canDelete; // the edit screen offers "Delete Property"; deleting returns 'deleted'
  final Property? editing;
  final String? title;
  final void Function(Property saved)? onSaved;

  @override
  State<PropertyFormScreen> createState() => _PropertyFormScreenState();
}

class _PropertyFormScreenState extends State<PropertyFormScreen> {
  late final _name = TextEditingController(text: widget.editing?.name ?? '');
  late final _address = TextEditingController(text: widget.editing?.address ?? '');
  late final _lat = TextEditingController(text: widget.editing?.latitude?.toString() ?? '');
  late final _lon = TextEditingController(text: widget.editing?.longitude?.toString() ?? '');
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _address, _lat, _lon]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final service = Session.container.properties;
    try {
      final Property saved;
      if (widget.editing == null) {
        await Session.registerProperty(_name.text, _address.text, _lat.text, _lon.text);
        saved = Session.property!;
      } else {
        saved = await service.update(widget.editing!, _name.text, _address.text, _lat.text, _lon.text, Session.user!);
        if (Session.property?.id == saved.id) Session.property = saved;
      }
      widget.onSaved?.call(saved);
      if (mounted) Navigator.of(context).pop(saved);
      RootGate.refresh();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final property = widget.editing!;
    final ok = await confirm(context, title: 'Delete ${property.name}?', message: 'Its cameras, walls, laser grids and drones will be removed. This cannot be undone.', action: 'Delete', destructive: true);
    if (!ok) return;
    setState(() { _busy = true; _error = null; });
    try {
      await Session.container.properties.delete(property, Session.user!);
      if (mounted) Navigator.of(context).pop('deleted');
    } catch (e) {
      if (mounted) setState(() { _busy = false; _error = e.toString(); });
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.editing != null;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title ?? (editing ? 'Edit Property' : 'Property Details'))),
      body: SafeArea(
        child: ScreenBody(children: [
          const SectionHeader('Property'),
          FormCard(children: [
            LabeledFieldRow(label: 'Name', controller: _name, hint: 'Head Office', fieldKey: const Key('prop-name')),
            LabeledFieldRow(label: 'Address', controller: _address, hint: 'Street, city', fieldKey: const Key('prop-address')),
          ]),
          SectionHeader(editing ? 'Location' : 'Coordinates'),
          FormCard(children: [
            LabeledFieldRow(
                label: 'Latitude', controller: _lat, hint: '-90 to 90',
                keyboard: const TextInputType.numberWithOptions(decimal: true, signed: true), fieldKey: const Key('prop-lat')),
            LabeledFieldRow(
                label: 'Longitude', controller: _lon, hint: '-180 to 180',
                keyboard: const TextInputType.numberWithOptions(decimal: true, signed: true), fieldKey: const Key('prop-lon')),
          ]),
          const FootnoteText('Coordinates of the property in decimal degrees, for example 24.8607 and 67.0011. There is no map here: a map needs the internet, and this system works without it.'),
          ErrorText(_error),
          PrimaryButton(title: editing ? 'Save Changes' : 'Register and Continue', loading: _busy, onPressed: _save),
          if (editing && widget.canDelete) DangerButton(title: 'Delete Property', onPressed: _busy ? null : _delete),
        ]),
      ),
    );
  }
}
