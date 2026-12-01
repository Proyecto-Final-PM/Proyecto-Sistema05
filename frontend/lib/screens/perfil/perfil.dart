import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/breakpoints.dart';
import '../../models/enums.dart';
import '../../providers/auth_provider.dart';
import '../../providers/shake_provider.dart';
import '../../providers/theme_provider.dart';
import '../../widgets/contenedor_adaptable.dart';
import '../../widgets/indicadores_animados.dart';

class PerfilScreen extends StatelessWidget {
  const PerfilScreen({super.key});

  double _anchoMaximoPerfil(double anchoPantalla) {
    if (Breakpoints.esCelular(anchoPantalla)) {
      return double.infinity;
    }
    if (Breakpoints.esTableta(anchoPantalla)) {
      return 620;
    }
    return 720;
  }

  EdgeInsets _paddingContenido(double anchoPantalla, bool esApaisado) {
    final horizontal = Breakpoints.esCelular(anchoPantalla)
        ? 16.0
        : Breakpoints.esTableta(anchoPantalla)
            ? 24.0
            : 32.0;
    final vertical = esApaisado ? 12.0 : 20.0;
    return EdgeInsets.symmetric(horizontal: horizontal, vertical: vertical);
  }

  @override
  Widget build(BuildContext context) {
    final usuario = context.watch<AuthProvider>().usuario;
    final themeProvider = context.watch<ThemeProvider>();
    final shakeProvider = context.watch<ShakeProvider>();

    if (usuario == null) {
      return const Scaffold(
        body: IndicadorCargaAnimado(mensaje: 'Cargando perfil...'),
      );
    }

    final size = MediaQuery.sizeOf(context);
    final anchoPantalla = size.width;
    final esApaisado = size.width > size.height;
    final esCelular = Breakpoints.esCelular(anchoPantalla);

    return ContenedorAdaptable(
      mostrarNavegacionPrincipal: true,
      indiceSeleccionado: 3,
      anchoMaximo: Breakpoints.anchoMaximoContenido,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text(
          'Mi perfil',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: _anchoMaximoPerfil(anchoPantalla),
          ),
          child: ListView(
            padding: _paddingContenido(anchoPantalla, esApaisado),
            children: [
              SizedBox(height: esApaisado ? 8 : 16),

              CircleAvatar(
                radius: esCelular ? 42 : 48,
                backgroundColor:
                    Theme.of(context).colorScheme.primaryContainer,
                child: Icon(
                  Icons.person,
                  size: esCelular ? 46 : 52,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),

              const SizedBox(height: 14),

              Text(
                usuario.nombre,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.headlineSmall,
              ),

              const SizedBox(height: 8),

              Center(
                child: Chip(
                  avatar: Icon(
                    usuario.rol == RolUsuario.operador
                        ? Icons.admin_panel_settings
                        : Icons.person_outline,
                  ),
                  label: Text(
                    usuario.rol.etiquetaVisible,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),

              SizedBox(height: esApaisado ? 16 : 24),

              Card(
                child: Padding(
                  padding: EdgeInsets.all(esCelular ? 12 : 16),
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.badge_outlined),
                        title: const Text('Nombre'),
                        subtitle: Text(
                          usuario.nombre,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const Divider(),
                      ListTile(
                        leading: const Icon(Icons.email_outlined),
                        title: const Text('Correo electrónico'),
                        subtitle: Text(
                          usuario.correo,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const Divider(),
                      ListTile(
                        leading: const Icon(Icons.person_outline),
                        title: const Text('Tipo de usuario'),
                        subtitle: Text(
                          usuario.rol.etiquetaVisible,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 16),

              Card(
                child: SwitchListTile(
                  secondary: Icon(
                    themeProvider.isDarkMode
                        ? Icons.dark_mode
                        : Icons.light_mode,
                  ),
                  title: const Text('Tema oscuro'),
                  subtitle: Text(
                    themeProvider.isDarkMode
                        ? 'Modo oscuro activado'
                        : 'Modo claro activado',
                  ),
                  value: themeProvider.isDarkMode,
                  onChanged: (value) {
                    themeProvider.cambiarTema(value);
                  },
                ),
              ),

              const SizedBox(height: 12),

              Card(
                child: SwitchListTile(
                  secondary: const Icon(Icons.vibration),
                  title: const Text('Sacudir para actualizar'),
                  subtitle: Text(
                    shakeProvider.activado
                        ? 'Activado: sacude el teléfono en el listado'
                        : 'Desactivado',
                  ),
                  value: shakeProvider.activado,
                  onChanged: (value) {
                    shakeProvider.cambiarEstado(value);
                  },
                ),
              ),

              SizedBox(height: esApaisado ? 12 : 20),
            ],
          ),
        ),
      ),
    );
  }
}