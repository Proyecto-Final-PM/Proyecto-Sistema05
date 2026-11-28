import 'package:flutter/material.dart';

class BotonPrimarioFormulario extends StatelessWidget {
  final String texto;
  final IconData icono;
  final VoidCallback? onPressed;
  final bool cargando;

  const BotonPrimarioFormulario({
    super.key,
    required this.texto,
    required this.icono,
    required this.onPressed,
    this.cargando = false,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: FilledButton.icon(
        onPressed: cargando ? null : onPressed,
        icon: Icon(cargando ? Icons.hourglass_top : icono),
        label: Text(
          texto,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

class BotonSecundarioFormulario extends StatelessWidget {
  final String texto;
  final IconData icono;
  final VoidCallback? onPressed;

  const BotonSecundarioFormulario({
    super.key,
    required this.texto,
    required this.icono,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: OutlinedButton.icon(
        onPressed: onPressed,
        icon: Icon(icono),
        label: Text(texto),
      ),
    );
  }
}