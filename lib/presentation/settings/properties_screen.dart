import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../domain/property.dart';
import '../../main.dart' show RootGate;
import '../onboarding/property_form_screen.dart';
import '../session.dart';

// All properties of this person: switch, add (admin), edit (admin), delete (admin).
class PropertiesScreen extends StatefulWidget {
  const PropertiesScreen({super.key});

  @override
  State<PropertiesScreen> createState() => _PropertiesScreenState();
}

class _PropertiesScreenState extends State<PropertiesScreen> {
  List<Property> _list = [];
  bool _loaded = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await Session.container.properties.properties(Session.user!);
      if (mounted) setState(() { _list = list; _error = null; });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
    if (mounted) setState(() => _loaded = true);
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = Session.user!.isAdmin;
    return Scaffold(
      appBar: AppBar(title: const Text('Properties')),
      body: SafeArea(
        child: ScreenBody(onRefresh: _load, children: [
          ErrorText(_error),
          if (_loaded && _list.isEmpty) const EmptyCard(title: 'No properties', message: 'Nothing here yet.'),
          if (_list.isNotEmpty)
            FormCard(children: [
              for (final p in _list)
                ListTile(
                  key: Key('property-${p.name}'),
                  title: Text(p.name),
                  subtitle: p.address.isEmpty ? null : Text(p.address),
                  trailing: p.id == Session.property?.id
                      ? Icon(Icons.check, color: context.accent)
                      : null,
                  onTap: () async {
                    await Session.container.properties.select(p, Session.user!);
                    Session.property = p;
                    if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
                    RootGate.refresh();
                  },
                  onLongPress: isAdmin ? () => _edit(p) : null,
                ),
            ]),
          if (isAdmin) const FootnoteText('Tap a property to switch to it. Press and hold to edit or delete it.'),
          if (isAdmin)
            PrimaryButton(
              title: 'Add Property',
              onPressed: () async {
                await Navigator.push<void>(context, MaterialPageRoute(builder: (_) => const PropertyFormScreen(title: 'Add Property')));
                if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
                RootGate.refresh();
              },
            ),
        ]),
      ),
    );
  }

  Future<void> _edit(Property p) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (_) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.edit_outlined), title: const Text('Edit'), onTap: () => Navigator.pop(context, 'edit')),
          ListTile(leading: Icon(Icons.delete_outline, color: context.colors.danger), title: Text('Delete', style: TextStyle(color: context.colors.danger)), onTap: () => Navigator.pop(context, 'delete')),
        ]),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'edit') {
      await Navigator.push<void>(context, MaterialPageRoute(builder: (_) => PropertyFormScreen(editing: p)));
      await _load();
    } else {
      final ok = await confirm(context, title: 'Delete ${p.name}?', message: 'The property, its cameras, walls and alerts will be removed.', action: 'Delete', destructive: true);
      if (!ok) return;
      try {
        await Session.container.properties.delete(p, Session.user!);
        final next = await Session.container.properties.currentProperty(Session.user!);
        Session.property = next;
        if (next == null && mounted) Navigator.of(context).popUntil((r) => r.isFirst);
        RootGate.refresh();
        if (next != null) await _load();
      } catch (e) {
        if (mounted) setState(() => _error = e.toString());
      }
    }
  }
}
