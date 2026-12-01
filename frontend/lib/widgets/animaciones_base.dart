import 'dart:async';
import 'package:flutter/material.dart';

class EtiquetaEstadoAnimada extends StatelessWidget {
  const EtiquetaEstadoAnimada({
    super.key,
    required this.texto,
    required this.color,
    this.enChip = false,
  });

  final String texto;
  final Color color;
  final bool enChip;

  @override
  Widget build(BuildContext context) {
    const duracion = Duration(milliseconds: 320);

    return AnimatedSwitcher(
      duration: duracion,
      switchInCurve: Curves.easeOutBack,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, animation) {
        return FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.86, end: 1.0).animate(animation),
            child: child,
          ),
        );
      },
      child: enChip
          ? AnimatedContainer(
              key: ValueKey('chip_${texto}_${color.toARGB32()}'),
              duration: duracion,
              curve: Curves.easeInOut,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                texto,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            )
          : AnimatedContainer(
              key: ValueKey('badge_${texto}_${color.toARGB32()}'),
              duration: duracion,
              curve: Curves.easeInOut,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                texto,
                style: TextStyle(
                  color: color,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
    );
  }
}

class AparicionEscalonada extends StatefulWidget {
  const AparicionEscalonada({
    super.key,
    required this.index,
    required this.child,
  });

  final int index;
  final Widget child;

  @override
  State<AparicionEscalonada> createState() => _AparicionEscalonadaState();
}

class _AparicionEscalonadaState extends State<AparicionEscalonada> {
  bool _visible = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    final retrasoMs = widget.index.clamp(0, 8) * 45;
    if (retrasoMs == 0) {
      _visible = true;
    } else {
      _timer = Timer(Duration(milliseconds: retrasoMs), () {
        if (mounted) {
          setState(() => _visible = true);
        }
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: _visible ? 1.0 : 0.0,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      child: AnimatedSlide(
        offset: _visible ? Offset.zero : const Offset(0, 0.08),
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}