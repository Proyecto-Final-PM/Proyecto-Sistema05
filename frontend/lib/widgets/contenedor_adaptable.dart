import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_routes.dart';
import '../core/breakpoints.dart';
import '../models/enums.dart';
import '../providers/auth_provider.dart';

class DestinoNavegacion {
  final String etiqueta;
  final IconData icono;
  final IconData? iconoSeleccionado;

  const DestinoNavegacion({
    required this.etiqueta,
    required this.icono,
    this.iconoSeleccionado,
  });
}

class ContenedorAdaptable extends StatelessWidget {
  final Widget child;
  final List<DestinoNavegacion>? destinos;
  final int indiceSeleccionado;
  final ValueChanged<int>? onSeleccionarDestino;
  final bool mostrarNavegacionPrincipal;
  final PreferredSizeWidget? appBar;
  final Widget? floatingActionButton;
  final double anchoMaximo;

  const ContenedorAdaptable({
    super.key,
    required this.child,
    this.destinos,
    this.indiceSeleccionado = 0,
    this.onSeleccionarDestino,
    this.mostrarNavegacionPrincipal = false,
    this.appBar,
    this.floatingActionButton,
    this.anchoMaximo = Breakpoints.anchoMaximoContenido,
  });

  List<DestinoNavegacion> _destinosPorRol(RolUsuario? rol) {
    final lista = <DestinoNavegacion>[
      const DestinoNavegacion(
        etiqueta: 'Inicio',
        icono: Icons.home_outlined,
        iconoSeleccionado: Icons.home,
      ),
      const DestinoNavegacion(
        etiqueta: 'Listado',
        icono: Icons.list_alt_outlined,
        iconoSeleccionado: Icons.list_alt,
      ),
      const DestinoNavegacion(
        etiqueta: 'Nueva',
        icono: Icons.add_circle_outline,
        iconoSeleccionado: Icons.add_circle,
      ),
      const DestinoNavegacion(
        etiqueta: 'Perfil',
        icono: Icons.person_outline,
        iconoSeleccionado: Icons.person,
      ),
    ];

    if (rol == RolUsuario.operador) {
      lista.add(
        const DestinoNavegacion(
          etiqueta: 'Admin',
          icono: Icons.admin_panel_settings_outlined,
          iconoSeleccionado: Icons.admin_panel_settings,
        ),
      );
    }

    lista.add(
      const DestinoNavegacion(
        etiqueta: 'Salir',
        icono: Icons.logout_outlined,
        iconoSeleccionado: Icons.logout,
      ),
    );

    return lista;
  }

  Future<void> _navegarPrincipal(
    BuildContext context,
    int indice,
    RolUsuario? rol,
  ) async {
    final esOperador = rol == RolUsuario.operador;
    final indiceSalir = esOperador ? 5 : 4;

    if (indice == indiceSalir) {
      await context.read<AuthProvider>().logout();
      if (!context.mounted) return;
      Navigator.pushNamedAndRemoveUntil(
        context,
        AppRoutes.login,
        (route) => false,
      );
      return;
    }

    if (indice == indiceSeleccionado) return;

    switch (indice) {
      case 0:
        Navigator.pushNamedAndRemoveUntil(
          context,
          AppRoutes.principal,
          (route) => false,
        );
        break;
      case 1:
        Navigator.pushReplacementNamed(
          context,
          AppRoutes.listado,
          arguments: {
            'estado': null,
            'cancelada': null,
          },
        );
        break;
      case 2:
        Navigator.pushReplacementNamed(context, AppRoutes.formulario);
        break;
      case 3:
        Navigator.pushReplacementNamed(context, AppRoutes.perfil);
        break;
      case 4:
        if (esOperador) {
          Navigator.pushReplacementNamed(context, AppRoutes.administracion);
        }
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final anchoPantalla = size.width;
    final altoPantalla = size.height;
    final esCelular = Breakpoints.esCelular(anchoPantalla);
    final esEscritorio = Breakpoints.esEscritorio(anchoPantalla);
    final altoReducido = altoPantalla < 520;

    final rolUsuario = mostrarNavegacionPrincipal
        ? context.watch<AuthProvider>().usuario?.rol
        : null;

    final listaDestinos = mostrarNavegacionPrincipal
        ? _destinosPorRol(rolUsuario)
        : destinos;

    final manejadorSeleccion = mostrarNavegacionPrincipal
        ? (int indice) => _navegarPrincipal(context, indice, rolUsuario)
        : onSeleccionarDestino;

    final tieneNavegacion = listaDestinos != null &&
        listaDestinos.isNotEmpty &&
        manejadorSeleccion != null;

    final indiceSeguro = tieneNavegacion &&
            indiceSeleccionado >= 0 &&
            indiceSeleccionado < listaDestinos.length
        ? indiceSeleccionado
        : 0;

    final contenidoCentrado = Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: esEscritorio ? anchoMaximo : double.infinity,
        ),
        child: child,
      ),
    );

    if (!tieneNavegacion) {
      return Scaffold(
        appBar: appBar,
        body: SafeArea(child: contenidoCentrado),
        floatingActionButton: floatingActionButton,
      );
    }

    if (esCelular) {
      return Scaffold(
        appBar: appBar,
        body: SafeArea(child: contenidoCentrado),
        floatingActionButton: floatingActionButton,
        bottomNavigationBar: NavigationBar(
          selectedIndex: indiceSeguro,
          onDestinationSelected: manejadorSeleccion,
          destinations: listaDestinos
              .map(
                (d) => NavigationDestination(
                  icon: Icon(d.icono),
                  selectedIcon: Icon(d.iconoSeleccionado ?? d.icono),
                  label: d.etiqueta,
                ),
              )
              .toList(),
        ),
      );
    }

    return Scaffold(
      appBar: appBar,
      body: SafeArea(
        child: Row(
          children: [
            NavigationRail(
              selectedIndex: indiceSeguro,
              onDestinationSelected: manejadorSeleccion,
              extended: esEscritorio,
              labelType: esEscritorio
                  ? NavigationRailLabelType.none
                  : (altoReducido
                      ? NavigationRailLabelType.selected
                      : NavigationRailLabelType.all),
              destinations: listaDestinos
                  .map(
                    (d) => NavigationRailDestination(
                      icon: Icon(d.icono),
                      selectedIcon: Icon(d.iconoSeleccionado ?? d.icono),
                      label: Text(d.etiqueta),
                    ),
                  )
                  .toList(),
            ),
            const VerticalDivider(width: 1, thickness: 1),
            Expanded(child: contenidoCentrado),
          ],
        ),
      ),
      floatingActionButton: floatingActionButton,
    );
  }
}