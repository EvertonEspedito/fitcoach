import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/widgets.dart';
import '../../providers.dart';
import 'form_fields.dart';

class RegisterPage extends ConsumerStatefulWidget {
  const RegisterPage({super.key});

  @override
  ConsumerState<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends ConsumerState<RegisterPage> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _username = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  DateTime? _birthDate;
  bool _accepted = false;
  bool _busy = false;

  @override
  void dispose() {
    for (final controller in [_name, _username, _email, _password]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final birthDate = _birthDate;
    if (birthDate == null) return showMessage(context, 'Informe a data de nascimento.');
    if (!_accepted) {
      return showMessage(context, 'É preciso aceitar os termos e a política de privacidade.');
    }
    setState(() => _busy = true);
    try {
      await ref.read(authProvider.notifier).register({
        'name': _name.text.trim(),
        'username': _username.text.trim(),
        'email': _email.text.trim(),
        'password': _password.text,
        'birth_date': isoDate(birthDate),
        'accept_terms': true,
      });
    } catch (error) {
      if (mounted) showMessage(context, errorText(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 16);
    return Scaffold(
      appBar: AppBar(title: const Text('Criar conta')),
      body: Form(
        key: _form,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              TextFormField(
                controller: _name,
                maxLength: 120,
                decoration: const InputDecoration(labelText: 'Nome', counterText: ''),
                validator: requiredText,
              ),
              gap,
              TextFormField(
                controller: _username,
                maxLength: 30,
                autocorrect: false,
                decoration: const InputDecoration(
                  labelText: 'Nome de usuário',
                  helperText: 'Letras, números, ponto e sublinhado.',
                  counterText: '',
                ),
                validator: (value) =>
                    RegExp(r'^[A-Za-z0-9_.]{3,30}$').hasMatch((value ?? '').trim())
                        ? null
                        : 'Use de 3 a 30 caracteres válidos.',
              ),
              gap,
              EmailField(controller: _email),
              gap,
              PasswordField(controller: _password, label: 'Senha (mínimo de 8 caracteres)'),
              gap,
              BirthDateField(
                value: _birthDate,
                onChanged: (value) => setState(() => _birthDate = value),
              ),
              CheckboxListTile(
                value: _accepted,
                onChanged: (value) => setState(() => _accepted = value ?? false),
                title: const Text('Aceito os termos de uso e a política de privacidade'),
                subtitle: const Text('Documentos em versão de rascunho.'),
                controlAffinity: ListTileControlAffinity.leading,
              ),
              gap,
              BusyButton(busy: _busy, label: 'Cadastrar', onPressed: _submit),
              gap,
              Text(
                'Uso permitido a partir de 18 anos.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
