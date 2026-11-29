import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../domain/property.dart';
import '../../main.dart' show RootGate;
import '../onboarding/property_form_screen.dart';
import '../session.dart';

// Your properties, as in the iOS app: a tap switches to one; with "Edit" on, a tap opens it to change or delete it.
class PropertiesScreen extends StatefulWidget {
  const PropertiesScreen({super.key});

  @override
  State<PropertiesScreen> createState() => _PropertiesScreenState();
}

class _PropertiesScreenState extends State<PropertiesScreen> {
  List<Property> _list = [];
  bool _editing = false;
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
  }

  // Another property (or changed details): the app shows the current one everywhere, so it starts fresh.
  void _restart() {
    Navigator.of(context).popUntil((r) => r.isFirst);
    RootGate.refresh();
  }

  Future<void> _tap(Property p) async {
    if (_editing) {
      final result = await Navigator.push<Object>(context, MaterialPageRoute(builder: (_) => PropertyFormScreen(editing: p, canDelete: true)));
      if (!mounted) return;
      if (result == 'deleted' && Session.property?.id == p.id) {
        final next = await Session.container.properties.currentProperty(Session.user!);
        Session.property = next; // none left: the app goes back to "Add your first property"
        if (mounted) _restart();
      } else {
        await _load();
      }
      return;
    }
    if (p.id == Session.property?.id) return;
    await Session.container.properties.select(p, Session.user!);
    Session.property = p;
    if (mounted) _restart();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Properties'), actions: [
          TextButton(onPressed: () => setState(() => _editing = !_editing), child: Text(_editing ? 'Done' : 'Edit')),
        ]),
        body: SafeArea(
          child: ScreenBody(onRefresh: _load, children: [
            const SectionHeader('Your properties'),
            FormCard(children: [
              for (final p in _list)
                TwoLineRow(
                  key: Key('property-${p.name}'),
                  title: p.name,
                  subtitle: p.address,
                  trailing: _editing
                      ? Icon(Icons.edit, size: 20, color: context.accent)
                      : (p.id == Session.property?.id ? Icon(Icons.check, color: context.accent) : null),
                  onTap: () => _tap(p),
                ),
            ]),
            const FootnoteText('Tap a property to switch to it. Each property has its own cameras, walls, laser grids and drones.'),
            ErrorText(_error),
            PrimaryButton(
              title: 'Add Property',
              onPressed: () async {
                await Navigator.push<Object>(context, MaterialPageRoute(builder: (_) => const PropertyFormScreen()));
                if (mounted) _restart();
              },
            ),
          ]),
        ),
      );
}
