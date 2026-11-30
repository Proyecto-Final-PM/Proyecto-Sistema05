import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:sensors_plus/sensors_plus.dart';

class ShakeDetector {
  ShakeDetector({
    required this.onShake,
    this.threshold = 15.0,
    this.cooldown = const Duration(seconds: 1),
  });

  final VoidCallback onShake;
  final double threshold;
  final Duration cooldown;

  StreamSubscription<AccelerometerEvent>? _subscription;
  DateTime _ultimaSacudida = DateTime.fromMillisecondsSinceEpoch(0);

  bool get disponible {
    if (kIsWeb) return false;

    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
  }

  bool get activo => _subscription != null;

  void iniciar() {
    if (!disponible || activo) return;

    _subscription = accelerometerEventStream().listen(
      _detectarSacudida,
      onError: (error) {
        debugPrint('Error al leer acelerómetro: $error');
        detener();
      },
    );
  }

  void _detectarSacudida(AccelerometerEvent evento) {
    final magnitud = sqrt(
      evento.x * evento.x +
          evento.y * evento.y +
          evento.z * evento.z,
    );

    if (magnitud < threshold) return;

    final ahora = DateTime.now();

    if (ahora.difference(_ultimaSacudida) < cooldown) return;

    _ultimaSacudida = ahora;
    onShake();
  }

  void detener() {
    _subscription?.cancel();
    _subscription = null;
  }

  void dispose() {
    detener();
  }
}