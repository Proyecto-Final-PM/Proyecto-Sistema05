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
import 'package:frontend/services/conectividad_service.dart';
import 'package:frontend/models/evidencia.dart';
import 'package:frontend/models/historial.dart';

import 'dart:convert';

import 'package:image_picker/image_picker.dart';
import 'package:frontend/services/imagen_service.dart';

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

// ISSUE #41: Simular una fotografía sin abrir
// la cámara o galería del dispositivo.
class ImagenServiceDePrueba extends ImagenService {
  int selecciones = 0;

  final XFile fotografia = XFile.fromData(
    base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0'
      'lEQVR42mP8/x8AAwMCAO+jR1sAAAAASUVORK5CYII=',
    ),
    name: 'fotografia_prueba.png',
    mimeType: 'image/png',
  );

  @override
  Future<XFile?> seleccionarGaleria() async {
    selecciones++;
    return fotografia;
  }

  @override
  Future<XFile?> tomarFotografia() async {
    selecciones++;
    return fotografia;
  }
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

  // ISSUE #41: Simular una escritura registrada
  // cuya respuesta no llega al dispositivo.
  bool guardarAntesDeFallar = false;

  int comprobacionesListadoServidor = 0;
  int consultasSolicitudIndividualServidor = 0;

  // ISSUE #41: Simular la subida de evidencias.
  ApiException? errorEvidencia;

  Completer<void>? esperaEvidencia;

  int subidasEvidencia = 0;

  final List<int> solicitudesConEvidencia = [];

  final List<XFile> fotografiasEnviadas = [];

  bool registrarEvidenciaAntesDeFallar = false;

  int comprobacionesEvidencias = 0;

  final List<Evidencia> evidenciasRegistradas = [];

  @override
  Future<List<Evidencia>> listarEvidenciasDesdeServidor(int solicitudId) async {
    comprobacionesEvidencias++;

    return evidenciasRegistradas
        .where((e) => e.solicitudId == solicitudId)
        .toList();
  }

  @override
  Future<dynamic> subirEvidencia({
    required int solicitudId,
    required XFile imagen,
  }) async {
    subidasEvidencia++;

    solicitudesConEvidencia.add(solicitudId);
    fotografiasEnviadas.add(imagen);

    await esperaEvidencia?.future;

    if (!registrarEvidenciaAntesDeFallar) {
      if (errorEvidencia case final error?) {
        throw error;
      }
    }

    final evidencia = Evidencia(
      id: evidenciasRegistradas.length + 1,
      solicitudId: solicitudId,
      usuarioId: 1,
      url: '/api/evidencias/1/archivo',
      fechaSubida: DateTime.utc(2026, 11, 30),
    );

    evidenciasRegistradas.add(evidencia);

    // Simular que el servidor registra la fotografia,
    // pero el dispositivo no recibe la respuesta.
    if (errorEvidencia case final error?) {
      throw error;
    }

    return {
      'mensaje': 'Evidencia registrada correctamente',
      'evidencia': evidencia.toJson(),
    };
  }

  @override
  Future<List<Solicitud>> listarSolicitudesDesdeServidor() async {
    comprobacionesListadoServidor++;
    return [fila];
  }

  @override
  Future<Solicitud> obtenerSolicitudDesdeServidor(int id) async {
    consultasSolicitudIndividualServidor++;

    if (fila.id != id) {
      throw ApiException('Solicitud no encontrada', statusCode: 404);
    }

    return fila;
  }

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
  Future<ResultadoConsulta<Solicitud>> obtenerSolicitudConMetadatos(
    int id,
  ) async {
    final datos = await obtenerSolicitudDesdeServidor(id);

    return ResultadoConsulta<Solicitud>(
      datos: datos,
      desdeCache: false,
      fechaActualizacion: DateTime.now().toUtc(),
    );
  }

  @override
  Future<ResultadoConsulta<List<Historial>>> listarHistorialConMetadatos(
    int solicitudId,
  ) async {
    return ResultadoConsulta<List<Historial>>(
      datos: [],
      desdeCache: false,
      fechaActualizacion: DateTime.now().toUtc(),
    );
  }

  @override
  Future<ResultadoConsulta<List<Evidencia>>> listarEvidenciasConMetadatos(
    int solicitudId,
  ) async {
    final datos = await listarEvidenciasDesdeServidor(solicitudId);

    return ResultadoConsulta<List<Evidencia>>(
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

    if (!guardarAntesDeFallar) {
      if (errorGuardar case final error?) {
        throw error;
      }
    }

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

    if (errorGuardar case final error?) {
      throw error;
    }

    return fila;
  }
}

Future<void> abrirListado(
  WidgetTester tester,
  ServicioDePrueba servicio, {
  RolUsuario? rol = RolUsuario.usuario,
  Widget inicio = const ListadoScreen(),
  ConectividadService? conectividad,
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
          create: (_) {
            final provider = SolicitudProvider(solicitudService: servicio);

            if (conectividad != null) {
              provider.vincularConectividad(conectividad);
            }

            return provider;
          },
        ),

        ChangeNotifierProvider<ShakeProvider>(create: (_) => ShakeProvider()),

        // ISSUE #41: Inyectar conectividad simulada
        // solamente cuando la prueba lo requiera.
        if (conectividad != null)
          ChangeNotifierProvider<ConectividadService>.value(
            value: conectividad,
          ),
      ],
      child: MaterialApp(home: inicio, routes: AppRoutes.routes),
    ),
  );

  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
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

Future<void> capturarSolicitudPrueba(WidgetTester tester) async {
  await elegirVidrio(tester);

  await tester.enterText(campo(0), 'Frascos limpios ISSUE 41');

  await tester.enterText(campo(1), 'Calle nueva');

  await tester.enterText(campo(2), '21');
  await tester.enterText(campo(3), '-102');
}

void comprobarCamposConservados(WidgetTester tester) {
  expect(
    tester.widget<TextFormField>(campo(0)).controller!.text,
    'Frascos limpios ISSUE 41',
  );

  expect(
    tester.widget<TextFormField>(campo(1)).controller!.text,
    'Calle nueva',
  );

  expect(tester.widget<TextFormField>(campo(2)).controller!.text, '21');

  expect(tester.widget<TextFormField>(campo(3)).controller!.text, '-102');

  expect(tester.state<FormFieldState<int>>(selector).value, vidrio.id);
}

Future<void> abrirFormularioConFotografia(
  WidgetTester tester,
  ServicioDePrueba servicio,
  ImagenServiceDePrueba imagenService,
) async {
  await abrirListado(
    tester,
    servicio,
    inicio: FormularioScreen(imagenService: imagenService),
  );

  await capturarSolicitudPrueba(tester);

  await pulsar(tester, 'Galería');

  expect(imagenService.selecciones, 1);

  expect(find.byType(Image), findsWidgets);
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
    await tester.tap(find.text('Guardar cambios'));
    await tester.pump();
    expect(servicio.ediciones, 1);
    final botonConCarga = find.ancestor(
      of: find.byType(CircularProgressIndicator),
      matching: find.byType(FilledButton),
    );

    expect(botonConCarga, findsOneWidget);
    expect(tester.widget<FilledButton>(botonConCarga).onPressed, isNull);
    expect(servicio.ediciones, 1);
    guardado.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();

    expect(servicio.fila.id, 15);
    expect(servicio.fila.categoriaId, papel.id);
    expect(servicio.lecturasListado, 2);
    expect(find.text('Descripción editada'), findsWidgets);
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
    await tester.tap(find.text('Guardar cambios'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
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

      await tester.pageBack();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      expect(find.text('Papel para reciclar'), findsWidgets);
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
    await tester.tap(find.text('Registrar solicitud'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();

    expect(servicio.creaciones, 1);
    expect(servicio.ediciones, 0);
    expect(servicio.fila.categoriaId, vidrio.id);
    expect(servicio.lecturasListado, 2);
    expect(find.text('Frascos limpios'), findsWidgets);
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
    await tester.tap(find.text('Registrar solicitud'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();

    expect(find.text('Datos inválidos'), findsOneWidget);
    expect(find.text('Solicitud registrada correctamente.'), findsNothing);
    expect(
      tester.widget<TextFormField>(campo(0)).controller!.text,
      'Frascos limpios',
    );
    expect(servicio.lecturasListado, 1);

    servicio.errorGuardar = null;
    await tester.tap(find.text('Registrar solicitud'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(servicio.creaciones, 2);
    expect(servicio.fila.categoriaId, vidrio.id);
    expect(servicio.lecturasListado, 2);
    expect(find.text('Frascos limpios'), findsWidgets);
  });

  testWidgets('el formulario principal abre el listado con una sola consulta', (
    tester,
  ) async {
    final servicio = ServicioDePrueba(solicitud());
    tester.binding.window.physicalSizeTestValue = const Size(800, 1200);
    tester.binding.window.devicePixelRatioTestValue = 1.0;
    addTearDown(tester.binding.window.clearPhysicalSizeTestValue);
    addTearDown(tester.binding.window.clearDevicePixelRatioTestValue);
    await abrirListado(tester, servicio, inicio: const FormularioScreen());
    await elegirVidrio(tester);
    await tester.enterText(campo(0), 'Frascos limpios');
    await tester.enterText(campo(1), 'Calle nueva');
    await tester.enterText(campo(2), '21');
    await tester.enterText(campo(3), '-102');
    await tester.tap(find.text('Registrar solicitud'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();

    expect(servicio.creaciones, 1);
    expect(servicio.lecturasListado, 1);
    expect(find.byType(ListadoScreen), findsOneWidget);
    expect(find.text('Frascos limpios'), findsWidgets);
  });

  group('ISSUE #41 - Conservacion del formulario', () {
    testWidgets('37. Crear sin conexion conserva todos los campos', (
      tester,
    ) async {
      final servicio = ServicioDePrueba(solicitud());
      final conectividad = ConectividadService();

      addTearDown(conectividad.dispose);

      await abrirListado(tester, servicio, conectividad: conectividad);

      await pulsar(tester, 'Nueva solicitud');
      await capturarSolicitudPrueba(tester);

      conectividad.marcarSinConexion();
      await tester.pumpAndSettle();

      await pulsar(tester, 'Registrar solicitud');

      expect(servicio.creaciones, 0);

      expect(find.byType(FormularioScreen), findsOneWidget);

      expect(find.text('Modo sin conexión'), findsWidgets);

      comprobarCamposConservados(tester);

      expect(find.text('Solicitud registrada correctamente.'), findsNothing);
    });

    testWidgets('38. Editar sin conexion conserva las modificaciones', (
      tester,
    ) async {
      final servicio = ServicioDePrueba(solicitud());
      final conectividad = ConectividadService();

      addTearDown(conectividad.dispose);

      await abrirListado(tester, servicio, conectividad: conectividad);

      await pulsar(tester, 'Editar');
      await capturarSolicitudPrueba(tester);

      conectividad.marcarSinConexion();
      await tester.pumpAndSettle();

      await pulsar(tester, 'Guardar cambios');

      expect(servicio.ediciones, 0);

      expect(servicio.fila.descripcion, 'Papel para reciclar');

      expect(find.byType(FormularioScreen), findsOneWidget);

      comprobarCamposConservados(tester);

      expect(find.text('Solicitud actualizada correctamente.'), findsNothing);
    });

    testWidgets('39. Recuperar conexion permite guardar los datos', (
      tester,
    ) async {
      final servicio = ServicioDePrueba(solicitud());
      final conectividad = ConectividadService();

      addTearDown(conectividad.dispose);

      await abrirListado(tester, servicio, conectividad: conectividad);

      await pulsar(tester, 'Nueva solicitud');
      await capturarSolicitudPrueba(tester);

      conectividad.marcarSinConexion();
      await tester.pumpAndSettle();

      await pulsar(tester, 'Registrar solicitud');

      expect(servicio.creaciones, 0);

      comprobarCamposConservados(tester);

      conectividad.configurarRecuperacion(() async => true);

      expect(await conectividad.reintentarConexion(), isTrue);

      await tester.pumpAndSettle();

      comprobarCamposConservados(tester);

      // Recuperar conexion no envia automaticamente.
      expect(servicio.creaciones, 0);

      await pulsar(tester, 'Registrar solicitud');

      expect(servicio.creaciones, 1);

      expect(servicio.fila.descripcion, 'Frascos limpios ISSUE 41');

      expect(servicio.fila.categoriaId, vidrio.id);
      expect(servicio.fila.direccion, 'Calle nueva');

      expect(find.byType(ListadoScreen), findsOneWidget);
    });

    testWidgets('40. Error 500 no muestra confirmacion de exito', (
      tester,
    ) async {
      final servicio = ServicioDePrueba(solicitud())
        ..errorGuardar = ApiException(
          'Error interno del servidor',
          statusCode: 500,
          resultadoIncierto: true,
        );

      await abrirListado(tester, servicio);

      await pulsar(tester, 'Nueva solicitud');
      await capturarSolicitudPrueba(tester);

      await pulsar(tester, 'Registrar solicitud');

      expect(servicio.creaciones, 1);

      expect(find.text('Error interno del servidor'), findsOneWidget);

      expect(find.text('Operacion sin confirmar'), findsNothing);

      expect(find.text('Operación sin confirmar'), findsOneWidget);

      expect(find.text('Solicitud registrada correctamente.'), findsNothing);

      comprobarCamposConservados(tester);

      expect(find.byType(FormularioScreen), findsOneWidget);
    });

    testWidgets('41. Error 503 conserva los datos de edicion', (tester) async {
      final servicio = ServicioDePrueba(solicitud())
        ..errorGuardar = ApiException(
          'Servidor no disponible',
          statusCode: 503,
          resultadoIncierto: true,
        );

      await abrirListado(tester, servicio);

      await pulsar(tester, 'Editar');
      await capturarSolicitudPrueba(tester);

      await pulsar(tester, 'Guardar cambios');

      expect(servicio.ediciones, 1);

      expect(find.text('Servidor no disponible'), findsOneWidget);

      expect(find.text('Solicitud actualizada correctamente.'), findsNothing);

      comprobarCamposConservados(tester);

      expect(servicio.fila.descripcion, 'Papel para reciclar');
    });

    testWidgets('42. Una operacion incierta bloquea campos y reenvio', (
      tester,
    ) async {
      final servicio = ServicioDePrueba(solicitud())
        ..errorGuardar = ApiException(
          'No se pudo confirmar el envio',
          esErrorDeConexion: true,
          resultadoIncierto: true,
        );

      await abrirListado(tester, servicio);

      await pulsar(tester, 'Nueva solicitud');
      await capturarSolicitudPrueba(tester);

      await pulsar(tester, 'Registrar solicitud');

      expect(servicio.creaciones, 1);

      final provider = Provider.of<SolicitudProvider>(
        tester.element(find.byType(FormularioScreen)),
        listen: false,
      );

      expect(provider.creacionIncierta, isTrue);

      for (var i = 0; i < 4; i++) {
        expect(tester.widget<TextFormField>(campo(i)).enabled, isFalse);
      }

      expect(
        tester.widget<DropdownButtonFormField<int>>(selector).onChanged,
        isNull,
      );

      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Registrar solicitud'),
            )
            .onPressed,
        isNull,
      );

      expect(find.text('Comprobar operación'), findsOneWidget);

      comprobarCamposConservados(tester);

      expect(servicio.creaciones, 1);
    });

    testWidgets('43. Reconocer una solicitud registrada sin repetir POST', (
      tester,
    ) async {
      final servicio = ServicioDePrueba(solicitud())
        ..guardarAntesDeFallar = true
        ..errorGuardar = ApiException(
          'No se pudo confirmar el envio',
          esErrorDeConexion: true,
          resultadoIncierto: true,
        );

      await abrirListado(tester, servicio);

      await pulsar(tester, 'Nueva solicitud');
      await capturarSolicitudPrueba(tester);

      await pulsar(tester, 'Registrar solicitud');

      expect(servicio.creaciones, 1);

      // El servidor registro los datos.
      expect(servicio.fila.id, 16);

      expect(servicio.fila.descripcion, 'Frascos limpios ISSUE 41');

      final provider = Provider.of<SolicitudProvider>(
        tester.element(find.byType(FormularioScreen)),
        listen: false,
      );

      expect(provider.creacionIncierta, isTrue);

      expect(find.text('Operación sin confirmar'), findsOneWidget);

      expect(find.text('Solicitud registrada correctamente.'), findsNothing);

      comprobarCamposConservados(tester);

      // Simular recuperacion del servidor.
      servicio.errorGuardar = null;

      await pulsar(tester, 'Comprobar operación');

      expect(servicio.comprobacionesListadoServidor, 1);
      expect(servicio.creaciones, 1);

      expect(find.text('Reconocer registro'), findsOneWidget);

      await pulsar(tester, 'Reconocer registro');

      expect(provider.creacionIncierta, isFalse);

      // No debe realizarse otra creacion.
      expect(servicio.creaciones, 1);
      expect(servicio.ediciones, 0);

      expect(find.byType(ListadoScreen), findsOneWidget);

      expect(find.byType(FormularioScreen), findsNothing);

      expect(find.text('Frascos limpios ISSUE 41'), findsWidgets);

      expect(
        find.text(
          'Se reconoció un registro existente. '
          'No se realizó un nuevo envío.',
        ),
        findsOneWidget,
      );

      expect(find.text('Solicitud registrada correctamente.'), findsNothing);
    });

    group('ISSUE #41 - Fotografias', () {
      testWidgets('44. Fallo de fotografia conserva la solicitud creada', (
        tester,
      ) async {
        final servicio = ServicioDePrueba(solicitud())
          ..errorEvidencia = ApiException(
            'No se pudo subir la fotografia',
            statusCode: 400,
          );

        final imagenService = ImagenServiceDePrueba();

        await abrirFormularioConFotografia(tester, servicio, imagenService);

        await pulsar(tester, 'Registrar solicitud');

        // La solicitud se registro correctamente.
        expect(servicio.creaciones, 1);
        expect(servicio.fila.id, 16);

        // La fotografia fallo.
        expect(servicio.subidasEvidencia, 1);

        expect(servicio.solicitudesConEvidencia, [16]);

        expect(find.byType(FormularioScreen), findsOneWidget);

        expect(find.text('No se pudo subir la fotografia'), findsWidgets);

        expect(find.text('Reintentar fotografía'), findsOneWidget);

        expect(
          find.textContaining('La solicitud ya fue guardada'),
          findsWidgets,
        );

        // Los datos y la fotografia deben conservarse.
        comprobarCamposConservados(tester);

        expect(find.byType(Image), findsWidgets);

        expect(
          servicio.fotografiasEnviadas.single,
          same(imagenService.fotografia),
        );

        // No mostrar confirmacion de exito completo.
        expect(find.text('Solicitud registrada correctamente.'), findsNothing);

        // Impedir modificar una solicitud ya registrada.
        for (var i = 0; i < 4; i++) {
          expect(tester.widget<TextFormField>(campo(i)).enabled, isFalse);
        }
      });

      testWidgets('45. Reintentar fotografia no crea otra solicitud', (
        tester,
      ) async {
        final servicio = ServicioDePrueba(solicitud())
          ..errorEvidencia = ApiException(
            'Fotografia rechazada',
            statusCode: 400,
          );

        final imagenService = ImagenServiceDePrueba();

        await abrirFormularioConFotografia(tester, servicio, imagenService);

        await pulsar(tester, 'Registrar solicitud');

        expect(servicio.creaciones, 1);
        expect(servicio.subidasEvidencia, 1);
        expect(servicio.fila.id, 16);

        expect(find.text('Reintentar fotografía'), findsOneWidget);

        // El servidor vuelve a aceptar la fotografia.
        servicio.errorEvidencia = null;

        final botonReintentar = find.text('Reintentar fotografía');

        await tester.ensureVisible(botonReintentar);
        await tester.pump();

        await tester.tap(botonReintentar);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pump();

        // No debe existir otro POST de creacion.
        expect(servicio.creaciones, 1);

        // Solo se reintenta la evidencia.
        expect(servicio.subidasEvidencia, 2);

        expect(servicio.solicitudesConEvidencia, [16, 16]);

        expect(
          servicio.fotografiasEnviadas.first,
          same(servicio.fotografiasEnviadas.last),
        );

        expect(imagenService.selecciones, 1);

        expect(find.byType(ListadoScreen), findsOneWidget);

        expect(find.byType(FormularioScreen), findsNothing);
      });

      testWidgets('46. Impedir subidas simultaneas de fotografias', (
        tester,
      ) async {
        final servicio = ServicioDePrueba(solicitud());

        final imagenService = ImagenServiceDePrueba();

        await abrirFormularioConFotografia(tester, servicio, imagenService);

        final espera = Completer<void>();

        servicio.esperaEvidencia = espera;

        final botonCrear = find.text('Registrar solicitud');

        await tester.ensureVisible(botonCrear);
        await tester.tap(botonCrear);

        // No utilizar pumpAndSettle mientras
        // la subida permanece pendiente.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        try {
          expect(servicio.creaciones, 1);
          expect(servicio.subidasEvidencia, 1);

          final botonSubida = find.ancestor(
            of: find.byType(CircularProgressIndicator),
            matching: find.byType(FilledButton),
          );

          expect(botonSubida, findsOneWidget);
          expect(tester.widget<FilledButton>(botonSubida).onPressed, isNull);

          // Intentar pulsar nuevamente.
          await tester.ensureVisible(botonSubida);

          await tester.tap(botonSubida, warnIfMissed: false);

          await tester.pump();

          expect(servicio.creaciones, 1);
          expect(servicio.subidasEvidencia, 1);
        } finally {
          espera.complete();
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 600));
          await tester.pump();
        }

        expect(servicio.creaciones, 1);
        expect(servicio.subidasEvidencia, 1);

        expect(servicio.solicitudesConEvidencia, [16]);

        expect(find.byType(ListadoScreen), findsOneWidget);
      });
      testWidgets(
        '55. Fotografia incierta requiere revision sin repetir envio',
        (tester) async {
          final servicio = ServicioDePrueba(solicitud())
            ..registrarEvidenciaAntesDeFallar = true
            ..errorEvidencia = ApiException(
              'No se pudo confirmar la subida',
              esErrorDeConexion: true,
              resultadoIncierto: true,
            );

          final imagenService = ImagenServiceDePrueba();

          await abrirFormularioConFotografia(tester, servicio, imagenService);

          await pulsar(tester, 'Registrar solicitud');

          // La solicitud se registro una sola vez.
          expect(servicio.creaciones, 1);
          expect(servicio.fila.id, 16);

          // La fotografia tambien se registro.
          expect(servicio.subidasEvidencia, 1);
          expect(servicio.evidenciasRegistradas, hasLength(1));

          expect(servicio.evidenciasRegistradas.single.solicitudId, 16);

          final provider = Provider.of<SolicitudProvider>(
            tester.element(find.byType(FormularioScreen)),
            listen: false,
          );

          // El dispositivo desconoce el resultado.
          expect(provider.evidenciaIncierta(16), isTrue);

          expect(find.text('Operación sin confirmar'), findsOneWidget);

          expect(find.text('Comprobar operación'), findsOneWidget);

          expect(
            find.text('Solicitud registrada correctamente.'),
            findsNothing,
          );

          // Los datos capturados permanecen.
          comprobarCamposConservados(tester);

          expect(find.byType(Image), findsWidgets);

          expect(
            servicio.fotografiasEnviadas.single,
            same(imagenService.fotografia),
          );

          // Simular recuperacion del servidor.
          servicio.errorEvidencia = null;

          await tester.pumpAndSettle();

          // No debe producirse un reenvio automatico.
          expect(servicio.creaciones, 1);
          expect(servicio.subidasEvidencia, 1);

          await pulsar(tester, 'Comprobar operación');

          // La comprobacion consulta las evidencias.
          expect(servicio.comprobacionesEvidencias, 1);

          expect(find.text('Revisar evidencias registradas'), findsOneWidget);

          expect(find.text('Evidencia #1'), findsWidgets);

          // Consultar no equivale a autorizar otro envio.
          expect(provider.evidenciaIncierta(16), isTrue);
          expect(servicio.creaciones, 1);
          expect(servicio.subidasEvidencia, 1);
          expect(servicio.evidenciasRegistradas, hasLength(1));

          await pulsar(tester, 'Autorizar reintento');

          // Todavia se requiere confirmacion explicita.
          expect(provider.evidenciaIncierta(16), isTrue);
          expect(servicio.subidasEvidencia, 1);

          await pulsar(tester, 'Autorizar');

          // Autorizar desbloquea, pero no envia.
          expect(provider.evidenciaIncierta(16), isFalse);

          expect(servicio.creaciones, 1);
          expect(servicio.subidasEvidencia, 1);
          expect(servicio.evidenciasRegistradas, hasLength(1));

          expect(find.byType(FormularioScreen), findsOneWidget);

          comprobarCamposConservados(tester);
        },
      );
    });
  });
}
