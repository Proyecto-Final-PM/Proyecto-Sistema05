import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/app_routes.dart';
import 'package:frontend/models/categoria.dart';
import 'package:frontend/models/enums.dart';
import 'package:frontend/models/solicitud.dart';
import 'package:frontend/models/usuario.dart';
import 'package:frontend/providers/auth_provider.dart';
import 'package:frontend/providers/solicitud_provider.dart';
import 'package:frontend/screens/formulario/formulario.dart';
import 'package:frontend/screens/listado/listado.dart';
import 'package:frontend/services/api_service.dart';
import 'package:frontend/services/solicitud_service.dart';
import 'package:provider/provider.dart';
import 'package:frontend/providers/shake_provider.dart';

const papel = Categoria(id: 9, nombre: 'Papel');
const vidrio = Categoria(id: 23, nombre: 'Vidrio');

Solicitud solicitud({
  int usuarioId = 1,
  int categoriaId = 9,
  EstadoSolicitud estado = EstadoSolicitud.solicitada,
  bool cancelada = false,
}) => Solicitud(
  id: 15,
  usuarioId: usuarioId,
  categoriaId: categoriaId,
  descripcion: 'Papel para reciclar',
  direccion: 'Calle de prueba',
  latitud: 21.8818,
  longitud: -102.2916,
  estado: estado,
  cancelada: cancelada,
);

class SesionDePrueba extends AuthProvider {
  SesionDePrueba(this.usuario);

  @override
  final Usuario? usuario;
}

class ServicioDePrueba extends SolicitudService {
  ServicioDePrueba(this.fila);

  Solicitud fila;
  List<Categoria> catalogo = [papel, vidrio];
  ApiException? errorCatalogo;
  ApiException? errorGuardar;
  Completer<void>? esperaGuardado;
  int lecturasListado = 0;
  int creaciones = 0;
  int ediciones = 0;

  @override
  Future<List<Categoria>> listarCategorias() async {
    if (errorCatalogo case final error?) throw error;
    return catalogo;
  }

  @override
  Future<List<Solicitud>> listarSolicitudes({
    String? busqueda,
    String? estado,
    int? categoriaId,
    bool? cancelada,
  }) async {
    lecturasListado++;
    return [fila];
  }

  // ISSUE #40: Simular categorías con metadatos.
  @override
  Future<ResultadoConsulta<List<Categoria>>>
  listarCategoriasConMetadatos() async {
    final datos = await listarCategorias();

    return ResultadoConsulta<List<Categoria>>(
      datos: datos,
      desdeCache: false,
      fechaActualizacion: DateTime.now().toUtc(),
    );
  }

  // ISSUE #40: Simular listado con metadatos.
  @override
  Future<ResultadoConsulta<List<Solicitud>>> listarSolicitudesConMetadatos({
    String? busqueda,
    String? estado,
    int? categoriaId,
    bool? cancelada,
  }) async {
    final datos = await listarSolicitudes(
      busqueda: busqueda,
      estado: estado,
      categoriaId: categoriaId,
      cancelada: cancelada,
    );

    return ResultadoConsulta<List<Solicitud>>(
      datos: datos,
      desdeCache: false,
      fechaActualizacion: DateTime.now().toUtc(),
    );
  }

  @override
  Future<Solicitud> crearSolicitud({
    required int categoriaId,
    required String descripcion,
    required String direccion,
    required double latitud,
    required double longitud,
  }) async {
    creaciones++;
    return _guardar(16, categoriaId, descripcion, direccion, latitud, longitud);
  }

  @override
  Future<Solicitud> actualizarSolicitud({
    required int id,
    required int categoriaId,
    required String descripcion,
    required String direccion,
    required double latitud,
    required double longitud,
  }) async {
    ediciones++;
    return _guardar(id, categoriaId, descripcion, direccion, latitud, longitud);
  }

  Future<Solicitud> _guardar(
    int id,
    int categoriaId,
    String descripcion,
    String direccion,
    double latitud,
    double longitud,
  ) async {
    await esperaGuardado?.future;
    if (errorGuardar case final error?) throw error;
    fila = Solicitud(
      id: id,
      usuarioId: 1,
      categoriaId: categoriaId,
      descripcion: descripcion,
      direccion: direccion,
      latitud: latitud,
      longitud: longitud,
      estado: EstadoSolicitud.solicitada,
      cancelada: false,
    );
    return fila;
  }
}

Future<void> abrirListado(
  WidgetTester tester,
  ServicioDePrueba servicio, {
  RolUsuario? rol = RolUsuario.usuario,
  Widget inicio = const ListadoScreen(),
}) async {
  tester.view.physicalSize = const Size(1200, 1250);
  tester.view.devicePixelRatio = 1;

  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>(
          create: (_) => SesionDePrueba(
            rol == null
                ? null
                : Usuario(id: 1, nombre: 'Cuenta', correo: '', rol: rol),
          ),
        ),
        ChangeNotifierProvider(
          create: (_) => SolicitudProvider(solicitudService: servicio),
        ),

        // Corrección: registrar ShakeProvider
        // para las pruebas de ListadoScreen.
        ChangeNotifierProvider<ShakeProvider>(create: (_) => ShakeProvider()),
      ],
      child: MaterialApp(home: inicio, routes: AppRoutes.routes),
    ),
  );

  await tester.pumpAndSettle();
}

Finder get selector => find.byType(DropdownButtonFormField<int>);
Finder campo(int indice) => find.byType(TextFormField).at(indice);

Future<void> pulsar(WidgetTester tester, String texto) async {
  final control = find.text(texto);
  await tester.ensureVisible(control);
  await tester.tap(control);
  await tester.pumpAndSettle();
}

Future<void> elegirVidrio(WidgetTester tester) async {
  await tester.tap(selector);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Vidrio').last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('el propietario edita con todos los datos precargados', (
    tester,
  ) async {
    final servicio = ServicioDePrueba(solicitud());
    await abrirListado(tester, servicio);
    final listado = tester.state(find.byType(ListadoScreen));
    await pulsar(tester, 'Editar');

    expect(tester.state<FormFieldState<int>>(selector).value, papel.id);
    expect(
      tester.widget<TextFormField>(campo(0)).controller!.text,
      'Papel para reciclar',
    );
    expect(
      tester.widget<TextFormField>(campo(1)).controller!.text,
      'Calle de prueba',
    );
    expect(tester.widget<TextFormField>(campo(2)).controller!.text, '21.8818');
    expect(
      tester.widget<TextFormField>(campo(3)).controller!.text,
      '-102.2916',
    );

    await tester.enterText(campo(0), 'Descripción editada');
    final guardado = Completer<void>();
    servicio.esperaGuardado = guardado;
    await pulsar(tester, 'Guardar cambios');
    expect(servicio.ediciones, 1);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Guardando...'),
          )
          .onPressed,
      isNull,
    );
    await pulsar(tester, 'Guardando...');
    expect(servicio.ediciones, 1);
    guardado.complete();
    await tester.pumpAndSettle();

    expect(servicio.fila.id, 15);
    expect(servicio.fila.categoriaId, papel.id);
    expect(servicio.lecturasListado, 2);
    expect(find.text('Descripción editada'), findsOneWidget);
    expect(tester.state(find.byType(ListadoScreen)), same(listado));
    expect(find.byType(ListadoScreen, skipOffstage: false), findsOneWidget);
    expect(find.byType(FormularioScreen, skipOffstage: false), findsNothing);
  });

  for (final caso in [
    (nombre: 'operador', rol: RolUsuario.operador, fila: solicitud()),
    (nombre: 'sin sesión', rol: null, fila: solicitud()),
    (
      nombre: 'otra cuenta',
      rol: RolUsuario.usuario,
      fila: solicitud(usuarioId: 2),
    ),
    (
      nombre: 'cancelada',
      rol: RolUsuario.usuario,
      fila: solicitud(cancelada: true),
    ),
    for (final estado in EstadoSolicitud.values.where(
      (estado) => estado != EstadoSolicitud.solicitada,
    ))
      (
        nombre: estado.name,
        rol: RolUsuario.usuario,
        fila: solicitud(estado: estado),
      ),
  ]) {
    testWidgets('oculta edición para ${caso.nombre}', (tester) async {
      await abrirListado(tester, ServicioDePrueba(caso.fila), rol: caso.rol);
      expect(find.text('Ver detalle'), findsOneWidget);
      expect(find.text('Editar'), findsNothing);
    });
  }

  testWidgets('si falta la categoría original exige una selección explícita', (
    tester,
  ) async {
    final servicio = ServicioDePrueba(solicitud(categoriaId: 99));
    await abrirListado(tester, servicio);
    await pulsar(tester, 'Editar');
    expect(find.textContaining('La categoría original'), findsOneWidget);
    expect(tester.state<FormFieldState<int>>(selector).value, isNull);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Guardar cambios'),
          )
          .onPressed,
      isNull,
    );
    expect(servicio.ediciones, 0);

    await elegirVidrio(tester);
    expect(tester.state<FormFieldState<int>>(selector).value, vidrio.id);
    await pulsar(tester, 'Guardar cambios');
    expect(servicio.fila.categoriaId, vidrio.id);
    expect(servicio.fila.descripcion, 'Papel para reciclar');
  });

  testWidgets('error de catálogo y catálogo vacío conservan los campos', (
    tester,
  ) async {
    final servicio = ServicioDePrueba(solicitud());
    await abrirListado(tester, servicio);
    servicio.errorCatalogo = ApiException('Falló el catálogo');
    await pulsar(tester, 'Editar');
    await tester.enterText(campo(0), 'Texto conservado');
    expect(find.text('Falló el catálogo'), findsOneWidget);
    expect(find.byType(DropdownButtonFormField<int>), findsNothing);

    servicio.errorCatalogo = null;
    servicio.catalogo = [];
    await pulsar(tester, 'Reintentar');
    expect(find.text('No hay categorías disponibles.'), findsOneWidget);
    expect(
      tester.widget<TextFormField>(campo(0)).controller!.text,
      'Texto conservado',
    );
    expect(servicio.ediciones, 0);
  });

  testWidgets('un ID seleccionado deja de ser válido al cambiar el catálogo', (
    tester,
  ) async {
    final servicio = ServicioDePrueba(solicitud());
    await abrirListado(tester, servicio);
    await pulsar(tester, 'Editar');
    await elegirVidrio(tester);

    servicio.catalogo = [papel];
    final provider = Provider.of<SolicitudProvider>(
      tester.element(find.byType(FormularioScreen)),
      listen: false,
    );
    await provider.cargarCategorias();
    await tester.pumpAndSettle();

    expect(tester.state<FormFieldState<int>>(selector).value, isNull);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Guardar cambios'),
          )
          .onPressed,
      isNull,
    );
    expect(servicio.ediciones, 0);
  });

  testWidgets('rechaza coordenadas inválidas sin llamar al guardado', (
    tester,
  ) async {
    final servicio = ServicioDePrueba(solicitud());
    await abrirListado(tester, servicio);
    await pulsar(tester, 'Editar');
    for (final entrada in ['abc', 'Infinity', 'NaN', '91']) {
      await tester.enterText(campo(2), entrada);
      await pulsar(tester, 'Guardar cambios');
      expect(servicio.ediciones, 0);
    }
    await tester.enterText(campo(2), '90');
    await tester.enterText(campo(3), '-181');
    await pulsar(tester, 'Guardar cambios');
    expect(servicio.ediciones, 0);
  });

  for (final codigo in [400, 401, 403, 404, 409, null]) {
    testWidgets('un rechazo ${codigo ?? 'de red'} deja el formulario abierto', (
      tester,
    ) async {
      final servicio = ServicioDePrueba(solicitud())
        ..errorGuardar = ApiException('No se pudo guardar', statusCode: codigo);
      await abrirListado(tester, servicio);
      await pulsar(tester, 'Editar');
      await tester.enterText(campo(0), 'Texto pendiente');
      await pulsar(tester, 'Guardar cambios');
      expect(find.text('No se pudo guardar'), findsOneWidget);
      expect(find.text('Solicitud actualizada correctamente.'), findsNothing);
      expect(
        tester.widget<TextFormField>(campo(0)).controller!.text,
        'Texto pendiente',
      );
      expect(tester.state<FormFieldState<int>>(selector).value, papel.id);
      expect(servicio.lecturasListado, 1);

      await pulsar(tester, 'Cancelar');
      expect(find.text('Papel para reciclar'), findsOneWidget);
      expect(servicio.ediciones, 1);
    });
  }

  testWidgets('crea con la categoría elegida y regresa al mismo listado', (
    tester,
  ) async {
    final servicio = ServicioDePrueba(solicitud());
    await abrirListado(tester, servicio);
    final listado = tester.state(find.byType(ListadoScreen));
    await pulsar(tester, 'Nueva solicitud');
    await elegirVidrio(tester);
    await tester.enterText(campo(0), 'Frascos limpios');
    await tester.enterText(campo(1), 'Calle nueva');
    await tester.enterText(campo(2), '90');
    await tester.enterText(campo(3), '-180');
    await pulsar(tester, 'Crear solicitud');

    expect(servicio.creaciones, 1);
    expect(servicio.ediciones, 0);
    expect(servicio.fila.categoriaId, vidrio.id);
    expect(servicio.lecturasListado, 2);
    expect(find.text('Frascos limpios'), findsOneWidget);
    expect(tester.state(find.byType(ListadoScreen)), same(listado));
  });

  testWidgets('un POST rechazado conserva los campos y permite reintentar', (
    tester,
  ) async {
    final servicio = ServicioDePrueba(solicitud())
      ..errorGuardar = ApiException('Datos inválidos', statusCode: 400);
    await abrirListado(tester, servicio);
    await pulsar(tester, 'Nueva solicitud');
    await elegirVidrio(tester);
    await tester.enterText(campo(0), 'Frascos limpios');
    await tester.enterText(campo(1), 'Calle nueva');
    await tester.enterText(campo(2), '21');
    await tester.enterText(campo(3), '-102');
    await pulsar(tester, 'Crear solicitud');

    expect(find.text('Datos inválidos'), findsOneWidget);
    expect(find.text('Solicitud registrada correctamente.'), findsNothing);
    expect(
      tester.widget<TextFormField>(campo(0)).controller!.text,
      'Frascos limpios',
    );
    expect(servicio.lecturasListado, 1);

    servicio.errorGuardar = null;
    await pulsar(tester, 'Crear solicitud');
    expect(servicio.creaciones, 2);
    expect(servicio.fila.categoriaId, vidrio.id);
    expect(servicio.lecturasListado, 2);
    expect(find.text('Frascos limpios'), findsOneWidget);
  });

  testWidgets('el formulario principal abre el listado con una sola consulta', (
    tester,
  ) async {
    final servicio = ServicioDePrueba(solicitud());
    await abrirListado(tester, servicio, inicio: const FormularioScreen());
    await elegirVidrio(tester);
    await tester.enterText(campo(0), 'Frascos limpios');
    await tester.enterText(campo(1), 'Calle nueva');
    await tester.enterText(campo(2), '21');
    await tester.enterText(campo(3), '-102');
    await pulsar(tester, 'Crear solicitud');

    expect(servicio.creaciones, 1);
    expect(servicio.lecturasListado, 1);
    expect(find.byType(ListadoScreen), findsOneWidget);
    expect(find.text('Frascos limpios'), findsOneWidget);
  });
}
