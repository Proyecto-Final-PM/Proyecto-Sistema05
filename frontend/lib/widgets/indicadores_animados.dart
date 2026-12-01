import 'package:flutter/material.dart';

class IndicadorCargaAnimado extends StatelessWidget {
  const IndicadorCargaAnimado({
    super.key,
    this.mensaje,
    this.compacto = false,
  });

  final String? mensaje;
  final bool compacto;

  @override
  Widget build(BuildContext context) {
    final reducirAnimaciones = MediaQuery.disableAnimationsOf(context);
    final tema = Theme.of(context);

    final contenido = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: compacto ? 22 : 34,
          height: compacto ? 22 : 34,
          child: CircularProgressIndicator(
            strokeWidth: compacto ? 2.5 : 3.2,
            color: tema.colorScheme.primary,
          ),
        ),
        if (mensaje != null && mensaje!.trim().isNotEmpty) ...[
          SizedBox(height: compacto ? 8 : 12),
          Text(
            mensaje!,
            textAlign: TextAlign.center,
            style: tema.textTheme.bodyMedium?.copyWith(
              color: tema.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );

    if (reducirAnimaciones) {
      return Center(child: contenido);
    }

    return Center(
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0.0, end: 1.0),
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
        builder: (context, valor, child) {
          return Opacity(
            opacity: valor,
            child: Transform.scale(
              scale: 0.94 + (0.06 * valor),
              child: child,
            ),
          );
        },
        child: contenido,
      ),
    );
  }
}

class IndicadorExitoAnimado extends StatelessWidget {
  const IndicadorExitoAnimado({
    super.key,
    required this.mensaje,
    this.subtitulo,
  });

  final String mensaje;
  final String? subtitulo;

  @override
  Widget build(BuildContext context) {
    final reducirAnimaciones = MediaQuery.disableAnimationsOf(context);
    final tema = Theme.of(context);
    final colorExito = tema.colorScheme.primary;

    final tarjeta = Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: colorExito.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colorExito.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: colorExito,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.check,
              color: Colors.white,
              size: 18,
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  mensaje,
                  style: tema.textTheme.titleSmall?.copyWith(
                    color: colorExito,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (subtitulo != null && subtitulo!.trim().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitulo!,
                    style: tema.textTheme.bodySmall?.copyWith(
                      color: tema.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );

    if (reducirAnimaciones) {
      return tarjeta;
    }

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutBack,
      builder: (context, valor, child) {
        return Opacity(
          opacity: valor.clamp(0.0, 1.0),
          child: Transform.scale(
            scale: 0.88 + (0.12 * valor),
            child: child,
          ),
        );
      },
      child: tarjeta,
    );
  }
}