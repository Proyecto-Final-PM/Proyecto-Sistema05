import '../models/categoria.dart';
import '../models/enums.dart';
import '../models/historial.dart';
import '../models/solicitud.dart';
import 'api_service.dart';

typedef CambioEstadoOperador = ({
  int id,
  EstadoSolicitud estado,
  bool cancelada,
  double? cantidadRecolectada,
  String mensaje,
});

class OperadorService {
  OperadorService({ApiService? apiService})
    : _apiService = apiService ?? ApiService();

  final ApiService _apiService;

  // ISSUE #40: Convertir los datos de una consulta
  // conservando su origen y fecha de actualización.
  ResultadoConsulta<T> _convertirResultado<T>(
    ResultadoConsulta<dynamic> resultado,
    T datos,
  ) {
    return ResultadoConsulta<T>(
      datos: datos,
      desdeCache: resultado.desdeCache,
      fechaActualizacion: resultado.fechaActualizacion,
    );
  }

  // Listar categorías.
  Future<List<Categoria>> listarCategorias() async {
    final resultado = await listarCategoriasConMetadatos();

    return resultado.datos;
  }

  // ISSUE #40: Consultar categorías desde la API o caché.
  Future<ResultadoConsulta<List<Categoria>>>
  listarCategoriasConMetadatos() async {
    final resultado = await _apiService.getConMetadatos('/categorias');

    final respuesta = resultado.datos;

    if (respuesta is! List) {
      throw ApiException('La respuesta de categorías no es válida.');
    }

    final categorias = respuesta
        .map((e) => Categoria.fromJson(Map<String, dynamic>.from(e)))
        .toList();

    return _convertirResultado(resultado, categorias);
  }

  // Listar solicitudes del operador.
  Future<List<Solicitud>> listarSolicitudesOperador({
    String? busqueda,
    EstadoSolicitud? estado,
    int? categoriaId,
    bool? cancelada,
  }) async {
    final resultado = await listarSolicitudesOperadorConMetadatos(
      busqueda: busqueda,
      estado: estado,
      categoriaId: categoriaId,
      cancelada: cancelada,
    );

    return resultado.datos;
  }

  // ISSUE #40: Consultar solicitudes conservando
  // los filtros y los metadatos de caché.
  Future<ResultadoConsulta<List<Solicitud>>>
  listarSolicitudesOperadorConMetadatos({
    String? busqueda,
    EstadoSolicitud? estado,
    int? categoriaId,
    bool? cancelada,
  }) async {
    final Map<String, dynamic> params = {};

    if (busqueda != null && busqueda.trim().isNotEmpty) {
      params['q'] = busqueda.trim();
    }

    if (estado != null) {
      params['estado'] = estado.toJson();
    }

    if (categoriaId != null) {
      params['categoria_id'] = categoriaId;
    }

    if (cancelada != null) {
      params['cancelada'] = cancelada;
    }

    final resultado = await _apiService.getConMetadatos(
      '/solicitudes',
      queryParameters: params.isEmpty ? null : params,
    );

    final respuesta = resultado.datos;

    if (respuesta is! List) {
      throw ApiException('La respuesta de solicitudes no es válida.');
    }

    final solicitudes = respuesta
        .map((e) => Solicitud.fromJson(Map<String, dynamic>.from(e)))
        .toList();

    return _convertirResultado(resultado, solicitudes);
  }

  // ISSUE #40: Obtener el estado real de una solicitud.
  // Este método se utiliza para confirmar el estado
  // después de un conflicto 409.
  // No permite recuperar información desde la caché.
  Future<Solicitud> obtenerSolicitud(int solicitudId) async {
    final resultado = await obtenerSolicitudConMetadatos(
      solicitudId,
      permitirCache: false,
    );

    return resultado.datos;
  }

  // ISSUE #40: Consultar el detalle de una solicitud.
  // Permite utilizar caché para consultas informativas,
  // pero no para confirmar cambios de estado.
  Future<ResultadoConsulta<Solicitud>> obtenerSolicitudConMetadatos(
    int solicitudId, {
    bool permitirCache = true,
  }) async {
    final resultado = await _apiService.getConMetadatos(
      '/solicitudes/$solicitudId',
      permitirCache: permitirCache,
    );

    final respuesta = resultado.datos;

    if (respuesta is! Map || respuesta['id'] != solicitudId) {
      throw ApiException('La respuesta de la solicitud no es válida.');
    }

    // Protección adicional: una consulta que requiere
    // información del servidor no acepta datos locales.
    if (!permitirCache && resultado.desdeCache) {
      throw ApiException(
        'No se pudo confirmar el estado actual '
        'de la solicitud con el servidor.',
        esErrorDeConexion: true,
      );
    }

    final solicitud = Solicitud.fromJson(Map<String, dynamic>.from(respuesta));

    return _convertirResultado(resultado, solicitud);
  }

  // Cambiar el estado de una solicitud.
  // Esta operación requiere conexión con el servidor.
  Future<CambioEstadoOperador> cambiarEstadoSolicitud({
    required int solicitudId,
    required EstadoSolicitud nuevoEstado,
    double? cantidadRecolectada,
  }) async {
    final Map<String, dynamic> body = {'estado': nuevoEstado.toJson()};

    if (cantidadRecolectada != null) {
      body['cantidad_recolectada'] = cantidadRecolectada;
    }

    final respuesta = await _apiService.patch(
      '/solicitudes/$solicitudId/estado',
      data: body,
    );

    final datos = respuesta is Map ? respuesta['solicitud'] : null;

    final estado = datos is Map ? datos['estado'] : null;

    final cantidad = datos is Map ? datos['cantidad_recolectada'] : null;

    // Validar la respuesta confirmada por el servidor.
    if (datos is! Map ||
        datos['id'] != solicitudId ||
        !EstadoSolicitud.values.any((valor) => valor.toJson() == estado) ||
        datos['cancelada'] is! bool ||
        !datos.containsKey('cantidad_recolectada') ||
        (cantidad != null && cantidad is! num) ||
        respuesta['mensaje'] is! String) {
      // ISSUE #41: El servidor pudo realizar el cambio
      // aunque la respuesta recibida no sea válida.
      throw ApiException(
        'El servidor respondió al cambio sin datos válidos.',
        resultadoIncierto: true,
      );
    }

    return (
      id: datos['id'] as int,
      estado: EstadoSolicitud.fromJson(estado as String),
      cancelada: datos['cancelada'] as bool,
      cantidadRecolectada: (cantidad as num?)?.toDouble(),
      mensaje: respuesta['mensaje'] as String,
    );
  }

  // Obtener historial de una solicitud.
  Future<List<Historial>> obtenerHistorialSolicitud(int solicitudId) async {
    final resultado = await obtenerHistorialSolicitudConMetadatos(solicitudId);

    return resultado.datos;
  }

  // ISSUE #40: Consultar historial desde la API o caché.
  Future<ResultadoConsulta<List<Historial>>>
  obtenerHistorialSolicitudConMetadatos(int solicitudId) async {
    final resultado = await _apiService.getConMetadatos(
      '/solicitudes/$solicitudId/historial',
    );

    final respuesta = resultado.datos;

    if (respuesta is! List) {
      throw ApiException('La respuesta del historial no es válida.');
    }

    final historial = respuesta
        .map((e) => Historial.fromJson(Map<String, dynamic>.from(e)))
        .toList();

    return _convertirResultado(resultado, historial);
  }

  // Crear una categoría.
  Future<Categoria> crearCategoria({required String nombre}) async {
    final nombreLimpio = nombre.trim();

    if (nombreLimpio.isEmpty || nombreLimpio.length > 80) {
      throw ApiException('El nombre debe tener entre 1 y 80 caracteres.');
    }

    final respuesta = await _apiService.post(
      '/categorias',
      data: {'nombre': nombreLimpio},
    );

    if (respuesta is! Map ||
        respuesta['id'] is! num ||
        respuesta['nombre'] is! String) {
      throw ApiException('La respuesta de creación de categoría no es válida.');
    }

    final categoria = Categoria.fromJson(Map<String, dynamic>.from(respuesta));

    if (categoria.id <= 0 || categoria.nombre.trim().isEmpty) {
      throw ApiException('El servidor devolvió una categoría no válida.');
    }

    return categoria;
  }

  // Actualizar una categoría.
  Future<Categoria> actualizarCategoria({
    required int categoriaId,
    required String nombre,
  }) async {
    final nombreLimpio = nombre.trim();

    if (categoriaId <= 0 || nombreLimpio.isEmpty || nombreLimpio.length > 80) {
      throw ApiException('Los datos de la categoría no son válidos.');
    }

    final respuesta = await _apiService.put(
      '/categorias/$categoriaId',
      data: {'nombre': nombreLimpio},
    );

    if (respuesta is! Map ||
        respuesta['id'] is! num ||
        respuesta['nombre'] is! String) {
      throw ApiException(
        'La respuesta de actualización de categoría no es válida.',
      );
    }

    final categoria = Categoria.fromJson(Map<String, dynamic>.from(respuesta));

    if (categoria.id != categoriaId || categoria.nombre.trim().isEmpty) {
      throw ApiException('El servidor devolvió una categoría no válida.');
    }

    return categoria;
  }
}
