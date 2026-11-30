import 'package:flutter/material.dart';
import '../core/breakpoints.dart';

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
  final PreferredSizeWidget? appBar;
  final Widget? floatingActionButton;
  final double anchoMaximo;

  const ContenedorAdaptable({
    super.key,
    required this.child,
    this.destinos,
    this.indiceSeleccionado = 0,
    this.onSeleccionarDestino,
    this.appBar,
    this.floatingActionButton,
    this.anchoMaximo = Breakpoints.anchoMaximoContenido,
  });

  @override
  Widget build(BuildContext context) {
    final anchoPantalla = MediaQuery.sizeOf(context).width;
    final esCelular = Breakpoints.esCelular(anchoPantalla);
    final esEscritorio = Breakpoints.esEscritorio(anchoPantalla);
    final tieneNavegacion =
        destinos != null && destinos!.isNotEmpty && onSeleccionarDestino != null;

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
          selectedIndex: indiceSeleccionado,
          onDestinationSelected: onSeleccionarDestino,
          destinations: destinos!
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
              selectedIndex: indiceSeleccionado,
              onDestinationSelected: onSeleccionarDestino,
              extended: esEscritorio,
              labelType: esEscritorio
                  ? NavigationRailLabelType.none
                  : NavigationRailLabelType.all,
              destinations: destinos!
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