import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets.dart';
import '../../providers.dart';
import 'form_fields.dart';

/// Dois passos: pedir o código por e-mail e definir a nova senha.
class PasswordResetPage extends ConsumerStatefulWidget {
  const PasswordResetPage({super.key});

  @override
  ConsumerState<PasswordResetPage> createState() => _PasswordResetPageState();
}

class _PasswordResetPageState extends ConsumerState<PasswordResetPage> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  bool _codeSent = false;
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final api = ref.read(apiProvider);
    final email = _email.text.trim();
    try {
      if (!_codeSent) {
        await api.post('auth/password-reset/', {'email': email});
        if (!mounted) return;
        setState(() => _codeSent = true);
        showMessage(context, 'Se o e-mail estiver cadastrado, o código foi enviado.');
      } else {
        await api.post('auth/password-reset/confirm/', {
          'email': email,
          'code': _code.text.trim(),
          'new_password': _password.text,
        });
        if (!mounted) return;
        showMessage(context, 'Senha alterada. Entre com a nova senha.');
        context.pop();
      }
    } catch (error) {
      if (mounted) showMessage(context, errorText(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Recuperar senha')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            EmailField(controller: _email),
            if (_codeSent) ...[
              const SizedBox(height: 16),
              TextFormField(
                controller: _code,
                keyboardType: TextInputType.number,
                maxLength: 6,
                decoration: const InputDecoration(labelText: 'Código de 6 dígitos'),
                validator: (value) => RegExp(r'^[0-9]{6}$').hasMatch((value ?? '').trim())
                    ? null
                    : 'Informe os 6 dígitos.',
              ),
              PasswordField(controller: _password, label: 'Nova senha'),
            ],
            const SizedBox(height: 24),
            BusyButton(
              busy: _busy,
              label: _codeSent ? 'Alterar senha' : 'Enviar código',
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}
