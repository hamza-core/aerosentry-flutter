import 'package:flutter/material.dart';

import '../../core/widgets.dart';
import '../../main.dart' show RootGate;
import '../session.dart';

// Creates an administrator account (guards are created by their administrator).
class CreateAccountScreen extends StatefulWidget {
  const CreateAccountScreen({super.key});

  @override
  State<CreateAccountScreen> createState() => _CreateAccountScreenState();
}

class _CreateAccountScreenState extends State<CreateAccountScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _email, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _create() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await Session.createAccount(_name.text, _email.text, _password.text, _confirm.text);
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
      RootGate.refresh(); // the root screen now shows the next step
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Create Account')),
        body: SafeArea(
          child: ScreenBody(children: [
            const FootnoteText('Create an administrator account. You add guards later from Settings.'),
            FormCard(children: [
              LabeledFieldRow(label: 'Name', controller: _name, hint: 'Full name', fieldKey: const Key('name')),
              LabeledFieldRow(label: 'Email', controller: _email, hint: 'name@example.com', keyboard: TextInputType.emailAddress, fieldKey: const Key('email')),
              LabeledFieldRow(label: 'Password', controller: _password, hint: 'At least 8 characters', obscure: true, fieldKey: const Key('password')),
              LabeledFieldRow(label: 'Confirm', controller: _confirm, hint: 'Repeat password', obscure: true, fieldKey: const Key('confirm')),
            ]),
            ErrorText(_error),
            PrimaryButton(title: 'Create Account', loading: _busy, onPressed: _create),
          ]),
        ),
      );
}
