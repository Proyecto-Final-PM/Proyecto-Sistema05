
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_routes.dart';
import '../../models/enums.dart';
import '../../providers/auth_provider.dart';
import '../../providers/solicitud_provider.dart';
import '../../models/usuario.dart';

class PrincipalScreen extends StatefulWidget {
  const PrincipalScreen({super.key});

  @override
  State<PrincipalScreen> createState() => _PrincipalScreenState();
}

class _PrincipalScreenState extends State<PrincipalScreen> {
  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      context.read<SolicitudProvider>().cargarResumen();
    });
  }

@override
  Widget build(BuildContext context) {
    final usuario = context.watch<AuthProvider>().usuario;
    final provider = context.watch<SolicitudProvider>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Pantalla Principal'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '¡Hola, ${usuario?.nombre ?? 'Usuario'}!',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Rol: ${usuario?.rol.etiquetaVisible ?? 'Usuario'}',
                  ),
                  const SizedBox(height: 24),
                  if (provider.cargandoResumen)
                    const Center(
                      child: CircularProgressIndicator(),
                    )
                  else if (provider.errorResumen != null)
                    _construirError(provider)
                  else
                    _construirResumen(provider),
                  const SizedBox(height: 24),
                  _construirAcciones(usuario),
                ],
              ),
            ),
          ),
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
            Text(provider.errorResumen!),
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
            final columnas = ancho >= 900
                ? 3
                : ancho >= 600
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
                childAspectRatio: columnas == 1 ? 3.2 : 2.2,
              ),
              itemBuilder: (context, index) {
                final tarjeta = tarjetas[index];

                return _construirTarjetaResumen(
                  titulo: tarjeta.$1,
                  cantidad: tarjeta.$2,
                  icono: tarjeta.$3,
                  color: tarjeta.$4,
                  estado: tarjeta.$5,
                  cancelada: tarjeta.$6,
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
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  icono,
                  color: color,
                  size: 28,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      titulo,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      cantidad.toString(),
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

  Widget _construirAcciones(Usuario? usuario) {
    final acciones = [
      (
        'Nueva solicitud',
        Icons.add_circle_outline,
        AppRoutes.formulario,
      ),
      (
        'Ver todas las solicitudes',
        Icons.list_alt,
        AppRoutes.listado,
      ),
      (
        'Mi perfil',
        Icons.person_outline,
        AppRoutes.perfil,
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Acciones rápidas',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: acciones.map((accion) {
            return SizedBox(
              width: 220,
              child: OutlinedButton.icon(
                onPressed: () {
                  if (accion.$3 == AppRoutes.listado) {
                    Navigator.pushNamed(
                      context,
                      AppRoutes.listado,
                      arguments: {
                        'estado': null,
                        'cancelada': null,
                      },
                    );
                  } else {
                    Navigator.pushNamed(context, accion.$3);
                  }
                },
                icon: Icon(accion.$2),
                label: Text(accion.$1),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 16),
        if (usuario?.rol == RolUsuario.operador)
          SizedBox(
            width: 220,
            child: OutlinedButton.icon(
              onPressed: () {
                Navigator.pushNamed(
                  context,
                  AppRoutes.administracion,
                );
              },
              icon: const Icon(Icons.admin_panel_settings_outlined),
              label: const Text('Administración'),
            ),
          ),
        const SizedBox(height: 16),
        SizedBox(
          width: 220,
          child: OutlinedButton.icon(
            onPressed: () async {
              await context.read<AuthProvider>().logout();

              if (!mounted) return;

              Navigator.pushNamedAndRemoveUntil(
                context,
                AppRoutes.login,
                (route) => false,
              );
            },
            icon: const Icon(Icons.logout),
            label: const Text('Cerrar sesión'),
          ),
        ),
      ],
    );
  }
}
