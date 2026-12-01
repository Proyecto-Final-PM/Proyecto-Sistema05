import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_routes.dart';
import '../../core/breakpoints.dart';
import '../../models/enums.dart';
import '../../providers/auth_provider.dart';
import '../../providers/solicitud_provider.dart';
import '../../widgets/animaciones_base.dart';
import '../../widgets/contenedor_adaptable.dart';
import '../../widgets/indicadores_animados.dart';

class PrincipalScreen extends StatefulWidget {
  const PrincipalScreen({super.key});

  @override
  State<PrincipalScreen> createState() => _PrincipalScreenState();
}

class _PrincipalScreenState extends State<PrincipalScreen> {
  int _indiceActual = 0;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      context.read<SolicitudProvider>().cargarResumen();
    });
  }

  List<DestinoNavegacion> _obtenerDestinos(RolUsuario? rol) {
    final destinos = <DestinoNavegacion>[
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
      destinos.add(
        const DestinoNavegacion(
          etiqueta: 'Admin',
          icono: Icons.admin_panel_settings_outlined,
          iconoSeleccionado: Icons.admin_panel_settings,
        ),
      );
    }

    destinos.add(
      const DestinoNavegacion(
        etiqueta: 'Salir',
        icono: Icons.logout_outlined,
        iconoSeleccionado: Icons.logout,
      ),
    );

    return destinos;
  }

  Future<void> _cerrarSesion() async {
    await context.read<AuthProvider>().logout();

    if (!mounted) return;

    Navigator.pushNamedAndRemoveUntil(
      context,
      AppRoutes.login,
      (route) => false,
    );
  }

  Future<void> _alSeleccionarDestino(int indice, RolUsuario? rol) async {
    final esOperador = rol == RolUsuario.operador;
    final indiceSalir = esOperador ? 5 : 4;

    if (indice == indiceSalir) {
      await _cerrarSesion();
      return;
    }

    if (indice == 0) {
      setState(() => _indiceActual = 0);
      return;
    }

    if (indice == 1) {
      Navigator.pushNamed(
        context,
        AppRoutes.listado,
        arguments: {
          'estado': null,
          'cancelada': null,
        },
      );
      return;
    }

    if (indice == 2) {
      Navigator.pushNamed(context, AppRoutes.formulario);
      return;
    }

    if (indice == 3) {
      Navigator.pushNamed(context, AppRoutes.perfil);
      return;
    }

    if (esOperador && indice == 4) {
      Navigator.pushNamed(context, AppRoutes.administracion);
    }
  }

  @override
  Widget build(BuildContext context) {
    final usuario = context.watch<AuthProvider>().usuario;
    final provider = context.watch<SolicitudProvider>();
    final destinos = _obtenerDestinos(usuario?.rol);
    final indiceSeguro = _indiceActual < destinos.length ? _indiceActual : 0;
    final size = MediaQuery.sizeOf(context);
    final esCelular = Breakpoints.esCelular(size.width);
    final esApaisado = size.width > size.height;

    return ContenedorAdaptable(
      appBar: AppBar(
        title: const Text(
          'Pantalla Principal',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      destinos: destinos,
      indiceSeleccionado: indiceSeguro,
      onSeleccionarDestino: (indice) =>
          _alSeleccionarDestino(indice, usuario?.rol),
      anchoMaximo: Breakpoints.anchoMaximoContenido,
      child: SingleChildScrollView(
        padding: EdgeInsets.symmetric(
          horizontal: esCelular ? 16 : 24,
          vertical: esApaisado ? 14 : 20,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '¡Hola, ${usuario?.nombre ?? 'Usuario'}!',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 8),
            Text(
              'Rol: ${usuario?.rol.etiquetaVisible ?? 'Usuario'}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            SizedBox(height: esApaisado ? 16 : 24),
            if (provider.cargandoResumen)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: IndicadorCargaAnimado(compacto: true),
              )
            else if (provider.errorResumen != null)
              _construirError(provider)
            else
              _construirResumen(provider),
          ],
        ),
      ),
    );
  }

  Widget _construirError(SolicitudProvider provider) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            const Text('No se pudo cargar el resumen.'),
            const SizedBox(height: 8),
            Text(
              provider.errorResumen!,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: provider.cargarResumen,
              child: const Text('Reintentar'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _construirResumen(SolicitudProvider provider) {
    final tarjetas = [
      (
        'Solicitadas',
        provider.totalSolicitadas,
        Icons.assignment_outlined,
        Colors.orange,
        'solicitada',
        false,
      ),
      (
        'Aceptadas',
        provider.totalAceptadas,
        Icons.check_circle_outline,
        Colors.blue,
        'aceptada',
        false,
      ),
      (
        'En recolección',
        provider.totalEnRecoleccion,
        Icons.local_shipping_outlined,
        Colors.purple,
        'en_recoleccion',
        false,
      ),
      (
        'Finalizadas',
        provider.totalFinalizadas,
        Icons.task_alt,
        Colors.green,
        'finalizada',
        false,
      ),
      (
        'Canceladas',
        provider.totalCanceladas,
        Icons.cancel_outlined,
        Colors.red,
        null,
        true,
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Resumen de solicitudes',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final ancho = constraints.maxWidth;
            final columnas = ancho >= Breakpoints.escritorioMinimo
                ? 3
                : ancho >= Breakpoints.movilMaximo
                    ? 2
                    : 1;

            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: tarjetas.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columnas,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: columnas == 1 ? 2.4 : 2.1,
              ),
              itemBuilder: (context, index) {
                final tarjeta = tarjetas[index];

                return AparicionEscalonada(
                  index: index,
                  child: _construirTarjetaResumen(
                    titulo: tarjeta.$1,
                    cantidad: tarjeta.$2,
                    icono: tarjeta.$3,
                    color: tarjeta.$4,
                    estado: tarjeta.$5,
                    cancelada: tarjeta.$6,
                  ),
                );
              },
            );
          },
        ),
      ],
    );
  }

  Widget _construirTarjetaResumen({
    required String titulo,
    required int cantidad,
    required IconData icono,
    required Color color,
    required String? estado,
    required bool cancelada,
  }) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          Navigator.pushNamed(
            context,
            AppRoutes.listado,
            arguments: {
              'estado': estado,
              'cancelada': cancelada,
            },
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  icono,
                  color: color,
                  size: 26,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      titulo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      cantidad.toString(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.arrow_forward_ios, size: 16),
            ],
          ),
        ),
      ),
    );
  }
}