import 'package:flutter/material.dart';

class BarraProgresoFlujo extends StatefulWidget {
  const BarraProgresoFlujo({
    super.key,
    required this.progreso,
    this.etiquetaEstado,
    this.cancelada = false,
  });

  /// Valor entre 0.0 (solicitada) y 1.0 (finalizada).
  final double progreso;
  final String? etiquetaEstado;
  final bool cancelada;

  @override
  State<BarraProgresoFlujo> createState() => _BarraProgresoFlujoState();
}

class _BarraProgresoFlujoState extends State<BarraProgresoFlujo>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late Animation<double> _animacionProgreso;

  @override
  void initState() {
    super.initState();
    final objetivo = widget.progreso.clamp(0.0, 1.0);
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
      value: objetivo,
    );
    _animacionProgreso = Tween<double>(
      begin: objetivo,
      end: objetivo,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
  }

  @override
  void didUpdateWidget(covariant BarraProgresoFlujo oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nuevoObjetivo = widget.progreso.clamp(0.0, 1.0);
    if (nuevoObjetivo != oldWidget.progreso.clamp(0.0, 1.0) ||
        widget.cancelada != oldWidget.cancelada) {
      final reducirAnimaciones = MediaQuery.disableAnimationsOf(context);
      _animacionProgreso =
          Tween<double>(begin: _controller.value, end: nuevoObjetivo).animate(
            CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
          );
      if (reducirAnimaciones) {
        _controller.value = nuevoObjetivo;
      } else {
        _controller.forward(from: 0.0);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final colorBarra = widget.cancelada
        ? tema.colorScheme.error
        : tema.colorScheme.primary;

    return AnimatedBuilder(
      animation: _animacionProgreso,
      builder: (context, child) {
        final valorActual = _animacionProgreso.value.clamp(0.0, 1.0);
        final pctActual = (valorActual * 100).round();

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    widget.etiquetaEstado ?? 'Progreso del flujo',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tema.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  '$pctActual%',
                  style: tema.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: colorBarra,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: valorActual,
                minHeight: 8,
                color: colorBarra,
                backgroundColor: colorBarra.withValues(alpha: 0.15),
              ),
            ),
          ],
        );
      },
    );
  }
}
