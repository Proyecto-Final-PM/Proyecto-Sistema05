import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../widgets/indicadores_animados.dart';

import '../../providers/auth_provider.dart';
import '../login/login.dart';
import '../principal/principal.dart';

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  @override
  Widget build(BuildContext context) {
    return Consumer<AuthProvider>(
      builder: (context, auth, child) {
        if (auth.isInitializing) {
          return const Scaffold(
            body: IndicadorCargaAnimado(mensaje: 'Verificando sesión...'),
          );
        }

        if (auth.isAuthenticated) {
          return const PrincipalScreen();
        }

        return const LoginScreen();
      },
    );
  }
}
