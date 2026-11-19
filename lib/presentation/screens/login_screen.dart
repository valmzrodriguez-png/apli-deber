import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../controllers/auth_controller.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _groupController = TextEditingController();

  bool _saving = false;
  bool _showGroup = false;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _groupController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 32),
          children: <Widget>[
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                gradient: const LinearGradient(
                  colors: <Color>[Color(0xFF5B4BDB), Color(0xFF8E7CFF)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: const Color(0xFF5B4BDB).withValues(alpha: 0.28),
                    blurRadius: 22,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: const Icon(
                Icons.school_rounded,
                color: Colors.white,
                size: 38,
              ),
            ),
            const SizedBox(height: 22),
            Text(
              'Bienvenido a ApliDeber',
              style: TextStyle(
                fontSize: 27,
                fontWeight: FontWeight.w800,
                color: theme.colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Inicia con tu nombre o correo para personalizar tu espacio de estudio, tus recordatorios y tu grupo académico.',
              style: TextStyle(
                fontSize: 13.5,
                height: 1.45,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 28),
            Form(
              key: _formKey,
              child: Column(
                children: <Widget>[
                  TextFormField(
                    controller: _nameController,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: '¿Cómo te llamas?',
                      hintText: 'Ej. Ana Martínez',
                      prefixIcon: Icon(Icons.person_outline_rounded),
                    ),
                    validator: (String? value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Escribe tu nombre';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.done,
                    decoration: const InputDecoration(
                      labelText: 'Correo (opcional)',
                      hintText: 'ana@correo.com',
                      prefixIcon: Icon(Icons.alternate_email_rounded),
                    ),
                    validator: (String? value) {
                      final String email = (value ?? '').trim();
                      if (email.isEmpty) return null;
                      final bool valid = RegExp(
                        r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
                      ).hasMatch(email);
                      return valid ? null : 'Escribe un correo válido';
                    },
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () {
                        setState(() => _showGroup = !_showGroup);
                      },
                      icon: Icon(
                        _showGroup
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        size: 18,
                      ),
                      label: const Text('Tengo un código de grupo'),
                    ),
                  ),
                  if (_showGroup)
                    TextFormField(
                      controller: _groupController,
                      textCapitalization: TextCapitalization.characters,
                      decoration: const InputDecoration(
                        labelText: 'Código de grupo',
                        hintText: 'Ej. A1B2C3',
                        prefixIcon: Icon(Icons.groups_rounded),
                      ),
                    ),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: _saving ? null : _submit,
                    icon: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.arrow_forward_rounded),
                    label: Text(_saving ? 'Entrando…' : 'Entrar a ApliDeber'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 26),
            const _FeatureTile(
              icon: Icons.pets_rounded,
              title: 'Tu gato académico',
              subtitle:
                  'Te avisará cuando tengas tareas pendientes o vencidas.',
            ),
            const SizedBox(height: 12),
            const _FeatureTile(
              icon: Icons.auto_awesome_rounded,
              title: 'Estudio con IA',
              subtitle:
                  'Resúmenes, mapas mentales, flashcards y transcripciones.',
            ),
            const SizedBox(height: 12),
            const _FeatureTile(
              icon: Icons.groups_rounded,
              title: 'Plan grupal',
              subtitle:
                  'Comparte tareas con tu familia, pareja o equipo de estudio.',
            ),
            const SizedBox(height: 22),
            Text(
              'Tu información se guarda localmente en este dispositivo.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    final AuthController auth = context.read<AuthController>();
    final String group = _groupController.text.trim();
    try {
      await auth.signIn(
        name: _nameController.text,
        email: _emailController.text,
      );
      if (group.isNotEmpty) {
        await auth.joinGroup(group);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

class _FeatureTile extends StatelessWidget {
  const _FeatureTile({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: theme.colorScheme.primary.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, size: 21, color: theme.colorScheme.primary),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                title,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.35,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
