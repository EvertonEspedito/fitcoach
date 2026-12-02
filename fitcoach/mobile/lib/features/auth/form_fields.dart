import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';

String? requiredText(String? value) =>
    (value ?? '').trim().isEmpty ? 'Campo obrigatório.' : null;

class EmailField extends StatelessWidget {
  const EmailField({super.key, required this.controller});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      keyboardType: TextInputType.emailAddress,
      autofillHints: const [AutofillHints.email],
      decoration: const InputDecoration(labelText: 'E-mail'),
      validator: (value) =>
          (value ?? '').trim().contains('@') ? null : 'Informe um e-mail válido.',
    );
  }
}

class PasswordField extends StatefulWidget {
  const PasswordField({super.key, required this.controller, required this.label});

  final TextEditingController controller;
  final String label;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: widget.controller,
      obscureText: _hidden,
      decoration: InputDecoration(
        labelText: widget.label,
        suffixIcon: IconButton(
          tooltip: _hidden ? 'Mostrar senha' : 'Ocultar senha',
          icon: Icon(_hidden ? Icons.visibility : Icons.visibility_off),
          onPressed: () => setState(() => _hidden = !_hidden),
        ),
      ),
      validator: (value) => (value ?? '').isEmpty ? 'Informe a senha.' : null,
    );
  }
}

/// Campo de data que abre o calendário.
class BirthDateField extends StatelessWidget {
  const BirthDateField({super.key, required this.value, required this.onChanged});

  final DateTime? value;
  final ValueChanged<DateTime> onChanged;

  @override
  Widget build(BuildContext context) {
    final selected = value;
    return InkWell(
      onTap: () async {
        final now = DateTime.now();
        final latest = DateTime(now.year - 18, now.month, now.day);
        final picked = await showDatePicker(
          context: context,
          firstDate: DateTime(now.year - 100, now.month, now.day + 1),
          lastDate: latest,
          initialDate: selected == null
              ? DateTime(now.year - 25)
              : DateTime(selected.year, selected.month, selected.day),
        );
        if (picked != null) onChanged(dateOnly(picked));
      },
      child: InputDecorator(
        decoration: const InputDecoration(
          labelText: 'Data de nascimento',
          suffixIcon: Icon(Icons.calendar_today),
        ),
        child: Text(selected == null ? 'Selecionar' : formatDate(selected)),
      ),
    );
  }
}
