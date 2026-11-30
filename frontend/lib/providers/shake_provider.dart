import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ShakeProvider extends ChangeNotifier {
  static const String _clave = 'sacudir_para_actualizar';

  bool _activado = false;
  bool _inicializado = false;

  bool get activado => _activado;
  bool get inicializado => _inicializado;

  Future<void> inicializar() async {
    final preferencias = await SharedPreferences.getInstance();

    _activado = preferencias.getBool(_clave) ?? false;
    _inicializado = true;

    notifyListeners();
  }

  Future<void> cambiarEstado(bool nuevoEstado) async {
    _activado = nuevoEstado;

    final preferencias = await SharedPreferences.getInstance();
    await preferencias.setBool(_clave, nuevoEstado);

    notifyListeners();
  }
}